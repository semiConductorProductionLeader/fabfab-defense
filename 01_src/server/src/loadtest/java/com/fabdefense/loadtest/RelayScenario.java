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
 * 모든 봇의 판 시계는 스케줄러 스레드 하나가 돌린다.
 */
public final class RelayScenario {
    static final long TICK_MS = 50;
    static final int HASH_EVERY = 20;
    static final long PING_MS = 5000;
    static final long MATCH_WAIT_MS = 30000;
    static final long TAIL_MS = 30000;
    /** 마지막 턴을 보낸 뒤 되돌아올 턴을 기다리는 시간 */
    static final long ECHO_WAIT_MS = 5000;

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

    enum Phase { CONNECTING, REGISTERING, WAITING, PLAYING, DONE, FAILED }

    /** 한 단계를 돌리고 결과를 돌려준다 */
    public RelayResult run(int pairs) {
        Level lv = new Level(pairs * 2);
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
            long[] last = {System.nanoTime()};
            sched.scheduleAtFixedRate(() -> {
                long now = System.nanoTime();
                lv.lagMax = Math.max(lv.lagMax, (now - last[0]) / 1e6 - TICK_MS);
                last[0] = now;
                for (Bot b : lv.bots) {
                    tick(lv, b, now);
                }
            }, TICK_MS, TICK_MS, TimeUnit.MILLISECONDS);
            while (System.currentTimeMillis() < deadline && !lv.allEnded()) {
                sleep(50);
            }
        } finally {
            sched.shutdownNow();
        }
        int unfinished = 0;
        for (Bot b : lv.bots) {
            if (b.phase != Phase.DONE && b.phase != Phase.FAILED) {
                unfinished++;
                b.phase = Phase.FAILED;
                if (b.client != null) {
                    b.client.abort();
                }
            }
        }
        long end = System.currentTimeMillis();
        return new RelayResult(pairs, lv.connected.get(), lv.connectFailed.get(), lv.register, lv.match, lv.delay,
                lv.turn, lv.sent.get(), lv.echoed.get(), lv.partner.get(), new TreeMap<>(lv.errors),
                lv.closedMidway.get(), unfinished, end - start, Math.max(0, lv.lagMax), start, end, -1, -1, -1);
    }

    private void connect(Level lv, Bot b) {
        BotClient.connect(http, url, m -> onMessage(lv, b, m), () -> onClosed(lv, b)).whenComplete((c, e) -> {
            if (e != null) {
                lv.connectFailed.incrementAndGet();
                b.phase = Phase.FAILED;
                return;
            }
            lv.connected.incrementAndGet();
            b.client = c;
            b.phase = Phase.REGISTERING;
            b.stepAt = System.nanoTime();
            b.pingAt = b.stepAt;
            c.send(Map.of("t", "hello", "version", version));
            c.send(Map.of("t", "register"));
        });
    }

    private void onMessage(Level lv, Bot b, JsonNode m) {
        long now = System.nanoTime();
        switch (m.path("t").asString("")) {
            case "registered" -> {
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

    private final class Bot {
        volatile Phase phase = Phase.CONNECTING;
        volatile BotClient client;
        volatile long stepAt;
        volatile long pingAt;
        volatile int player = -1;
        volatile int echoed;
        int next;
        final AtomicLongArray sentAt = new AtomicLongArray(turns);
    }

    private final class Level {
        final List<Bot> bots = new ArrayList<>();
        final AtomicInteger connected = new AtomicInteger();
        final AtomicInteger connectFailed = new AtomicInteger();
        final AtomicInteger closedMidway = new AtomicInteger();
        final AtomicLong sent = new AtomicLong();
        final AtomicLong echoed = new AtomicLong();
        final AtomicLong partner = new AtomicLong();
        final Map<String, Integer> errors = new ConcurrentHashMap<>();
        final Stats register = new Stats();
        final Stats match = new Stats();
        final Stats delay = new Stats();
        final Stats turn = new Stats();
        volatile double lagMax;

        Level(int n) {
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
