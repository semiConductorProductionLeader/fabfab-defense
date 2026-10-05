package com.fabdefense.loadtest;

import java.net.URI;
import java.net.http.HttpClient;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicLongArray;
import tools.jackson.databind.JsonNode;

/**
 * 릴레이 부하 (207 §3): 봇 2 × 판 수가 연결 → 등록 → 랜덤 매칭 → 50ms마다 빈 turn → leave.
 * 모든 봇의 판 시계는 스케줄러 스레드 하나가 돌린다. 게이트웨이 뒤 여러 노드면 redirect를 따라 그 노드로 다시 붙는다 (248 §6).
 */
public final class RelayScenario {
    static final long TICK_MS = 50;
    static final int HASH_EVERY = 20;
    static final long PING_MS = 5000;
    static final long MATCH_WAIT_MS = 30000;
    static final long TAIL_MS = 30000;
    /** redirect를 따라가는 수 한도 (클라이언트 ServerMatchmaker.MAX_HOPS와 같다) */
    static final int MAX_HOPS = 3;
    /** 마지막 턴을 보낸 뒤 되돌아올 턴을 기다리는 시간 */
    static final long ECHO_WAIT_MS = 5000;
    /** 단계 끝에 닫기 답을 기다리는 시간. 넘으면 끊는다 (다음 단계에 연결이 남지 않게) */
    static final long CLOSE_WAIT_MS = 2000;

    private final HttpClient http;
    private final URI url;
    private final String version;
    private final int turns;
    private final int ramp;

    public RelayScenario(HttpClient http, URI url, String version, int turns, int ramp) {
        this.http = http;
        this.url = url;
        this.version = version;
        this.turns = turns;
        this.ramp = Math.max(1, ramp);
    }

    private volatile List<BotClient> lastClients = List.of();

    enum Phase { CONNECTING, REGISTERING, WAITING, PLAYING, DONE, FAILED }

