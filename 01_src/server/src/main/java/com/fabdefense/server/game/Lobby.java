package com.fabdefense.server.game;

import com.fabdefense.server.auth.AuthFailure;
import com.fabdefense.server.auth.SocialLogin;
import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.MatchLog;
import com.fabdefense.server.econ.MetaOp;
import tools.jackson.databind.JsonNode;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.random.RandomGenerator;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * 연결 상태, 랜덤 대기열, 친구 방, 판 목록 (구현사항 25 §3).
 * 대기·방 변경은 자기 자신으로 잠그고, 판 안 릴레이는 Match가 잠근다.
 * 계정(DB) 호출은 잠금 밖에서만 한다 (29 §3). 한 연결의 메시지는 차례로 온다.
 */
public class Lobby {
    private static final Logger log = LoggerFactory.getLogger(Lobby.class);

    private static final class State {
        volatile String version;
        volatile Match match;
        volatile int seat;
        /** 로그인한 계정 (29 §3), 없으면 null */
        volatile String account;
        /** 잠금 안에서 센 나가기 — handle 끝에서 잠금 밖으로 기록한다 */
        volatile String leaveToRecord;
        /** 잠금 밖에서 할 협동 웨이퍼 쓰기 (119 §3): 이 연결의 요청이 판을 성립시켰을 때 */
        Runnable afterLock;
        String queueKey;
        String roomCode;
    }

    private record Waiting(Client client, int difficulty, Meta meta, String version, String account) {
    }

    private final GameProperties props;
    private final RandomGenerator rng;
    private final Timers timers;
    private final Accounts accounts;
    private final Economy economy;
    private final SocialLogin social;
    private final Map<Client, State> clients = new ConcurrentHashMap<>();
    private final Map<String, Deque<Waiting>> queues = new HashMap<>();
    private final Map<String, Waiting> rooms = new HashMap<>();
    private final Map<String, Match> matches = new ConcurrentHashMap<>();

    public Lobby(GameProperties props, RandomGenerator rng, Timers timers, Accounts accounts, Economy economy) {
        this(props, rng, timers, accounts, economy, null);
    }

    /** social null이면 auth 요청은 모두 PROVIDER_OFF */
    public Lobby(GameProperties props, RandomGenerator rng, Timers timers, Accounts accounts, Economy economy,
            SocialLogin social) {
        this.social = social;
        this.props = props;
        this.rng = rng;
        this.timers = timers;
        this.accounts = accounts;
        this.economy = economy;
        if (economy != null) {
            economy.onProfilePush(this::pushProfile);
        }
    }

    /** 이 계정으로 로그인한 연결 모두에 (환불 회수 뒤 프로필, 246 §7). 로비 잠금 없이 */
    public void pushProfile(String account, Map<String, Object> msg) {
        for (Map.Entry<Client, State> e : clients.entrySet()) {
            if (account.equals(e.getValue().account)) {
                try {
                    e.getKey().send(msg);
                } catch (RuntimeException ex) {
                    log.debug("profile push failed", ex);
                }
            }
        }
    }

