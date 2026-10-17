package com.fabdefense.server.game;

import com.fabdefense.server.appver.AppVersions;
import com.fabdefense.server.auth.AuthFailure;
import com.fabdefense.server.auth.SocialLogin;
import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.MatchLog;
import com.fabdefense.server.econ.MetaOp;
import com.fabdefense.server.ops.WindowLimiter;
import com.fabdefense.server.telemetry.PlayEvents;
import tools.jackson.databind.JsonNode;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.HashSet;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * 연결 상태, 랜덤 대기열, 친구 방, 판 목록 (구현사항 25 §3).
 * 대기·방 변경은 자기 자신으로 잠그고, 판 안 릴레이는 Match가 잠근다.
 * 계정(DB) 호출은 잠금 밖에서만 한다 (29 §3). 한 연결의 메시지는 차례로 온다.
 * 여러 노드 모드(cluster != null, 248 §5): 랜덤 대기표·방 코드를 ClusterStore(DB)에도 적고, 상대가 다른 노드에 있으면
 * redirect로 그 노드에 다시 붙게 한다. 잠금 안에서 뺀 표·코드의 DB 지우기는 dbLater에 모아 잠금 밖에서 한다.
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
        /** 이 연결의 DB 대기표 (여러 노드 모드에서 기다릴 때) */
        String ticket;
        /** hello의 route: redirect를 알아듣는다 (248 §5-2) */
        volatile boolean route;
        /** 토큰 통 (287 §2-1): turn·hash / 그 밖. 제한이 꺼졌으면 null */
        TokenBucket relayBucket;
        TokenBucket requestBucket;
        /** 이 연결에서 register를 했나 (287 §2-2, hello 뒤에도 남는다) */
        boolean registered;
    }

    /** ticket: DB 대기표 (여러 노드 모드 랜덤 대기만), hop: 이 요청이 옮겨 온 수 */
    private record Waiting(Client client, int difficulty, Meta meta, String version, String account, String ticket,
            boolean route, int hop) {
        Waiting(Client client, int difficulty, Meta meta, String version, String account) {
            this(client, difficulty, meta, version, account, null, false, 0);
        }
    }

    /** 드레인 상태 (248 §4-5) */
    public record DrainStatus(String node, boolean draining, int matches, int openResults, int rooms, int waiting,
            int clients) {
    }

    /** sweep에서 목록에 없는 이 노드 줄을 지우기 전 기다림: 표를 넣고 대기열에 올리기 전의 짧은 틈 */
    static final long ORPHAN_MS = 30_000;
    /** 드레인: 끝난 협동 판의 결과를 이만큼만 기다린다 (248 §4-5) */
    static final long DRAIN_RESULT_GRACE_MS = 120_000;
    /** 랜덤 대기표 잡기 되풀이 (이 노드 표인데 기다리는 사람이 이미 떠난 경우) */
    private static final int TAKE_TRIES = 4;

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
    /** 여러 노드 모드 (없으면 한 대 모드) */
    private final Cluster cluster;
    /** 드레인 중 (248 §8-1): 새 랜덤 대기·새 방을 받지 않는다 */
    private volatile boolean draining;
    /** 드레인을 시작한 때 (판 장부 시계). 드레인 중이 아니면 Long.MAX_VALUE */
    private volatile long drainSince = Long.MAX_VALUE;
    /** 다른 노드가 새 대기·방을 받을 수 있다 (sweep마다 DB에서). 아니면 드레인 중 redirect 대신 바로 DRAINING */
    private volatile boolean othersReady;
    /** 지난 sweep에서 옮기지 못한 기다리는 표 (다음 sweep엔 나이 상관없이 옮긴다) */
    private Set<String> stuckTickets = Set.of();
    /** 잠금 안에서 모은 DB 일 (표·방 코드 지우기) — 잠금 밖에서 한다 */
    private final ConcurrentLinkedQueue<Runnable> dbLater = new ConcurrentLinkedQueue<>();
    /** 플레이 기록 받기 (262 §4-2). 없으면 welcome에 깃발이 없고 events는 OFF */
    private volatile PlayEvents telemetry;
    /** 앱 버전 정책 (291 §4-3). 없으면 welcome에 app이 없다 */
    private volatile AppVersions appVersions;
    /** 단조 ms 시계 (287 §2·§3): 토큰 통·닉네임·등록 제한·턴 시간 상한 — 지난 시간만 잰다 (벽시계가 뛰어도 안 흔들림). 테스트가 돌린다 */
    private volatile LongSupplier clock = Lobby::monoMs;
    /** 턴 시간 상한의 턴 최소 ms (287 §3-1, econ.min-turn-ms). 0이면 끔 */
    private volatile long relayMinTurnMs;
    /** IP당 등록 수 (287 §2-2, 1시간 창) */
    private final WindowLimiter registerLimiter;
    /** 계정 → 마지막 닉네임 바꾸기 시도 ms (287 §2-3) */
    private final Map<String, Long> nicknameAt = new ConcurrentHashMap<>();
    static final long REGISTER_WINDOW_MS = 3_600_000L;
    static final int LIMIT_KEYS = 50_000;

    public Lobby(GameProperties props, RandomGenerator rng, Timers timers, Accounts accounts, Economy economy) {
        this(props, rng, timers, accounts, economy, null);
    }

    /** social null이면 auth 요청은 모두 PROVIDER_OFF */
    public Lobby(GameProperties props, RandomGenerator rng, Timers timers, Accounts accounts, Economy economy,
            SocialLogin social) {
        this(props, rng, timers, accounts, economy, social, null);
    }

    /** cluster null이면 한 대 모드. 있으면 이 노드 이름의 옛 DB 줄을 지우고 시작한다 */
    public Lobby(GameProperties props, RandomGenerator rng, Timers timers, Accounts accounts, Economy economy,
            SocialLogin social, Cluster cluster) {
        this.cluster = cluster;
        if (cluster != null) {
            cluster.store().clearNode(cluster.nodeId());
        }
        this.social = social;
        this.props = props;
        this.rng = rng;
        this.timers = timers;
        this.accounts = accounts;
        this.economy = economy;
        this.registerLimiter = new WindowLimiter(REGISTER_WINDOW_MS, LIMIT_KEYS, props.registerPerIpHour());
        if (economy != null) {
            economy.onProfilePush(this::pushProfile);
            if (cluster != null) {
                economy.setNode(cluster.nodeId()); // 사건·줄에 적을 이 노드 이름 (WsConfig도 같은 값을 준다)
                lastNodeEvent = economy.lastNodeEventId(); // 켜기 전 사건은 건너뛴다 (317 §3)
            }
        }
        refreshNode(false);
    }

    /** 마지막으로 읽은 노드 사이 사건 id (317 §3) */
    private volatile long lastNodeEvent;
    static final int NODE_EVENT_BATCH = 200;

    /** 단조 ms (System.nanoTime 기반 — 벽시계·DB 시각이 아니다) */
    public static long monoMs() {
        return System.nanoTime() / 1_000_000;
    }

    /** 시계를 바꾼다 (테스트) */
    public void setClock(LongSupplier clock) {
        this.clock = clock;
    }

    /** 턴 시간 상한을 켠다 (WsConfig: econ.min-turn-ms — 판 결과 검사와 한 설정, 287 §3-1). 0이면 끔 */
    public void setRelayMinTurnMs(long minTurnMs) {
        this.relayMinTurnMs = minTurnMs;
    }

    /** 이 연결이 올바른 hello를 했나 (287 §1-2: 5초 안에 없으면 소켓이 닫는다) */
    public boolean greeted(Client c) {
        State st = clients.get(c);
        return st != null && st.version != null;
    }

    /** 큰 메시지(1M)를 받아도 되는 연결: 로그인했거나 판 자리가 있음 (287 §1-1). 아니면 16K */
    public boolean trusted(Client c) {
        State st = clients.get(c);
        return st != null && (st.account != null || st.match != null);
    }

    /** JSON이 아닌 메시지: 그 밖 통에서 하나 쓰고 BAD_REQUEST (287 §2-1) */
    public void handleInvalid(Client c) {
        State st = clients.computeIfAbsent(c, k -> new State());
        if (!take(st, false)) {
            rateLimited(c);
            return;
        }
        c.send(Messages.error("BAD_REQUEST"));
    }

    /** 통에서 하나. 제한이 꺼졌으면 늘 true */
    private boolean take(State st, boolean relay) {
        double rate = relay ? props.relayRate() : props.requestRate();
        int burst = relay ? props.relayBurst() : props.requestBurst();
        if (rate <= 0 || burst <= 0) {
            return true;
        }
        long now = clock.getAsLong();
        TokenBucket b;
        synchronized (st) {
            b = relay ? st.relayBucket : st.requestBucket;
            if (b == null) {
                b = new TokenBucket(rate, burst, now);
                if (relay) {
                    st.relayBucket = b;
                } else {
                    st.requestBucket = b;
                }
            }
        }
        return b.take(now);
    }

    /** 요청이 너무 잦음 (287 §2-1·§2-2): 알리고 1008로 닫는다. 닫힘은 소켓이 disconnected로 넘긴다 */
    private void rateLimited(Client c) {
        log.info("rate limited connection closed");
        c.send(Messages.error("RATE_LIMITED"));
        c.close(1008, "rate limited");
    }

    /** 닉네임 바꾸기 5초 (287 §2-3): 너무 이르면 true (그 시도는 세지 않는다) */
    private boolean nicknameTooSoon(String account) {
        long cool = props.nicknameCooldownMs();
        if (cool <= 0) {
            return false;
        }
        long now = clock.getAsLong();
        Long last = nicknameAt.get(account);
        if (last != null && now - last < cool) {
            return true;
        }
        if (nicknameAt.size() >= LIMIT_KEYS) {
            nicknameAt.values().removeIf(t -> now - t >= cool);
        }
        nicknameAt.put(account, now);
        return false;
    }

    /** 플레이 기록 받기를 붙인다 (WsConfig). 꺼진 것이면 붙이지 않은 것과 같다 */
    public void setTelemetry(PlayEvents t) {
        this.telemetry = t;
    }

    /**
     * 이 계정으로 로그인한 연결 모두에 (환불 회수 뒤 프로필, 246 §7). 로비 잠금 없이. 여러 노드면 다른 노드의 연결도 받게
     * profile 사건을 적는다 (317 §3)
     */
    public void pushProfile(String account, Map<String, Object> msg) {
        sendToAccount(account, msg);
        if (cluster != null) {
            try {
                economy.nodeEvent("profile", account);
            } catch (RuntimeException ex) {
                log.warn("node event profile {}: {}", account, ex.toString());
            }
        }
    }

    /** 이 노드의 그 계정 연결 모두에. 보낸 수 */
    private int sendToAccount(String account, Map<String, Object> msg) {
        int n = 0;
        for (Map.Entry<Client, State> e : clients.entrySet()) {
            if (account.equals(e.getValue().account)) {
                try {
                    e.getKey().send(msg);
                    n++;
                } catch (RuntimeException ex) {
                    log.debug("profile push failed", ex);
                }
            }
        }
        return n;
    }

    private boolean hasAccount(String account) {
        for (State st : clients.values()) {
            if (account.equals(st.account)) {
                return true;
            }
        }
        return false;
    }

    /**
     * 다른 노드가 쓴 사건 (317 §3, sweep마다): logout → 그 계정 연결의 로그인을 푼다, profile → 그 계정 연결이 있으면 새
     * 프로필을 보낸다. 잠금 밖
     */
    void pollNodeEvents() {
        if (cluster == null || economy == null) {
            return;
        }
        List<AccountStore.NodeEvent> events = economy.nodeEvents(lastNodeEvent, NODE_EVENT_BATCH);
        for (AccountStore.NodeEvent ev : events) {
            lastNodeEvent = Math.max(lastNodeEvent, ev.id());
            try {
                switch (ev.kind()) {
                    case "logout" -> {
                        logoutAll(ev.account());
                        log.info("account {} logged out here by node {}", ev.account(), ev.node());
                    }
                    case "profile" -> {
                        if (hasAccount(ev.account())) {
                            sendToAccount(ev.account(), economy.profile(ev.account()));
                        }
                    }
                    default -> log.debug("node event {} ignored", ev.kind());
                }
            } catch (RuntimeException ex) {
                log.warn("node event {} {}: {}", ev.kind(), ev.account(), ex.toString());
            }
        }
    }

    public void handle(Client c, JsonNode m) {
        State st = clients.computeIfAbsent(c, k -> new State());
        JsonNode tn = m == null ? null : m.get("t");
        String raw = tn != null && tn.isString() ? tn.asString() : "";
        // ping(앱 살려 두기, 5초마다)은 세지 않는다 — 메타 요청과 같은 통을 깎지 않게 (287 §2-1)
        if (!raw.equals("ping") && !take(st, raw.equals("turn") || raw.equals("hash"))) {
            rateLimited(c); // 처리하지 않는다 (287 §2-1)
            return;
        }
        boolean relay = false;
        try {
            String t = Messages.type(m);
            relay = t.equals("turn") || t.equals("hash") || t.equals("ping");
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
                        if (op.op().equals("nickname") && nicknameTooSoon(st.account)) {
                            c.send(Messages.msg("meta_result", "id", op.id(), "ok", false, "code", "TOO_SOON"));
                        } else {
                            economy.meta(c, st.account, st.version, op);
                        }
                    }
                }
                case "find_random" -> findRandom(c, st, Messages.difficulty(m), Messages.ticket(m), Messages.hop(m));
                case "create_room" -> {
                    int difficulty = Messages.difficulty(m);
                    int hop = Messages.hop(m);
                    if (loggedIn(c, st) && hasWafers(c, st)) {
                        createRoom(c, st, difficulty, hop, economy.matchMeta(st.account));
                    }
                }
                case "join_room" -> {
                    String code = Messages.code(m);
                    int hop = Messages.hop(m);
                    if (loggedIn(c, st) && hasWafers(c, st)) {
                        joinRoom(c, st, code, hop, economy.matchMeta(st.account));
                    }
                }
                case "cancel" -> cancel(c, st);
                case "leave" -> leave(c, st);
                case "rejoin" -> rejoin(c, st, Messages.matchId(m), Messages.token(m));
                case "snapshot" -> snapshot(c, st, Messages.snapshot(m));
                case "events" -> c.send(events(st, m));
                default -> throw new BadRequest("t");
            }
        } catch (BadRequest e) {
            c.send(Messages.error("BAD_REQUEST"));
        } catch (IllegalStateException e) {
            if (st.account == null || e.getMessage() == null || !e.getMessage().startsWith("deleted account")) {
                throw e;
            }
            // 317 §3: 다른 노드가 지운 계정의 요청이 logout 사건보다 먼저 왔다 (DB가 막았다, 29 §3) — 로그인을 풀고 알린다
            log.info("account {} deleted elsewhere — logged out", st.account);
            logoutAll(st.account);
            c.send(Messages.error("AUTH_REQUIRED"));
        } finally {
            recordLeave(st);
            Runnable r = st.afterLock;
            st.afterLock = null;
            if (r != null) {
                r.run();
            }
            if (!relay) {
                flushDb(); // 판 릴레이 스레드는 DB를 기다리지 않는다: 쌓은 쪽이 스스로 비운다 (sweep도 비운다)
            }
        }
    }

    /** 잠금 밖: 모아 둔 DB 일. 실패해도 다른 일은 한다 (남은 줄은 sweep이 치운다) */
    private void flushDb() {
        Runnable r;
        while ((r = dbLater.poll()) != null) {
            try {
                r.run();
            } catch (RuntimeException e) {
                log.warn("cluster store: {}", e.toString());
            }
        }
        if (economy != null) {
            try {
                economy.book().flushEnded(); // 끝난 협동 판의 기록 (317 §4-1)
            } catch (RuntimeException e) {
                log.warn("match book: {}", e.toString());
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
        // 앱 버전 정책은 잠금 밖에서 (가끔 DB를 다시 읽는다, 291 §4-2)
        AppVersions av = appVersions;
        Map<String, Object> app = av == null ? Map.of() : av.forClient();
        helloLocked(c, st, h.version(), account, failed, h.route(), app);
    }

    private synchronized void helloLocked(Client c, State st, String version, String account, boolean failed,
            boolean route, Map<String, Object> app) {
        detachWaiting(c, st);
        st.version = version;
        st.account = account;
        st.route = route;
        Map<String, Object> reply = failed ? Messages.error("AUTH_FAILED") : welcome();
        // 로그인 못 하는 앱도 업데이트 안내를 받는다 (291 §3)
        if (!app.isEmpty()) {
            reply.put("app", app);
        }
        c.send(reply);
    }

    /** 앱 버전 정책 (291 §4-3): welcome·hello AUTH_FAILED에 app */
    public void setAppVersions(AppVersions v) {
        this.appVersions = v;
    }

    /** 여러 노드 모드만 node·draining을 싣는다 (248 §4-3). 플레이 기록을 받으면 events (262 §3-2). 앱 버전 정책 app은 hello가 (291). 데이터 버전 data (329) */
    private Map<String, Object> welcome() {
        Map<String, Object> w = Messages.msg("welcome");
        PlayEvents t = telemetry;
        if (t != null && t.enabled()) {
            w.put("events", true);
        }
        if (cluster != null) {
            w.put("node", cluster.nodeId());
            if (draining) {
                w.put("draining", true);
            }
        }
        // 329 §3-4: 이 노드의 데이터 판 버전 — 앱이 다르면 data_get으로 받는다
        String data = economy == null ? null : economy.dataVersion();
        if (data != null) {
            w.put("data", data);
        }
        return w;
    }

    /** 플레이 기록 (262 §4-2): 늘 events_result로 답한다 (BadRequest를 던지지 않는다 — id 없는 error가 다른 요청을 끝내지 않게) */
    private Map<String, Object> events(State st, JsonNode m) {
        PlayEvents t = telemetry;
        if (t == null) {
            Map<String, Object> out = Messages.msg("events_result", "ok", false, "code", "OFF");
            JsonNode id = m.get("id");
            if (id != null && id.isIntegralNumber() && id.canConvertToLong()) {
                out.put("id", id.asLong());
            }
            return out;
        }
        return t.accept(st.version == null ? null : st.account, m);
    }

    /** 이 노드 이름, 한 대 모드면 null */
    public String nodeId() {
        return cluster == null ? null : cluster.nodeId();
    }

    private void register(Client c, State st) throws BadRequest {
        if (st.version == null || st.account != null || st.registered) {
            throw new BadRequest("register"); // 연결당 한 번 (287 §2-2)
        }
        String ip = c.ip();
        int perIp = props.registerPerIpHour();
        if (ip != null && perIp > 0 && !registerLimiter.tryCount(ip, perIp, clock.getAsLong())) {
            rateLimited(c);
            return;
        }
        st.registered = true;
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
        if (cluster != null) {
            economy.nodeEvent("logout", account); // 다른 노드의 연결도 (317 §3)
        }
        flushDb();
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
        flushDb();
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
            if (economy != null) {
                economy.book().ended(match.id());
            }
        }
    }

    /**
     * 잠금 밖 (계정 잠금·DB): 판 하나를 시작할 웨이퍼가 없으면 NO_WAFERS (119 §3).
     * 289 §1-2: 서버가 모르는 앱 데이터 버전이면 UPDATE_REQUIRED (판 결과를 확인할 수 없다)
     */
    private boolean hasWafers(Client c, State st) {
        if (!economy.acceptsVersion(st.version)) {
            c.send(Messages.error("UPDATE_REQUIRED"));
            return false;
        }
        if (economy.canStartCoop(st.account)) {
            return true;
        }
        c.send(Messages.error("NO_WAFERS"));
        return false;
    }

    /** 로그인·제재 확인·판 값(서버 프로필, 37 §4)은 잠금 밖에서 (29 §3). 친구 방은 막지 않는다. */
    private void findRandom(Client c, State st, int difficulty, String ticket, int hop) throws BadRequest {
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
        Meta meta = economy.matchMeta(st.account);
        if (cluster == null) {
            findRandomLocked(c, st, difficulty, meta);
        } else {
            findRandomCluster(c, st, difficulty, meta, ticket, hop);
        }
    }

    private synchronized void findRandomLocked(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        if (draining) {
            c.send(Messages.error("DRAINING"));
            return;
        }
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

    private void createRoom(Client c, State st, int difficulty, int hop, Meta meta) throws BadRequest {
        if (cluster == null) {
            createRoomLocked(c, st, difficulty, meta);
            return;
        }
        prepareLocked(c, st);
        flushDb();
        if (draining) {
            refuseDraining(c, st, hop);
            return;
        }
        // 코드는 잠금 밖에서 DB에 잡는다: 여러 노드 사이에서도 코드가 하나 (248 §5-5)
        long now = cluster.now();
        for (int i = 0; i < 10; i++) {
            String code = RoomCodes.next(Set.of(), rng);
            if (cluster.store().reserveRoom(code, cluster.nodeId(), now)) {
                openRoomLocked(c, st, difficulty, meta, code, hop);
                return;
            }
        }
        c.send(Messages.error("ROOM_BUSY"));
    }

    private synchronized void createRoomLocked(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        if (draining) {
            c.send(Messages.error("DRAINING"));
            return;
        }
        String code = RoomCodes.next(rooms.keySet(), rng);
        rooms.put(code, new Waiting(c, difficulty, meta, st.version, st.account));
        st.roomCode = code;
        c.send(Messages.msg("room_created", "code", code));
    }

    /** 여러 노드 모드: DB에 잡은 코드로 방을 연다. 그사이 연결이 떠났거나 드레인이 시작됐으면 코드를 푼다 */
    private synchronized void openRoomLocked(Client c, State st, int difficulty, Meta meta, String code, int hop) {
        String node = cluster.nodeId();
        if (!stillIdle(c, st) || rooms.containsKey(code) || draining) {
            dbLater.add(() -> cluster.store().releaseRoom(code, node));
            if (draining && clients.get(c) == st) {
                refuseDraining(c, st, hop);
            }
            return;
        }
        rooms.put(code, new Waiting(c, difficulty, meta, st.version, st.account));
        st.roomCode = code;
        c.send(Messages.msg("room_created", "code", code));
    }

    private void joinRoom(Client c, State st, String code, int hop, Meta meta) throws BadRequest {
        if (joinRoomLocked(c, st, code, meta)) {
            return;
        }
        // 이 노드에 없는 방: 다른 노드에 있으면 그 노드로 (248 §5-5). 드레인 중에도 들어가기는 받는다
        if (cluster != null && canMove(st, hop)) {
            flushDb();
            String node = cluster.store().roomNode(code, cluster.now());
            if (node != null && !node.equals(cluster.nodeId())) {
                redirect(c, node, null);
                return;
            }
        }
        c.send(Messages.error("ROOM_NOT_FOUND"));
    }

    /** 이 노드에서 처리했으면 true, 방이 이 노드에 없으면 false */
    private synchronized boolean joinRoomLocked(Client c, State st, String code, Meta meta) throws BadRequest {
        prepare(c, st);
        Waiting host = rooms.get(code);
        if (host == null) {
            return false;
        }
        if (host.client() == c) {
            c.send(Messages.error("ROOM_NOT_FOUND"));
            return true;
        }
        if (!host.version().equals(st.version)) {
            c.send(Messages.error("VERSION_MISMATCH"));
            return true;
        }
        rooms.remove(code);
        State hs = clients.get(host.client());
        if (hs != null) {
            hs.roomCode = null;
        }
        if (cluster != null) {
            String node = cluster.nodeId();
            dbLater.add(() -> cluster.store().releaseRoom(code, node));
        }
        st.afterLock = start(List.of(host, new Waiting(c, host.difficulty(), meta, st.version, st.account)),
                host.difficulty(), true);
        return true;
    }

    /**
     * 여러 노드 랜덤 매칭 (248 §5-4). 이 노드에서 기다리는 사람이 있으면 바로 짝, 아니면 DB 대기표:
     * 가장 오래된 열린 표를 잡아 이 노드 것이면 짝, 다른 노드 것이면 redirect, 없으면 내 표를 넣고 기다린다.
     */
    private void findRandomCluster(Client c, State st, int difficulty, Meta meta, String ticket, int hop)
            throws BadRequest {
        String key = st.version + "|" + difficulty;
        Waiting me = new Waiting(c, difficulty, meta, st.version, st.account, null, st.route, hop);
        if (pairLocked(c, st, key, me, ticket, true)) {
            return;
        }
        flushDb(); // 앞서 뺀 표 지우기가 먼저: 떠난 사람(내 옛 표 포함)의 표를 잡지 않게
        ClusterStore store = cluster.store();
        String node = cluster.nodeId();
        long now = cluster.now();
        if (draining) {
            moveAway(me); // 다른 노드의 열린 표로, 없으면 게이트웨이로
            return;
        }
        ClusterStore.Scope scope = canMove(st, hop) ? ClusterStore.Scope.ANY : ClusterStore.Scope.SELF;
        String mine = token();
        for (int i = 0; i < TAKE_TRIES; i++) {
            ClusterStore.Ticket t = store.takeOrPut(key, mine, node, true, scope, now);
            if (t == null) {
                enqueueLocked(c, st, key, new Waiting(c, difficulty, meta, st.version, st.account, mine, st.route,
                        hop));
                return;
            }
            if (!t.node().equals(node)) {
                redirect(c, t.node(), t.ticket());
                return;
            }
            if (pairLocked(c, st, key, me, t.ticket(), false)) {
                return;
            }
            // 이 노드 표인데 기다리는 사람이 없다 (떠났고 지우기가 아직 안 됐다)
            store.removeTicket(t.ticket());
        }
        c.send(Messages.error("SERVER_BUSY"));
    }

    /**
     * 잠금 안: 이 노드 대기열(key)에서 짝을 찾아 판을 연다. ticket이 있으면 그 표의 사람을 먼저,
     * anyLocal이면 그 밖에 이 노드에서 기다리는 아무나. prepare(대기·방·판에서 빼기)는 anyLocal(처음 부를 때)만.
     */
    private synchronized boolean pairLocked(Client c, State st, String key, Waiting me, String ticket,
            boolean anyLocal) throws BadRequest {
        if (anyLocal) {
            prepare(c, st);
        }
        if (draining || !stillIdle(c, st)) {
            return false;
        }
        Deque<Waiting> q = queues.get(key);
        if (q == null) {
            return false;
        }
        Waiting other = null;
        if (ticket != null) {
            other = q.stream().filter(w -> ticket.equals(w.ticket()) && w.client() != c).findFirst().orElse(null);
        }
        if (other == null && anyLocal) {
            other = q.stream().filter(w -> w.client() != c).findFirst().orElse(null);
        }
        if (other == null) {
            return false;
        }
        pairWithWaiting(q, key, other, me, st);
        return true;
    }

    /** 잠금 안: 기다리던 other(자리 0)와 me를 짝짓는다. other의 표는 잠금 밖에서 지운다 */
    private void pairWithWaiting(Deque<Waiting> q, String key, Waiting other, Waiting me, State st) {
        q.remove(other);
        if (q.isEmpty()) {
            queues.remove(key);
        }
        State os = clients.get(other.client());
        if (os != null) {
            os.queueKey = null;
            os.ticket = null;
        }
        removeTicketLater(other.ticket());
        st.afterLock = start(List.of(other, me), other.difficulty(), false);
    }

    /** 잠금 안: DB에 넣은 표로 이 노드 대기열에 선다. 그사이 떠났거나 드레인이 시작됐으면 표를 지운다 */
    private synchronized void enqueueLocked(Client c, State st, String key, Waiting me) {
        if (!stillIdle(c, st) || !Objects.equals(st.account, me.account()) || draining) {
            removeTicketLater(me.ticket());
            if (draining && clients.get(c) == st) {
                refuseDraining(c, st, me.hop());
            }
            return;
        }
        Deque<Waiting> q = queues.computeIfAbsent(key, k -> new ArrayDeque<>());
        Waiting other = q.peekFirst();
        if (other != null) {
            // 둘이 동시에 표를 넣은 경합: 같은 노드면 바로 짝
            removeTicketLater(me.ticket());
            pairWithWaiting(q, key, other, me, st);
            return;
        }
        q.addLast(me);
        st.queueKey = key;
        st.ticket = me.ticket();
    }

    /** 연결이 살아 있고 대기·방·판에 없다 */
    private boolean stillIdle(Client c, State st) {
        return clients.get(c) == st && st.match == null && st.queueKey == null && st.roomCode == null
                && st.account != null;
    }

    private boolean canMove(State st, int hop) {
        return cluster != null && st.route && hop < cluster.maxHops();
    }

    /** 이 요청은 그 노드에서 다시 (node "" = 게이트웨이 /ws) */
    private static void redirect(Client c, String node, String ticket) {
        Map<String, Object> m = Messages.msg("redirect", "node", node);
        if (ticket != null) {
            m.put("ticket", ticket);
        }
        log.info("redirect to {}", node.isEmpty() ? "gateway" : node);
        c.send(m);
    }

    /** 드레인 중 새 대기·방: 옮길 수 있으면 게이트웨이로(드레인 안 한 노드), 아니면 DRAINING */
    private void refuseDraining(Client c, State st, int hop) {
        if (canMove(st, hop) && othersReady) {
            redirect(c, "", null);
        } else {
            c.send(Messages.error("DRAINING"));
        }
    }

    /**
     * 드레인 시작 (248 §8-1): 새 랜덤 대기·새 방을 받지 않는다. 이 노드에서 기다리던 랜덤 대기는 다른 노드로 보내고
     * (다른 노드가 없거나 옛 클라이언트는 DRAINING), 친구를 기다리던 방은 닫고 방장에게 ROOM_CLOSED, 판 밖 연결에
     * draining을 알린다. 판·재접속·결과는 그대로.
     */
    public DrainStatus startDrain(long resultWindowMs) {
        draining = true;
        refreshNode(true); // 다른 노드가 없으면 기다리던 사람·새 요청에 바로 DRAINING (헛걸음 redirect 없이)
        List<Waiting> moved = new ArrayList<>();
        List<Client> notify = new ArrayList<>();
        List<Client> hosts = new ArrayList<>();
        synchronized (this) {
            draining = true;
            if (drainSince == Long.MAX_VALUE && economy != null) {
                drainSince = economy.book().now();
            }
            for (Map.Entry<String, Waiting> r : rooms.entrySet()) {
                Waiting host = r.getValue();
                State hs = clients.get(host.client());
                if (hs != null) {
                    hs.roomCode = null;
                }
                hosts.add(host.client());
                if (cluster != null) {
                    String code = r.getKey();
                    String node = cluster.nodeId();
                    dbLater.add(() -> cluster.store().releaseRoom(code, node));
                }
            }
            rooms.clear();
            for (Deque<Waiting> q : queues.values()) {
                moved.addAll(q);
            }
            queues.clear();
            for (Waiting w : moved) {
                State ws = clients.get(w.client());
                if (ws != null) {
                    ws.queueKey = null;
                    ws.ticket = null;
                }
                removeTicketLater(w.ticket());
            }
            for (Map.Entry<Client, State> e : clients.entrySet()) {
                State s = e.getValue();
                if (s.match == null && s.route && moved.stream().noneMatch(w -> w.client() == e.getKey())
                        && !hosts.contains(e.getKey())) {
                    notify.add(e.getKey());
                }
            }
        }
        flushDb();
        for (Client h : hosts) {
            h.send(Messages.error("ROOM_CLOSED")); // 방장은 다시 붙어 방을 새로 만든다 (다른 노드·다시 켠 뒤)
        }
        for (Waiting w : moved) {
            moveAway(w);
        }
        if (cluster != null) {
            for (Client c : notify) {
                c.send(Messages.msg("draining", "node", cluster.nodeId()));
            }
        }
        log.info("drain started: {} waiting moved, {} rooms closed, {} matches", moved.size(), hosts.size(),
                matches.size());
        return drainStatus(resultWindowMs);
    }

    /** 드레인으로 대기열에서 뺀 사람: 다른 노드의 열린 표로, 없으면 게이트웨이로, 옛 클라이언트는 DRAINING */
    private void moveAway(Waiting w) {
        if (cluster == null || !w.route() || w.hop() >= cluster.maxHops() || !othersReady) {
            w.client().send(Messages.error("DRAINING"));
            return;
        }
        String key = w.version() + "|" + w.difficulty();
        ClusterStore.Ticket t = null;
        try {
            t = cluster.store().takeOrPut(key, null, cluster.nodeId(), false, ClusterStore.Scope.OTHERS,
                    cluster.now());
        } catch (RuntimeException e) {
            log.warn("cluster store: {}", e.toString());
        }
        if (t != null) {
            redirect(w.client(), t.node(), t.ticket());
        } else {
            redirect(w.client(), "", null);
        }
    }

    /** 드레인 끝 (배포를 그만둘 때) */
    public DrainStatus stopDrain(long resultWindowMs) {
        draining = false;
        drainSince = Long.MAX_VALUE;
        refreshNode(false);
        log.info("drain stopped");
        return drainStatus(resultWindowMs);
    }

    public boolean draining() {
        return draining;
    }

    public synchronized DrainStatus drainStatus(long resultWindowMs) {
        int waiting = queues.values().stream().mapToInt(Deque::size).sum();
        // 317 §4-4: 장부가 DB라 이 노드 메모리에만 있어 잃을 결과가 없다 — open_results는 0 (필드는 남긴다)
        return new DrainStatus(nodeId(), draining, matches.size(), 0, rooms.size(), waiting, clients.size());
    }

    /**
     * 여러 노드 살려 두기 (248 §5-3, 주기 sweep-ms): 이 노드에서 같은 키로 둘 이상 기다리면 짝(경합으로 둘 다 표를 넣은 경우),
     * DB 줄 살려 두기·잡혀 간 표 다시 열기·남은 줄 치우기, 늦게 온 기다리는 사람은 다른 노드의 더 오래된 표로 옮긴다.
     */
    public void sweep() {
        if (cluster == null) {
            return;
        }
        List<Runnable> after = new ArrayList<>();
        List<String> tickets = new ArrayList<>();
        List<String> codes;
        List<Waiting> movable = new ArrayList<>();
        synchronized (this) {
            if (!draining) {
                for (var it = queues.entrySet().iterator(); it.hasNext();) {
                    Map.Entry<String, Deque<Waiting>> e = it.next();
                    Deque<Waiting> q = e.getValue();
                    while (q.size() >= 2) {
                        Waiting first = q.pollFirst();
                        Waiting second = q.pollFirst();
                        for (Waiting w : List.of(first, second)) {
                            State ws = clients.get(w.client());
                            if (ws != null) {
                                ws.queueKey = null;
                                ws.ticket = null;
                            }
                            removeTicketLater(w.ticket());
                        }
                        after.add(start(List.of(first, second), first.difficulty(), false));
                    }
                    if (q.isEmpty()) {
                        it.remove();
                    }
                }
            }
            for (Deque<Waiting> q : queues.values()) {
                for (Waiting w : q) {
                    tickets.add(w.ticket());
                    if (w.route() && w.hop() < cluster.maxHops()) {
                        movable.add(w);
                    }
                }
            }
            codes = new ArrayList<>(rooms.keySet());
        }
        for (Runnable r : after) {
            r.run();
        }
        flushDb();
        ClusterStore store = cluster.store();
        long now = cluster.now();
        try {
            store.heartbeat(cluster.nodeId(), tickets, codes, now, cluster.claimTimeoutMs(), ORPHAN_MS);
            refreshNode(true);
            pollNodeEvents(); // 317 §3
            if (economy != null) {
                economy.purgeShared(economy.book().now()); // 317 §3·§4-1 (벽시계: 사건·판 머리는 벽시계로 적는다)
            }
            Set<String> stuck = new HashSet<>();
            if (!draining) {
                for (Waiting w : movable) {
                    String key = w.version() + "|" + w.difficulty();
                    // 늦게 온 쪽이 옮긴다. 지난 sweep에도 못 옮겼으면 상대가 옮길 수 없는 연결(옛 클라이언트·hop 끝)이라
                    // 나이 상관없이 옮긴다 (248 §5-4, 굶지 않게)
                    ClusterStore.Ticket t = store.moveTo(key, w.ticket(), cluster.nodeId(), false, now);
                    if (t == null && stuckTickets.contains(w.ticket())) {
                        t = store.moveTo(key, w.ticket(), cluster.nodeId(), true, now);
                    }
                    if (t != null) {
                        moveWaiting(w, t);
                    } else {
                        stuck.add(w.ticket());
                    }
                }
            }
            stuckTickets = stuck;
        } catch (RuntimeException e) {
            log.warn("cluster sweep: {}", e.toString());
        }
    }

    /** DB에 이 노드 상태를 적고 (heartbeat면 다른 노드 상태도 읽는다). 잠금 밖 */
    private void refreshNode(boolean read) {
        if (cluster == null) {
            return;
        }
        try {
            long now = cluster.now();
            cluster.store().nodeSeen(cluster.nodeId(), !draining, now);
            if (read || draining) {
                othersReady = cluster.store().otherReady(cluster.nodeId(), now);
            }
        } catch (RuntimeException e) {
            log.warn("cluster node: {}", e.toString());
        }
    }

    /** sweep: 표를 바꾼 기다리는 사람을 그 노드로 보낸다 (그사이 짝이 됐거나 떠났으면 잡은 표는 시간이 지나 다시 열린다) */
    private void moveWaiting(Waiting w, ClusterStore.Ticket t) {
        synchronized (this) {
            State ws = clients.get(w.client());
            Deque<Waiting> q = ws == null || ws.queueKey == null ? null : queues.get(ws.queueKey);
            if (q == null || !q.remove(w)) {
                return;
            }
            if (q.isEmpty()) {
                queues.remove(ws.queueKey);
            }
            ws.queueKey = null;
            ws.ticket = null;
        }
        redirect(w.client(), t.node(), t.ticket());
    }

    private synchronized void cancel(Client c, State st) {
        detachWaiting(c, st);
    }

    private synchronized void prepareLocked(Client c, State st) throws BadRequest {
        prepare(c, st);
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
        forgetTicket(st);
        if (st.roomCode != null) {
            String code = st.roomCode;
            rooms.remove(code);
            st.roomCode = null;
            if (cluster != null) {
                String node = cluster.nodeId();
                dbLater.add(() -> cluster.store().releaseRoom(code, node));
            }
        }
    }

    /** 잠금 안: 이 연결의 DB 대기표를 잠금 밖에서 지우게 */
    private void forgetTicket(State st) {
        if (st.ticket != null) {
            removeTicketLater(st.ticket);
            st.ticket = null;
        }
    }

    private void removeTicketLater(String ticket) {
        if (ticket != null && cluster != null) {
            dbLater.add(() -> cluster.store().removeTicket(ticket));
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
        match.boundTurns(clock.getAsLong(), relayMinTurnMs, clock);
        matches.put(id, match);
        Map<String, Object> config = config(seats, difficulty);
        // 272 §3-3: 닉네임은 config 밖 (녹화·재생 검증에 들어가지 않게)
        List<Map<String, Object>> names = new ArrayList<>();
        for (Waiting w : seats) {
            names.add(w.meta().nicknameMap());
        }
        names = java.util.Collections.unmodifiableList(names);
        match.setNames(names);
        // 장부는 메모리 맵뿐이라 Lobby 잠금 안에서 불러도 된다 (계정 잠금·DB 없음)
        economy.coopStarted(id, seats.get(0).version(), config, difficulty, matchLog,
                List.of(seats.get(0).account(), seats.get(1).account()), friend);
        for (int s = 0; s < Match.SEATS; s++) {
            State st = clients.get(cs[s]);
            if (st != null) {
                st.seat = s; // seat 먼저: 잠금 없이 읽는 relay가 새 판 + 옛 자리를 보지 않게 (25 §2)
                st.match = match;
            }
            Map<String, Object> matched = Messages.msg("matched", "match_id", id, "token", tokens[s], "player", s,
                    "config", config, "delay", delay, "names", names);
            if (cluster != null) {
                matched.put("node", cluster.nodeId()); // 판 노드: 재접속·판 결과가 여기로 (248 §4-3)
            }
            cs[s].send(matched);
        }
        List<String> accs = List.of(seats.get(0).account(), seats.get(1).account());
        List<Client> clientsOf = List.of(cs);
        return () -> {
            try {
                economy.coopPersist(id); // 판 머리를 DB에 (317 §4-1) — 잠금 밖
            } catch (RuntimeException ex) {
                log.warn("match {} book persist failed", id, ex);
            }
            economy.coopSpend(id, accs, clientsOf);
        };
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
