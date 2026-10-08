package com.fabdefense.server.ops;

import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.telemetry.PlayStats;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.function.LongSupplier;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;

/**
 * 아침 요약 (구현사항 315 §4-3·§5): 1분마다 tick — digest-hour 이후 그날 처음이면 DB 선점(OpsDigestGuard)을 시도하고,
 * 이긴 노드가 어제(digest-zone 하루)의 숫자를 모아 슬랙으로 보낸다. 계산이 실패하면 선점은 그대로 두고 다음 분에 다시 (최대 30번).
 * 출처·정의는 운영자 지표(PlayStats)와 같다. 결제·환불·광고·삭제는 이 클래스가 JDBC로 센다 (315 §8).
 */
public final class OpsDigest implements AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(OpsDigest.class);
    static final int MAX_RETRIES = 30;
    static final long TICK_MS = 60_000L;

    private final ZoneId zone;
    private final int hour;
    private final OpsDigestGuard guard;
    private final PlayStats stats;
    private final JdbcTemplate jdbc;
    private final MetaData data;
    private final SlackNotifier notifier;
    private final LongSupplier nowMs;
    private final LongSupplier uptimeMs;
    private final String node;
    private final boolean adsOff;
    private final String db;
    /** 그날 요약이 끝났다 (보냈거나 다른 노드가 보냄) — 하루에 DB를 한 번만 묻는다 */
    private volatile LocalDate sentFor;
    private LocalDate claimedFor;
    private int retries;
    private ScheduledExecutorService timer;

    public OpsDigest(OpsSlackProperties props, DataSource ds, PlayStats stats, MetaData data, SlackNotifier notifier,
            LongSupplier nowMs, LongSupplier uptimeMs, String node, boolean adsOff) {
        this.zone = ZoneId.of(props.digestZone());
        this.hour = props.digestHour();
        this.guard = new OpsDigestGuard(ds);
        this.stats = stats;
        this.jdbc = new JdbcTemplate(ds);
        this.data = data;
        this.notifier = notifier;
        this.nowMs = nowMs;
        this.uptimeMs = uptimeMs;
        this.node = node == null || node.isEmpty() ? "단일" : node;
        this.adsOff = adsOff;
        this.db = dbName(jdbc);
    }

    static String dbName(JdbcTemplate jdbc) {
        try {
            return jdbc.execute((ConnectionCallback<String>) c -> {
                String product = c.getMetaData().getDatabaseProductName();
                String ver = c.getMetaData().getDatabaseProductVersion();
                String first = ver == null ? "" : ver.trim().split("[\\s(]")[0];
                return first.isEmpty() ? product : product + " " + first;
            });
        } catch (RuntimeException e) {
            return "DB ?";
        }
    }

    /** 1분마다 tick (데몬). 두 번 부르지 않는다 */
    public synchronized OpsDigest start() {
        if (timer != null) {
            return this;
        }
        timer = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "ops-digest");
            t.setDaemon(true);
            return t;
        });
        timer.scheduleWithFixedDelay(() -> {
            try {
                tick();
            } catch (RuntimeException e) {
                log.warn("ops digest tick failed: {}", e.toString());
            }
        }, TICK_MS, TICK_MS, TimeUnit.MILLISECONDS);
        return this;
    }

    public ZoneId zone() {
        return zone;
    }

    /** 보낼 때가 됐고 선점에 이기면 보낸다. 보냈으면 true (테스트가 직접 부른다) */
    public synchronized boolean tick() {
        long now = nowMs.getAsLong();
        ZonedDateTime z = Instant.ofEpochMilli(now).atZone(zone);
        LocalDate today = z.toLocalDate();
        if (z.getHour() < hour || today.equals(sentFor)) {
            return false;
        }
        if (!today.equals(claimedFor)) {
            boolean won;
            try {
                won = guard.claim(today.toString(), Math.floorDiv(now, 1000));
            } catch (RuntimeException e) {
                log.warn("ops digest claim failed: {}", e.toString()); // DB 잠깐 끊김 — 다음 분에
                return false;
            }
            if (!won) {
                sentFor = today; // 다른 노드가 보냈다
                return false;
            }
            claimedFor = today;
            retries = 0;
        }
        try {
            OpsMessages.DigestReport r = collect(today.minusDays(1));
            notifier.send(OpsMessages.digest(r));
            sentFor = today;
            log.info("ops digest sent for {}", r.day());
            return true;
        } catch (RuntimeException e) {
            retries++;
            if (retries >= MAX_RETRIES) {
                sentFor = today;
                log.error("ops digest for {} given up after {} tries: {}", today.minusDays(1), retries, e.toString());
            } else {
                log.warn("ops digest collect failed ({}/{}): {}", retries, MAX_RETRIES, e.toString());
            }
            return false;
        }
    }

    /** 그날(digest-zone)의 숫자 */
    public OpsMessages.DigestReport collect(LocalDate day) {
        long from = day.atStartOfDay(zone).toInstant().toEpochMilli();
        long to = day.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli();
        PlayStats.DaySummary s = stats.daySummary(from, to);
        long finishedCoop = 0;
        long winsCoop = 0;
        long finishedSolo = 0;
        long winsSolo = 0;
        for (Map.Entry<String, long[]> e : s.finished().entrySet()) {
            boolean coop = switch (e.getKey()) {
                case "random", "friend", "coop" -> true;
                default -> false;
            };
            if (coop) {
                finishedCoop += e.getValue()[0];
                winsCoop += e.getValue()[1];
            } else {
                finishedSolo += e.getValue()[0];
                winsSolo += e.getValue()[1];
            }
        }
        // 결제: 테스트 환경(샌드박스·구글 테스트·가짜)은 따로 센다. 금액은 meta.json 기준가 합 (실제 통화는 모른다, 315 §4-1)
        long[] purchases = {0};
        long[] test = {0};
        long[] usd = {0};
        long[] krw = {0};
        Map<String, Long> byProduct = new LinkedHashMap<>();
        jdbc.query("SELECT product, env, COUNT(*) FROM purchases WHERE at >= ? AND at < ? GROUP BY product, env",
                rs -> {
                    String product = rs.getString(1);
                    long n = rs.getLong(3);
                    if (OpsMessages.testEnv(rs.getString(2))) {
                        test[0] += n;
                        return;
                    }
                    purchases[0] += n;
                    byProduct.merge(product, n, Long::sum);
                    JsonNode p = data == null ? null : data.product(product);
                    if (p != null) {
                        usd[0] += Math.max(0, p.path("price_usd_cents").asLong(0)) * n;
                        krw[0] += Math.max(0, p.path("price_krw").asLong(0)) * n;
                    }
                }, from, to);
        List<Map.Entry<String, Long>> sorted = new ArrayList<>(byProduct.entrySet());
        sorted.sort(Comparator.comparing((Map.Entry<String, Long> e) -> -e.getValue()).thenComparing(Map.Entry::getKey));
        Map<String, Long> ordered = new LinkedHashMap<>();
        sorted.forEach(e -> ordered.put(e.getKey(), e.getValue()));
        long refunds = count("SELECT COUNT(*) FROM purchases WHERE revoked_at >= ? AND revoked_at < ?", from, to);
        long ads = adsOff ? 0 : count("SELECT COUNT(*) FROM ad_views WHERE claimed_at >= ? AND claimed_at < ?", from, to);
        long deleted = count("SELECT COUNT(*) FROM deleted_accounts WHERE at >= ? AND at < ?", from, to);
        return new OpsMessages.DigestReport(day, s.newAccounts(), s.active(), deleted, s.starts(), finishedCoop,
                winsCoop, finishedSolo, winsSolo, purchases[0], usd[0], krw[0], ordered, refunds, test[0], ads, adsOff,
                s.reviewPrompts(), node, uptimeMs.getAsLong(), db);
    }

    private long count(String sql, long from, long to) {
        Long n = jdbc.queryForObject(sql, Long.class, from, to);
        return n == null ? 0 : n;
    }

    @Override
    public synchronized void close() {
        if (timer != null) {
            timer.shutdownNow();
            timer = null;
        }
    }
}