    public void handle(Client c, JsonNode m) {
        State st = clients.computeIfAbsent(c, k -> new State());
        try {
            String t = Messages.type(m);
            switch (t) {
                case "ping" -> c.send(Messages.msg("pong"));
                case "turn" -> relayTurn(c, st, Messages.turn(m));
                case "hash" -> relay(c, st, Messages.hash(m));
                case "hello" -> hello(c, st, Messages.hello(m));
                case "register" -> register(c, st);
                case "auth" -> auth(c, st, Messages.auth(m));
                case "profile_get" -> {
                    if (loggedIn(c, st)) {
                        c.send(economy.profile(st.account));
                    }
                }
                case "meta" -> {
                    MetaOp op = MetaOp.parse(m);
                    if (loggedIn(c, st)) {
                        economy.meta(c, st.account, st.version, op);
                    }
                }
                case "find_random" -> findRandom(c, st, Messages.difficulty(m));
                case "create_room" -> {
                    int difficulty = Messages.difficulty(m);
                    if (loggedIn(c, st) && hasWafers(c, st)) {
                        createRoom(c, st, difficulty, economy.matchMeta(st.account));
                    }
                }
                case "join_room" -> {
                    String code = Messages.code(m);
                    if (loggedIn(c, st) && hasWafers(c, st)) {
                        joinRoom(c, st, code, economy.matchMeta(st.account));
                    }
                }
                case "cancel" -> cancel(c, st);
                case "leave" -> leave(c, st);
                case "rejoin" -> rejoin(c, st, Messages.matchId(m), Messages.token(m));
                case "snapshot" -> snapshot(c, st, Messages.snapshot(m));
                default -> throw new BadRequest("t");
            }
        } catch (BadRequest e) {
            c.send(Messages.error("BAD_REQUEST"));
        } finally {
            recordLeave(st);
            Runnable r = st.afterLock;
            st.afterLock = null;
            if (r != null) {
                r.run();
            }
        }
    }

    /** 잠금 밖: 센 나가기를 DB에 기록 (29 §3) */
    private void recordLeave(State st) {
        String id = st.leaveToRecord;
        if (id != null) {
            st.leaveToRecord = null;
            accounts.recordLeave(id);
        }
    }

    /** 로그인이 필요한 요청 앞: hello 없으면 BAD_REQUEST, 로그인 안 됐으면 AUTH_REQUIRED (29 §3). */
    private boolean loggedIn(Client c, State st) throws BadRequest {
        if (st.version == null) {
            throw new BadRequest("hello first");
        }
        if (st.account == null) {
            c.send(Messages.error("AUTH_REQUIRED"));
            return false;
        }
        return true;
    }

    /** 확인은 잠금 밖에서, 상태 바꾸기는 잠금 안에서. */
    private void hello(Client c, State st, Messages.Hello h) {
        String account = null;
        boolean failed = false;
        if (h.accountId() != null) {
            if (accounts.verify(h.accountId(), h.secret())) {
                account = h.accountId();
            } else {
                failed = true;
            }
        }
        helloLocked(c, st, h.version(), account, failed);
    }

    private synchronized void helloLocked(Client c, State st, String version, String account, boolean failed) {
        detachWaiting(c, st);
        st.version = version;
        st.account = account;
        c.send(failed ? Messages.error("AUTH_FAILED") : Messages.msg("welcome"));
    }

    private void register(Client c, State st) throws BadRequest {
        if (st.version == null || st.account != null) {
            throw new BadRequest("register");
        }
        Accounts.Credentials cr = accounts.register();
        st.account = cr.accountId();
        c.send(Messages.msg("registered", "account_id", cr.accountId(), "secret", cr.secret()));
    }

    /** 로그인 연결 (181 §4). 토큰 검사·DB는 잠금 밖, 계정 바꾸기만 잠금 안 */
    private void auth(Client c, State st, Messages.Auth a) throws BadRequest {
        if (!loggedIn(c, st)) {
            return;
        }
        String account = st.account;
        if (a.op().equals("delete")) {
            // 소셜 로그인이 꺼진 서버에서도 지울 수 있다. 판 중에는 지우지 않는다 (240 §2-2)
            if (st.match != null) {
                c.send(Messages.msg("auth_result", "id", a.id(), "ok", false, "code", "IN_MATCH"));
                return;
            }
            deleteAccount(account);
            c.send(authOk(a, "deleted", true));
            return;
        }
        try {
            if (social == null) {
                throw new AuthFailure("PROVIDER_OFF");
            }
            switch (a.op()) {
                case "status" -> c.send(authOk(a, "linked", social.linked(account)));
                case "nonce" -> c.send(authOk(a, "nonce", social.nonce(account)));
                case "link" -> c.send(authOk(a, "linked", social.link(account, a.provider(), a.idToken(), a.authCode())));
                case "switch" -> {
                    // 판 중에는 바꾸지 않는다: 나가기 제재·판 기록이 두 계정으로 갈라진다 (최종 리뷰 I3)
                    if (st.match != null) {
                        throw new AuthFailure("IN_MATCH");
                    }
                    Accounts.Credentials cr = social.switchTo(account, a.ticket());
                    switchLocked(c, st, cr.accountId());
                    c.send(Messages.msg("auth_result", "id", a.id(), "ok", true, "account_id", cr.accountId(),
                            "secret", cr.secret()));
                }
                default -> throw new BadRequest("op");
            }
        } catch (AuthFailure f) {
            Map<String, Object> r = Messages.msg("auth_result", "id", a.id(), "ok", false, "code", f.code());
            if (f.ticket() != null) {
                r.put("ticket", f.ticket());
            }
            c.send(r);
        }
    }

