package com.fabdefense.server.game;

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
        String queueKey;
        String roomCode;
    }

    private record Waiting(Client client, int difficulty, Meta meta, String version) {
    }

    private final GameProperties props;
    private final RandomGenerator rng;
    private final Timers timers;
    private final Accounts accounts;
    private final Map<Client, State> clients = new ConcurrentHashMap<>();
    private final Map<String, Deque<Waiting>> queues = new HashMap<>();
    private final Map<String, Waiting> rooms = new HashMap<>();
    private final Map<String, Match> matches = new ConcurrentHashMap<>();

    public Lobby(GameProperties props, RandomGenerator rng, Timers timers, Accounts accounts) {
        this.props = props;
        this.rng = rng;
        this.timers = timers;
        this.accounts = accounts;
    }

    public void handle(Client c, JsonNode m) {
        State st = clients.computeIfAbsent(c, k -> new State());
        try {
            String t = Messages.type(m);
            switch (t) {
                case "ping" -> c.send(Messages.msg("pong"));
                case "turn" -> relay(c, st, Messages.turn(m));
                case "hash" -> relay(c, st, Messages.hash(m));
                case "hello" -> hello(c, st, Messages.hello(m));
                case "register" -> register(c, st);
                case "profile_get" -> profileGet(c, st);
                case "profile_put" -> profilePut(c, st, Messages.profilePut(m));
                case "find_random" -> findRandom(c, st, Messages.difficulty(m), Messages.meta(m));
                case "create_room" -> {
                    int difficulty = Messages.difficulty(m);
                    Meta meta = Messages.meta(m);
                    if (loggedIn(c, st)) {
                        createRoom(c, st, difficulty, meta);
                    }
                }
                case "join_room" -> {
                    String code = Messages.code(m);
                    Meta meta = Messages.meta(m);
                    if (loggedIn(c, st)) {
                        joinRoom(c, st, code, meta);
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

    private void profileGet(Client c, State st) throws BadRequest {
        if (!loggedIn(c, st)) {
            return;
        }
        AccountStore.StoredProfile p = accounts.profile(st.account);
        c.send(Messages.msg("profile", "rev", p == null ? 0L : p.rev(),
                "data", p == null ? null : Messages.parseStored(p.data())));
    }

    private void profilePut(Client c, State st, Messages.ProfilePut put) throws BadRequest {
        if (!loggedIn(c, st)) {
            return;
        }
        if (accounts.putProfile(st.account, put.rev(), put.data())) {
            c.send(Messages.msg("profile_saved", "rev", put.rev()));
        } else {
            c.send(Messages.msg("profile_stale", "rev", accounts.storedRev(st.account)));
        }
    }

    /** 연결이 닫힘: 대기·방에서 빼고, 판이면 재접속 대기 (27 §3). */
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

    /** 로그인·제재 확인은 잠금 밖에서 (29 §3). 친구 방은 막지 않는다. */
    private void findRandom(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        if (!loggedIn(c, st)) {
            return;
        }
        long seconds = accounts.restrictedSeconds(st.account);
        if (seconds > 0) {
            c.send(Messages.msg("error", "code", "MATCH_RESTRICTED", "seconds", seconds));
            return;
        }
        findRandomLocked(c, st, difficulty, meta);
    }

    private synchronized void findRandomLocked(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        String key = st.version + "|" + difficulty;
        Deque<Waiting> q = queues.computeIfAbsent(key, k -> new ArrayDeque<>());
        Waiting me = new Waiting(c, difficulty, meta, st.version);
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
        start(List.of(other, me), difficulty);
    }

    private synchronized void createRoom(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        String code = RoomCodes.next(rooms.keySet(), rng);
        rooms.put(code, new Waiting(c, difficulty, meta, st.version));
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
        start(List.of(host, new Waiting(c, host.difficulty(), meta, st.version)), host.difficulty());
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

    private void start(List<Waiting> seats, int difficulty) {
        String id = UUID.randomUUID().toString();
        Client[] cs = {seats.get(0).client(), seats.get(1).client()};
        String[] tokens = {token(), token()};
        int rttA = cs[0].rttMs();
        int rttB = cs[1].rttMs();
        int delay = InputDelay.turns(rttA, rttB, props.inputDelayTurns(), props.maxInputDelayTurns());
        log.info("match {}: rtt {}/{}, delay {}", id, rttA, rttB, delay);
        Match match = new Match(id, cs, seats.get(0).version(), tokens, delay, timers, props.reconnectWaitMs());
        matches.put(id, match);
        Map<String, Object> config = config(seats, difficulty);
        for (int s = 0; s < Match.SEATS; s++) {
            State st = clients.get(cs[s]);
            if (st != null) {
                st.seat = s; // seat 먼저: 잠금 없이 읽는 relay가 새 판 + 옛 자리를 보지 않게 (25 §2)
                st.match = match;
            }
            cs[s].send(Messages.msg("matched", "match_id", id, "token", tokens[s], "player", s,
                    "config", config, "delay", delay));
        }
    }

    private Map<String, Object> config(List<Waiting> seats, int difficulty) {
        List<Integer> bonus = new ArrayList<>();
        List<Integer> speed = new ArrayList<>();
        List<Map<String, Integer>> levels = new ArrayList<>();
        for (Waiting w : seats) {
            bonus.add(w.meta().facilityBonus());
            speed.add(w.meta().maxSpeed());
            levels.add(w.meta().unitMetaLevels());
        }
        return Messages.msg("config", "seed_value", 1 + rng.nextInt(2147483646), "difficulty", difficulty,
                "solo", false, "facility_bonus", bonus, "max_speed", speed, "unit_meta_levels", levels);
    }

    private String token() {
        byte[] b = new byte[16];
        rng.nextBytes(b);
        return HexFormat.of().formatHex(b);
    }
}