    /** 한 단계를 돌리고 결과를 돌려준다 */
    public RelayResult run(int pairs) {
        Level lv = new Level(pairs * 2, stageVersion(pairs));
        long start = System.currentTimeMillis();
        long connectMs = lv.bots.size() * 1000L / ramp;
        long deadline = start + connectMs + MATCH_WAIT_MS + turns * TICK_MS + TAIL_MS;
        ScheduledExecutorService sched = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "load-bots");
            t.setDaemon(true);
            return t;
        });
        try {
            for (int i = 0; i < lv.bots.size(); i++) {
                Bot b = lv.bots.get(i);
                sched.schedule(() -> connect(lv, b), i * 1000L / ramp, TimeUnit.MILLISECONDS);
            }
            long t0 = System.nanoTime();
            long[] k = {0};
            sched.scheduleAtFixedRate(() -> {
                long now = System.nanoTime();
                // 계획 시각(t0 + k×50ms) 대비 지각 — 밀리면 뒤 차례가 몰려 나오므로 간격이 아니라 누적으로 잰다
                lv.lag.add(Math.max(0, (now - t0) / 1e6 - ++k[0] * TICK_MS));
                for (Bot b : lv.bots) {
                    tick(lv, b, now);
                }
            }, TICK_MS, TICK_MS, TimeUnit.MILLISECONDS);
            while (System.currentTimeMillis() < deadline && !lv.allEnded()) {
                sleep(50);
            }
        } finally {
            lv.ended = true;
            sched.shutdownNow();
        }
        int unfinished = 0;
        for (Bot b : lv.bots) {
            if (b.phase != Phase.DONE && b.phase != Phase.FAILED) {
                unfinished++;
                b.phase = Phase.FAILED;
            }
        }
        long end = System.currentTimeMillis();
        if (lv.redirects.get() > 0) {
            System.out.println("  redirect " + lv.redirects.get() + "번 (게이트웨이 뒤 여러 노드, 248 §6)");
        }
        closeAll(lv);
        return new RelayResult(pairs, lv.connected.get(), lv.connectFailed.get(), lv.register, lv.match, lv.delay,
                lv.turn, lv.sent.get(), lv.echoed.get(), lv.partner.get(), new TreeMap<>(lv.errors),
                lv.closedMidway.get(), unfinished, end - start, lv.lag, start, end, -1, -1, -1);
    }

    /**
     * 단계마다 다른 버전: Lobby 대기 키가 버전|난이도라 앞 단계에 남은 봇과 매칭되지 않는다.
     * 진짜 앱 판 버전("p6-…", load_test.sh가 --url일 때 data_version.sh로 준다)은 그대로 쓴다 — 운영 설정 서버는
     * 모르는 버전의 판 시작을 UPDATE_REQUIRED로 거절한다 (289 §1-2). 그때 단계 사이는 closeAll이 남은 봇을 끊어 가른다.
     */
    String stageVersion(int pairs) {
        if (version.startsWith("p6-")) {
            return version;
        }
        return version + "-" + pairs + "-" + System.nanoTime();
    }

    /** 단계에서 쓴 연결 (테스트용) */
    List<BotClient> lastClients() {
        return lastClients;
    }

    /** 닫기 답을 잠깐 기다리고, 남은 연결은 끊는다 */
    private void closeAll(Level lv) {
        List<BotClient> cs = new ArrayList<>();
        for (Bot b : lv.bots) {
            if (b.client != null) {
                cs.add(b.client);
                b.client.close();
            }
        }
        long until = System.currentTimeMillis() + CLOSE_WAIT_MS;
        while (System.currentTimeMillis() < until && !cs.stream().allMatch(BotClient::fullyClosed)) {
            sleep(20);
        }
        for (BotClient c : cs) {
            if (!c.fullyClosed()) {
                c.abort();
            }
        }
        lastClients = cs;
    }

    private void connect(Level lv, Bot b) {
        connectTo(lv, b, url);
    }

    /** 닫힘 알림은 지금 연결의 것만 (redirect로 버린 옛 연결의 닫힘은 무시) */
    private void connectTo(Level lv, Bot b, URI target) {
        BotClient[] self = {null};
        BotClient.connect(http, target, m -> onMessage(lv, b, m), () -> {
            if (b.client == self[0]) {
                onClosed(lv, b);
            }
        }).whenComplete((c, e) -> {
            if (e != null) {
                lv.connectFailed.incrementAndGet();
                b.phase = Phase.FAILED;
                return;
            }
            self[0] = c;
            adopt(lv, b, c);
        });
    }

    /** 노드 주소: 기본 주소 + /n/<노드>, 빈 노드는 기본 주소 (게이트웨이가 고른다) */
    static URI nodeUrl(URI base, String node) {
        if (node == null || node.isEmpty()) {
            return base;
        }
        return URI.create(base.toString().replaceAll("/+$", "") + "/n/" + node);
    }

    /** 연결이 붙었다. 단계가 이미 끝났으면 (제한 시간 뒤 늦게 붙음) 바로 끊는다 */
    void adopt(Level lv, Bot b, BotClient c) {
        b.client = c; // ended보다 먼저: run()이 ended 뒤에 client를 보므로 둘 중 하나는 반드시 끊는다
        if (lv.ended) {
            c.abort();
            return;
        }
        if (b.account != null) {
            // redirect로 옮겨 옴: 같은 계정으로 인사하고 같은 요청을 다시
            c.send(Map.of("t", "hello", "version", lv.version, "route", 1, "account_id", b.account, "secret",
                    b.secret));
            Map<String, Object> find = new java.util.HashMap<>(Map.of("t", "find_random", "difficulty", 0,
                    "hop", b.hop));
            if (b.ticket != null) {
                find.put("ticket", b.ticket);
            }
            c.send(find);
            return;
        }
        lv.connected.incrementAndGet();
        b.phase = Phase.REGISTERING;
        b.stepAt = System.nanoTime();
        b.pingAt = b.stepAt;
        c.send(Map.of("t", "hello", "version", lv.version, "route", 1));
        c.send(Map.of("t", "register"));
    }

    private void onMessage(Level lv, Bot b, JsonNode m) {
        long now = System.nanoTime();
        switch (m.path("t").asString("")) {
            case "redirect" -> {
                if (b.phase != Phase.WAITING) {
                    return;
                }
                BotClient old = b.client;
                if (++b.hop > MAX_HOPS) {
                    lv.errors.merge("TOO_MANY_HOPS", 1, Integer::sum);
                    b.phase = Phase.FAILED;
                    old.close();
                    return;
                }
                lv.redirects.incrementAndGet();
                b.ticket = m.hasNonNull("ticket") ? m.get("ticket").asString() : null;
                b.client = null;
                old.abort();
                connectTo(lv, b, nodeUrl(url, m.path("node").asString("")));
            }
            case "registered" -> {
                b.account = m.path("account_id").asString();
                b.secret = m.path("secret").asString();
                lv.register.add((now - b.stepAt) / 1e6);
                b.phase = Phase.WAITING;
                b.stepAt = now;
                b.client.send(Map.of("t", "find_random", "difficulty", 0));
            }
            case "matched" -> {
                lv.match.add((now - b.stepAt) / 1e6);
                lv.delay.add(m.path("delay").asInt());
                b.player = m.path("player").asInt();
                b.phase = Phase.PLAYING;
            }
            case "turn" -> {
                if (m.path("p").asInt() == b.player) {
                    int n = m.path("n").asInt();
                    if (n >= 0 && n < turns) {
                        lv.turn.add((now - b.sentAt.get(n)) / 1e6);
                    }
                    lv.echoed.incrementAndGet();
                    b.echoed++;
                } else {
                    lv.partner.incrementAndGet();
                }
            }
            case "error" -> {
                lv.errors.merge(m.path("code").asString("?"), 1, Integer::sum);
                if (b.phase == Phase.REGISTERING || b.phase == Phase.WAITING) {
                    b.phase = Phase.FAILED;
                    b.client.close();
                }
            }
            default -> {
            }
        }
    }

    private void onClosed(Level lv, Bot b) {
        if (b.phase != Phase.DONE && b.phase != Phase.FAILED) {
            lv.closedMidway.incrementAndGet();
            b.phase = Phase.FAILED;
        }
    }

    /** 스케줄러 스레드: 판이면 다음 턴, 아니면 유휴 방지 ping */
    private void tick(Level lv, Bot b, long now) {
        BotClient c = b.client;
        if (c == null || b.phase == Phase.DONE || b.phase == Phase.FAILED) {
            return;
        }
        if (b.phase == Phase.PLAYING) {
            if (b.next < turns) {
                int n = b.next++;
                b.sentAt.set(n, System.nanoTime());
                c.send(Map.of("t", "turn", "n", n, "c", List.of()));
                lv.sent.incrementAndGet();
                if (n % HASH_EVERY == 0) {
                    c.send(Map.of("t", "hash", "n", n, "h", 0));
                }
                b.pingAt = now;
                if (b.next == turns) {
                    b.stepAt = now;
                }
            } else if (b.echoed >= turns || now - b.stepAt > ECHO_WAIT_MS * 1_000_000) {
                b.phase = Phase.DONE;
                c.send(Map.of("t", "leave"));
                c.close();
            }
            return;
        }
        if (now - b.pingAt > PING_MS * 1_000_000) {
            b.pingAt = now;
            c.send(Map.of("t", "ping"));
        }
    }

    private static void sleep(long ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    final class Bot {
        volatile Phase phase = Phase.CONNECTING;
        volatile BotClient client;
        volatile long stepAt;
        volatile long pingAt;
        volatile int player = -1;
        volatile int echoed;
        int next;
        /** 등록한 계정 (redirect 뒤 다시 인사할 때) */
        volatile String account;
        volatile String secret;
        volatile int hop;
        volatile String ticket;
        final AtomicLongArray sentAt = new AtomicLongArray(turns);
    }

    final class Level {
        final List<Bot> bots = new ArrayList<>();
        final AtomicInteger connected = new AtomicInteger();
        final AtomicInteger connectFailed = new AtomicInteger();
        final AtomicInteger closedMidway = new AtomicInteger();
        final AtomicLong sent = new AtomicLong();
        final AtomicLong echoed = new AtomicLong();
        final AtomicLong partner = new AtomicLong();
        final AtomicInteger redirects = new AtomicInteger();
        final Map<String, Integer> errors = new ConcurrentHashMap<>();
        final Stats register = new Stats();
        final Stats match = new Stats();
        final Stats delay = new Stats();
        final Stats turn = new Stats();
        final Stats lag = new Stats();
        final String version;
        volatile boolean ended;

        Level(int n, String version) {
            this.version = version;
            for (int i = 0; i < n; i++) {
                bots.add(new Bot());
            }
        }

        boolean allEnded() {
            for (Bot b : bots) {
                if (b.phase != Phase.DONE && b.phase != Phase.FAILED) {
                    return false;
                }
            }
            return true;
        }
    }
}