    private static Map<String, Object> authOk(Messages.Auth a, String key, Object value) {
        return Messages.msg("auth_result", "id", a.id(), "ok", true, key, value);
    }

    /** 계정 바꾸기: 대기·방에서 빼고 이 연결의 로그인을 바꾼다 */
    private synchronized void switchLocked(Client c, State st, String account) {
        detachWaiting(c, st);
        st.account = account;
    }

    /**
     * 계정 삭제 (240 §2-2, 관리자 요청도 부른다): DB·표는 잠금 밖, 이 계정으로 로그인한 모든 연결의 로그인을 잠금 안에서 푼다.
     * 애플 리프레시 토큰은 뒤에서 폐기한다 — 삭제 결과는 애플과 무관 (244 §4-5).
     * 계정이 없었으면 false (그래도 연결은 푼다)
     */
    public boolean deleteAccount(String account) {
        AccountStore.Deletion d = economy.deleteAccount(account);
        boolean existed = d.existed();
        if (social != null) {
            social.forget(account);
            social.revokeApple(d.appleRefreshTokens());
        } else if (!d.appleRefreshTokens().isEmpty()) {
            log.warn("account deleted with {} apple token(s) but social login is off — not revoked",
                    d.appleRefreshTokens().size());
        }
        logoutAll(account);
        log.info("account deleted {}{}", account, existed ? "" : " (none)");
        return existed;
    }

    /** 이 계정의 연결: 대기·방에서 빼고 로그인을 푼다. 판 중인 연결은 판은 그대로 */
    private synchronized void logoutAll(String account) {
        for (Map.Entry<Client, State> e : clients.entrySet()) {
            State st = e.getValue();
            if (account.equals(st.account)) {
                detachWaiting(e.getKey(), st);
                st.account = null;
            }
        }
    }

    /** 연결이 닫힘: 대기·방에서 빼고, 판이면 재접속 대기 (27 §3). */
    /** 로비가 아는 연결 수 (테스트·운영 확인) */
    public int clientCount() {
        return clients.size();
    }

    public void disconnected(Client c) {
        State st;
        // 빼기와 대기 정리를 한 잠금 안에서: 사이에 매칭이 끼면 끊긴 쪽과 peer_left 없는 판이 생긴다 (25 §2)
        synchronized (this) {
            st = clients.remove(c);
            if (st == null) {
                return;
            }
            detachWaiting(c, st);
        }
        Match match = st.match;
        if (match != null) {
            st.match = null;
            match.disconnected(st.seat, c);
            dropIfOver(match);
        }
    }

    public int matchCount() {
        return matches.size();
    }

    /** 명령의 보낸 사람(c[1])은 이 자리여야 한다 (37 §4). 아니면 버린다 */
    private void relayTurn(Client c, State st, Map<String, Object> body) throws BadRequest {
        Match match = st.match;
        if (match == null) {
            throw new BadRequest("no match");
        }
        Messages.checkSender(body, st.seat);
        match.relay(st.seat, c, body);
    }

