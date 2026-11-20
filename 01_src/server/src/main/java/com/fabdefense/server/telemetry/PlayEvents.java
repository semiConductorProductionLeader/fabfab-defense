package com.fabdefense.server.telemetry;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;

/**
 * 플레이 기록 받기 (구현사항 262 §4-2·§4-3): 검사 → 계정당 한도 → 메모리 대기열 → 쓰기 스레드가 묶어 DB에.
 * 웹소켓 처리는 DB를 기다리지 않는다. 대기열이 차거나 한도를 넘으면 조용히 버린다 (게임을 막지 않는 것이 먼저).
 * 답은 늘 events_result (error로 답하지 않는다 — 클라이언트의 id 없는 오류 처리가 다른 요청을 끝내지 않게).
 */
public final class PlayEvents implements AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(PlayEvents.class);

    /**
     * 받는 이벤트 이름 (262 §3 표, ad = 264 §8, review = 313 §7, wave = 335 §4, login·coach = 336 §2·§3, retry = 339 §6,
     * daily = 340 §7, push = 343 §7)
     */
    public static final Set<String> NAMES = Set.of("app_open", "session_end", "screen", "tutorial", "match_start",
            "match_wait", "ad", "review", "wave", "login", "coach", "retry", "daily", "push");
    static final Pattern WORD = Pattern.compile("[a-z0-9_]{0,32}");
    static final Pattern SESSION = Pattern.compile("[0-9a-f]{1,16}");
    static final Pattern APP = Pattern.compile("[0-9A-Za-z._+-]{0,32}");
    static final Pattern OS = Pattern.compile("[0-9A-Za-z._ -]{0,16}");
    static final long MAX_V = 1_000_000_000L;
    static final long HOUR_MS = 3_600_000L;
    static final long DAY_MS = 86_400_000L;
    /** 기기 시각이 이 범위 밖이면 서버 시각으로 */
    static final long PAST_MS = 7 * DAY_MS;
    static final long FUTURE_MS = 5 * 60_000L;
    /** 한 번에 넣는 줄 수 */
    static final int WRITE_BATCH = 500;
    private static final long DROP_LOG_MS = 60_000L;

    private final TelemetryProperties props;
    private final PlayEventStore store;
    private final LongSupplier clock;
    private final BlockingQueue<PlayEventStore.Row> queue;
    /** 계정 → {창 시작, 받은 수} */
    private final Map<String, long[]> windows = new ConcurrentHashMap<>();
    private volatile long lastPrune;
    private volatile long lastDropLog;
    private long droppedSinceLog;
    private Thread writer;
    private ScheduledExecutorService purger;
    private volatile boolean closed;

    public PlayEvents(TelemetryProperties props, PlayEventStore store, LongSupplier clock) {
        this.props = props;
        this.store = store;
        this.clock = clock;
        this.queue = new ArrayBlockingQueue<>(Math.max(1, props.queue()));
    }

    /** 쓰기 스레드와 매일 지우기를 시작한다 (꺼져 있으면 아무것도) */
    public synchronized PlayEvents start() {
        if (!props.enabled() || writer != null) {
            return this;
        }
        writer = new Thread(this::writeLoop, "telemetry-writer");
        writer.setDaemon(true);
        writer.start();
        purger = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "telemetry-purge");
            t.setDaemon(true);
            return t;
        });
        purger.scheduleWithFixedDelay(() -> {
            try {
                int n = purge();
                if (n > 0) {
                    log.info("play_events: {}일 넘은 줄 {}개 지움", props.retentionDays(), n);
                }
            } catch (RuntimeException e) {
                log.warn("play_events purge: {}", e.toString());
            }
        }, 60_000L, DAY_MS, TimeUnit.MILLISECONDS);
        return this;
    }

    public boolean enabled() {
        return props.enabled();
    }

    /** events 메시지를 받는다. account = 로그인한 계정 (없으면 null). 답 events_result */
    public Map<String, Object> accept(String account, JsonNode m) {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("t", "events_result");
        JsonNode id = m == null ? null : m.get("id");
        if (id != null && id.isIntegralNumber() && id.canConvertToLong()) {
            out.put("id", id.asLong());
        }
        if (!props.enabled()) {
            return fail(out, "OFF");
        }
        if (account == null) {
            return fail(out, "AUTH");
        }
        String app = text(m.get("app"), APP);
        String os = text(m.get("os"), OS);
        JsonNode ev = m.get("ev");
        if (app == null || os == null || ev == null || !ev.isArray() || ev.size() > props.maxBatch()) {
            return fail(out, "BAD");
        }
        long now = clock.getAsLong();
        List<PlayEventStore.Row> rows = new ArrayList<>(ev.size());
        for (JsonNode e : ev) {
            PlayEventStore.Row r = row(account, e, app, os, now);
            if (r != null) {
                rows.add(r);
            }
        }
        int take = allow(account, rows.size(), now);
        int stored = 0;
        for (int i = 0; i < take; i++) {
            if (queue.offer(rows.get(i))) {
                stored++;
            } else {
                noteDrop(take - i, now);
                break;
            }
        }
        out.put("ok", true);
        out.put("stored", stored);
        return out;
    }

    private static Map<String, Object> fail(Map<String, Object> out, String code) {
        out.put("ok", false);
        out.put("code", code);
        return out;
    }

    /** 한 이벤트 검사. 안 맞으면 null (그 이벤트만 버린다) */
    static PlayEventStore.Row row(String account, JsonNode e, String app, String os, long now) {
        if (e == null || !e.isObject()) {
            return null;
        }
        JsonNode n = e.get("n");
        if (n == null || !n.isString() || !NAMES.contains(n.asString())) {
            return null;
        }
        String k = optional(e.get("k"));
        String k2 = optional(e.get("k2"));
        String s = text(e.get("s"), SESSION);
        Long v = integer(e.get("v"));
        Long ts = integer(e.get("ts"));
        if (k == null || k2 == null || s == null || v == null || v < 0 || v > MAX_V || ts == null) {
            return null;
        }
        long at = ts < now - PAST_MS || ts > now + FUTURE_MS ? now : ts;
        return new PlayEventStore.Row(account, at, n.asString(), k, k2, v, s, app, os, now);
    }

    /** 없으면 "" */
    private static String optional(JsonNode n) {
        return n == null || n.isNull() ? "" : text(n, WORD);
    }

    private static String text(JsonNode n, Pattern p) {
        if (n == null || !n.isString()) {
            return null;
        }
        String s = n.asString();
        return p.matcher(s).matches() ? s : null;
    }

    private static Long integer(JsonNode n) {
        if (n == null || !n.isIntegralNumber() || !n.canConvertToLong()) {
            return null;
        }
        return n.asLong();
    }

    /** 이 계정이 이번 시간 창에 더 받을 수 있는 수 (want 이하) */
    int allow(String account, int want, long now) {
        if (want <= 0) {
            return 0;
        }
        if (now - lastPrune >= HOUR_MS) {
            lastPrune = now;
            windows.values().removeIf(w -> now - w[0] >= HOUR_MS);
        }
        long[] w = windows.compute(account, (k, old) -> old == null || now - old[0] >= HOUR_MS ? new long[] {now, 0}
                : old);
        synchronized (w) {
            long room = Math.max(0, props.hourlyLimit() - w[1]);
            int take = (int) Math.min(want, room);
            w[1] += take;
            return take;
        }
    }

    private synchronized void noteDrop(int n, long now) {
        droppedSinceLog += n;
        if (now - lastDropLog >= DROP_LOG_MS) {
            log.warn("play_events: 대기열이 차서 {}개 버림", droppedSinceLog);
            lastDropLog = now;
            droppedSinceLog = 0;
        }
    }

    /** 대기열에 있는 것을 지금 모두 쓴다 (쓰기 스레드·끌 때·테스트). 넣은 줄 수 */
    public int drain() {
        int n = 0;
        List<PlayEventStore.Row> batch = new ArrayList<>(WRITE_BATCH);
        while (queue.drainTo(batch, WRITE_BATCH) > 0) {
            n += write(batch);
            batch.clear();
        }
        return n;
    }

    private int write(List<PlayEventStore.Row> batch) {
        try {
            return store.insert(batch);
        } catch (RuntimeException e) {
            log.warn("play_events: {}줄 쓰기 실패 (버림): {}", batch.size(), e.toString());
            return 0;
        }
    }

    private void writeLoop() {
        List<PlayEventStore.Row> batch = new ArrayList<>(WRITE_BATCH);
        while (!closed) {
            try {
                PlayEventStore.Row first = queue.poll(1, TimeUnit.SECONDS);
                if (first == null) {
                    continue;
                }
                batch.add(first);
                queue.drainTo(batch, WRITE_BATCH - 1);
                write(batch);
                batch.clear();
            } catch (InterruptedException e) {
                break;
            }
        }
    }

    /** 보관 기간 넘은 줄 지우기. 지운 줄 수 */
    public int purge() {
        return store.purgeBefore(clock.getAsLong() - props.retentionDays() * DAY_MS);
    }

    int queued() {
        return queue.size();
    }

    @Override
    public void close() {
        closed = true;
        if (purger != null) {
            purger.shutdownNow();
        }
        if (writer != null) {
            writer.interrupt();
            try {
                writer.join(2000);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
        drain(); // 남은 줄은 한 번 쓴다 (실패하면 버림)
    }
}