    private void relay(Client c, State st, Map<String, Object> body) throws BadRequest {
        Match match = st.match;
        if (match == null) {
            throw new BadRequest("no match");
        }
        match.relay(st.seat, c, body);
    }

    private void snapshot(Client c, State st, Messages.Snapshot snap) throws BadRequest {
        Match match = st.match;
        if (match == null) {
            throw new BadRequest("no match");
        }
        match.snapshot(st.seat, c, snap.n(), snap.data());
    }

    /** 끊긴 자리로 돌아가기 (27 §3). 한 연결 = 한 가지: 대기·방·판에서 먼저 뺀다. */
    private synchronized void rejoin(Client c, State st, String matchId, String token) throws BadRequest {
        prepare(c, st);
        Match match = matches.get(matchId);
        int seat = match == null ? -1 : match.rejoin(c, token, st.version);
        if (seat < 0) {
            c.send(Messages.error("REJOIN_FAILED"));
            return;
        }
        st.seat = seat; // seat 먼저 (25 §2)
        st.match = match;
    }

    private void leave(Client c, State st) {
        Match match = st.match;
        if (match == null) {
            return;
        }
        st.match = null;
        if (match.leave(st.seat, c) && st.account != null) {
            st.leaveToRecord = st.account;
        }
        dropIfOver(match);
    }

    private void dropIfOver(Match match) {
        if (match.over()) {
            matches.remove(match.id());
        }
    }

    /** 잠금 밖 (계정 잠금·DB): 판 하나를 시작할 웨이퍼가 없으면 NO_WAFERS (119 §3) */
    private boolean hasWafers(Client c, State st) {
        if (economy.canStartCoop(st.account)) {
            return true;
        }
        c.send(Messages.error("NO_WAFERS"));
        return false;
    }

    /** 로그인·제재 확인·판 값(서버 프로필, 37 §4)은 잠금 밖에서 (29 §3). 친구 방은 막지 않는다. */
    private void findRandom(Client c, State st, int difficulty) throws BadRequest {
        if (!loggedIn(c, st)) {
            return;
        }
        long seconds = accounts.restrictedSeconds(st.account);
        if (seconds > 0) {
            c.send(Messages.msg("error", "code", "MATCH_RESTRICTED", "seconds", seconds));
            return;
        }
        if (!hasWafers(c, st)) {
            return;
        }
        findRandomLocked(c, st, difficulty, economy.matchMeta(st.account));
    }

    private synchronized void findRandomLocked(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        String key = st.version + "|" + difficulty;
        Deque<Waiting> q = queues.computeIfAbsent(key, k -> new ArrayDeque<>());
        Waiting me = new Waiting(c, difficulty, meta, st.version, st.account);
        Waiting other = q.pollFirst();
        if (other == null) {
            q.addLast(me);
            st.queueKey = key;
            return;
        }
        if (q.isEmpty()) {
            queues.remove(key);
        }
        State os = clients.get(other.client());
        if (os != null) {
            os.queueKey = null;
        }
        st.afterLock = start(List.of(other, me), difficulty, false);
    }

    private synchronized void createRoom(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        String code = RoomCodes.next(rooms.keySet(), rng);
        rooms.put(code, new Waiting(c, difficulty, meta, st.version, st.account));
        st.roomCode = code;
        c.send(Messages.msg("room_created", "code", code));
    }

    private synchronized void joinRoom(Client c, State st, String code, Meta meta) throws BadRequest {
        prepare(c, st);
        Waiting host = rooms.get(code);
        if (host == null || host.client() == c) {
            c.send(Messages.error("ROOM_NOT_FOUND"));
            return;
        }
        if (!host.version().equals(st.version)) {
            c.send(Messages.error("VERSION_MISMATCH"));
            return;
        }
        rooms.remove(code);
        State hs = clients.get(host.client());
        if (hs != null) {
            hs.roomCode = null;
        }
        st.afterLock = start(List.of(host, new Waiting(c, host.difficulty(), meta, st.version, st.account)),
                host.difficulty(), true);
    }

    private synchronized void cancel(Client c, State st) {
        detachWaiting(c, st);
    }

    /** 요청 전: hello 확인, 한 연결 = 한 가지 (대기·방·판에서 먼저 뺀다). */
    private void prepare(Client c, State st) throws BadRequest {
        if (st.version == null) {
            throw new BadRequest("hello first");
        }
        detachWaiting(c, st);
        leave(c, st);
    }

    private void detachWaiting(Client c, State st) {
        if (st.queueKey != null) {
            Deque<Waiting> q = queues.get(st.queueKey);
            if (q != null) {
                q.removeIf(w -> w.client() == c);
                if (q.isEmpty()) {
                    queues.remove(st.queueKey);
                }
            }
            st.queueKey = null;
        }
        if (st.roomCode != null) {
            rooms.remove(st.roomCode);
            st.roomCode = null;
        }
    }

    /** 판을 연다 (Lobby 잠금 안). 돌려주는 일(웨이퍼 쓰기)은 부른 쪽이 잠금 밖에서 한다. friend = 방 코드 (224 §2) */
    private Runnable start(List<Waiting> seats, int difficulty, boolean friend) {
        String id = UUID.randomUUID().toString();
        Client[] cs = {seats.get(0).client(), seats.get(1).client()};
        String[] tokens = {token(), token()};
        int rttA = cs[0].rttMs();
        int rttB = cs[1].rttMs();
        int delay = InputDelay.turns(rttA, rttB, props.inputDelayTurns(), props.maxInputDelayTurns());
        log.info("match {}: rtt {}/{}, delay {}", id, rttA, rttB, delay);
        MatchLog matchLog = new MatchLog();
        Match match = new Match(id, cs, seats.get(0).version(), tokens, delay, timers, props.reconnectWaitMs(),
                matchLog);
        matches.put(id, match);
        Map<String, Object> config = config(seats, difficulty);
        // 장부는 메모리 맵뿐이라 Lobby 잠금 안에서 불러도 된다 (계정 잠금·DB 없음)
        economy.coopStarted(id, seats.get(0).version(), config, difficulty, matchLog,
                List.of(seats.get(0).account(), seats.get(1).account()), friend);
        for (int s = 0; s < Match.SEATS; s++) {
            State st = clients.get(cs[s]);
            if (st != null) {
                st.seat = s; // seat 먼저: 잠금 없이 읽는 relay가 새 판 + 옛 자리를 보지 않게 (25 §2)
                st.match = match;
            }
            cs[s].send(Messages.msg("matched", "match_id", id, "token", tokens[s], "player", s,
                    "config", config, "delay", delay));
        }
        List<String> accs = List.of(seats.get(0).account(), seats.get(1).account());
        List<Client> clientsOf = List.of(cs);
        return () -> economy.coopSpend(id, accs, clientsOf);
    }

    private Map<String, Object> config(List<Waiting> seats, int difficulty) {
        List<Integer> bonus = new ArrayList<>();
        List<Integer> speed = new ArrayList<>();
        List<Map<String, Integer>> levels = new ArrayList<>();
        List<Map<String, Integer>> relics = new ArrayList<>();
        for (Waiting w : seats) {
            bonus.add(w.meta().facilityBonus());
            speed.add(w.meta().maxSpeed());
            levels.add(w.meta().unitMetaLevels());
            relics.add(w.meta().relicLevels());
        }
        Map<String, Object> config = new java.util.LinkedHashMap<>();
        config.put("seed_value", 1 + rng.nextInt(2147483646));
        config.put("difficulty", difficulty);
        config.put("solo", false);
        config.put("facility_bonus", bonus);
        config.put("max_speed", speed);
        config.put("unit_meta_levels", levels);
        config.put("relic_levels", relics); // 151 §3
        return config;
    }

    private String token() {
        byte[] b = new byte[16];
        rng.nextBytes(b);
        return HexFormat.of().formatHex(b);
    }
}
