package com.fabdefense.server.telemetry;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.function.LongSupplier;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 지표 (구현사항 262 §5): 요청 때 DB에서 계산한다 (모아 두는 표 없음). 하루 = KST (광고 하루와 같은 오프셋).
 * 출처: play_events (클라이언트 기록), match_audits (끝난 판·웨이브·모드), accounts (새 계정).
 */
public final class PlayStats {
    public static final int MAX_DAYS = 60;
    public static final int DEFAULT_DAYS = 14;
    /** 판 결과 JSON·매칭 값처럼 줄마다 읽는 것의 상한 */
    static final int MAX_ROWS = 200_000;
    static final long DAY_MS = 86_400_000L;
    /**
     * 튜토리얼 단계 (클라이언트 MatchGuide.TUTORIAL_STEPS와 같은 순서). 344: 다섯 단계 — 옛 앱의 upgrade·counter·partner는
     * 저장은 그대로, 깔때기에서만 빠진다
     */
    static final List<String> TUTORIAL_STEPS = List.of("slot", "place", "more", "combine", "deploy");
    static final List<String> MODES = List.of("solo", "random", "friend", "tutorial", "daily");
    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final JdbcTemplate jdbc;
    /** 줄마다 읽는 큰 조회 (상한) */
    private final JdbcTemplate capped;
    private final LongSupplier clock;
    private final long offsetMs;

    public PlayStats(DataSource ds, LongSupplier clock, int dayOffsetMinutes) {
        this.jdbc = new JdbcTemplate(ds);
        this.capped = new JdbcTemplate(ds);
        this.capped.setMaxRows(MAX_ROWS);
        this.clock = clock;
        this.offsetMs = dayOffsetMinutes * 60_000L;
    }

    public long day(long at) {
        return Math.floorDiv(at + offsetMs, DAY_MS);
    }

    public long dayStart(long day) {
        return day * DAY_MS - offsetMs;
    }

    static String date(long day) {
        return LocalDate.ofEpochDay(day).toString();
    }

    /** days = 오늘 포함 며칠 (1~MAX_DAYS로 자른다) */
    public Map<String, Object> compute(int days) {
        int n = Math.max(1, Math.min(MAX_DAYS, days));
        long now = clock.getAsLong();
        long today = day(now);
        long fromDay = today - (n - 1);
        long from = dayStart(fromDay);
        boolean[] truncated = {false};

        // 활동 (DAU·잔존): 앱 열기·세션 끝 + 판 결과
        Map<Long, Set<String>> active = new HashMap<>();
        jdbc.query("SELECT account_id, at FROM play_events WHERE at >= ? AND name IN ('app_open', 'session_end')",
                rs -> {
                    active.computeIfAbsent(day(rs.getLong(2)), d -> new HashSet<>()).add(rs.getString(1));
                }, from);
        jdbc.query("SELECT account_id, created_at FROM match_audits WHERE created_at >= ?",
                rs -> {
                    active.computeIfAbsent(day(rs.getLong(2)), d -> new HashSet<>()).add(rs.getString(1));
                }, from);

        Map<Long, List<String>> cohorts = new HashMap<>();
        jdbc.query("SELECT id, created_at FROM accounts WHERE created_at >= ?",
                rs -> {
                    cohorts.computeIfAbsent(day(rs.getLong(2)), d -> new ArrayList<>()).add(rs.getString(1));
                }, from);

        // 세션: 세션마다 최댓값 (같은 세션의 session_end가 여러 번 온다)
        Map<Long, long[]> sessions = new HashMap<>(); // 날 → {수, 초 합}
        jdbc.query("SELECT MAX(v), MIN(at) FROM play_events WHERE name = 'session_end' AND at >= ? "
                + "GROUP BY account_id, session", rs -> {
                    long[] s = sessions.computeIfAbsent(day(rs.getLong(2)), d -> new long[2]);
                    s[0]++;
                    s[1] += rs.getLong(1);
                }, from);

        // 끝난 판 (match_audits.claim)
        Map<Long, Map<String, Integer>> dailyMatches = new HashMap<>();
        Map<String, int[]> finished = new LinkedHashMap<>(); // 모드 → {끝남, 이김, 짐, 포기}
        Map<String, TreeMap<Long, Integer>> lostAt = new LinkedHashMap<>();
        Map<String, TreeMap<Long, Integer>> forfeitAt = new LinkedHashMap<>();
        int[] audits = {0};
        capped.query("SELECT claim, created_at FROM match_audits WHERE created_at >= ?", rs -> {
            audits[0]++;
            JsonNode c;
            try {
                c = JSON.readTree(rs.getString(1));
            } catch (RuntimeException e) {
                return;
            }
            String mode = auditMode(c);
            dailyMatches.computeIfAbsent(day(rs.getLong(2)), d -> new LinkedHashMap<>()).merge(mode, 1, Integer::sum);
            int[] f = finished.computeIfAbsent(mode, m -> new int[4]);
            f[0]++;
            int outcome = c.path("claim").path("outcome").asInt(0);
            long wave = c.path("claim").path("wave_reached").asLong(0);
            boolean forfeit = c.path("forfeit").asBoolean(false);
            if (forfeit) {
                f[3]++;
                forfeitAt.computeIfAbsent(mode, m -> new TreeMap<>()).merge(wave, 1, Integer::sum);
            } else if (outcome == 1) {
                f[1]++;
            } else {
                f[2]++;
                lostAt.computeIfAbsent(mode, m -> new TreeMap<>()).merge(wave, 1, Integer::sum);
            }
        }, from);
        truncated[0] |= audits[0] >= MAX_ROWS;

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("from", date(fromDay));
        out.put("to", date(today));
        out.put("days", n);
        out.put("tz", "KST");

        List<Map<String, Object>> daily = new ArrayList<>();
        for (long d = fromDay; d <= today; d++) {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("day", date(d));
            row.put("dau", active.getOrDefault(d, Set.of()).size());
            row.put("new_accounts", cohorts.getOrDefault(d, List.of()).size());
            long[] s = sessions.getOrDefault(d, new long[2]);
            row.put("sessions", s[0]);
            row.put("avg_session_sec", s[0] == 0 ? 0 : s[1] / s[0]);
            row.put("matches", dailyMatches.getOrDefault(d, Map.of()));
            daily.add(row);
        }
        out.put("daily", daily);

        List<Map<String, Object>> retention = new ArrayList<>();
        for (long d = fromDay; d <= today; d++) {
            List<String> ids = cohorts.getOrDefault(d, List.of());
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("day", date(d));
            row.put("cohort", ids.size());
            row.put("d1", returned(ids, active, d + 1, today));
            row.put("d7", returned(ids, active, d + 7, today));
            retention.add(row);
        }
        out.put("retention", retention);

        out.put("funnel", funnel(from));
        out.put("modes", modes(from, finished));

        List<Map<String, Object>> waves = new ArrayList<>();
        for (String mode : modeOrder(finished.keySet())) {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("mode", mode);
            row.put("wins", finished.get(mode)[1]);
            row.put("lost_at", stringKeys(lostAt.getOrDefault(mode, new TreeMap<>())));
            row.put("forfeit_at", stringKeys(forfeitAt.getOrDefault(mode, new TreeMap<>())));
            waves.add(row);
        }
        out.put("waves", waves);

        out.put("matching", matching(from, truncated));
        // 스토어 평가 요청 (313 §7): kind = prompt(OS 창 요청) | store_page(설정에서 스토어 열기), trigger = first_win | match_5 | manual
        out.put("review", jdbc.query("SELECT k, k2, COUNT(*), COUNT(DISTINCT account_id) FROM play_events "
                + "WHERE name = 'review' AND at >= ? GROUP BY k, k2 ORDER BY 1, 2", (rs, i) -> {
                    Map<String, Object> m = new LinkedHashMap<>();
                    m.put("kind", rs.getString(1));
                    m.put("trigger", rs.getString(2));
                    m.put("count", rs.getLong(3));
                    m.put("accounts", rs.getLong(4));
                    return m;
                }, from));
        out.put("versions", jdbc.query("SELECT app, os, COUNT(DISTINCT account_id) FROM play_events "
                + "WHERE name = 'app_open' AND at >= ? GROUP BY app, os ORDER BY 3 DESC, 1, 2", (rs, i) -> {
                    Map<String, Object> m = new LinkedHashMap<>();
                    m.put("app", rs.getString(1));
                    m.put("os", rs.getString(2));
                    m.put("accounts", rs.getLong(3));
                    return m;
                }, now - 7 * DAY_MS));
        out.put("truncated", truncated[0]);
        return out;
    }

    /**
     * 하루치 요약 (구현사항 315 §4-3): compute와 같은 출처·같은 정의로 [from, to) ms 범위(보통 KST 하루)만 센다.
     * starts = match_start k → 수, finished = 모드(auditMode) → {끝, 승} (포기는 승이 아님), reviewPrompts = review/prompt 수
     */
    public record DaySummary(long newAccounts, long active, Map<String, Long> starts, Map<String, long[]> finished,
            long reviewPrompts) {
    }

    public DaySummary daySummary(long from, long to) {
        Long created = jdbc.queryForObject("SELECT COUNT(*) FROM accounts WHERE created_at >= ? AND created_at < ?",
                Long.class, from, to);
        Set<String> active = new HashSet<>();
        jdbc.query("SELECT DISTINCT account_id FROM play_events WHERE at >= ? AND at < ? "
                + "AND name IN ('app_open', 'session_end')", rs -> {
                    active.add(rs.getString(1));
                }, from, to);
        jdbc.query("SELECT DISTINCT account_id FROM match_audits WHERE created_at >= ? AND created_at < ?", rs -> {
            active.add(rs.getString(1));
        }, from, to);
        Map<String, Long> starts = new LinkedHashMap<>();
        jdbc.query("SELECT k, COUNT(*) FROM play_events WHERE name = 'match_start' AND at >= ? AND at < ? GROUP BY k",
                rs -> {
                    starts.put(rs.getString(1), rs.getLong(2));
                }, from, to);
        Map<String, long[]> finished = new LinkedHashMap<>();
        capped.query("SELECT claim FROM match_audits WHERE created_at >= ? AND created_at < ?", rs -> {
            JsonNode c;
            try {
                c = JSON.readTree(rs.getString(1));
            } catch (RuntimeException e) {
                return;
            }
            long[] f = finished.computeIfAbsent(auditMode(c), m -> new long[2]);
            f[0]++;
            if (!c.path("forfeit").asBoolean(false) && c.path("claim").path("outcome").asInt(0) == 1) {
                f[1]++;
            }
        }, from, to);
        Long prompts = jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'review' AND k = 'prompt' "
                + "AND at >= ? AND at < ?", Long.class, from, to);
        return new DaySummary(created == null ? 0 : created, active.size(), starts, finished,
                prompts == null ? 0 : prompts);
    }

    /** 옛 줄은 mode가 없다: coop으로 가른다 */
    static String auditMode(JsonNode c) {
        String mode = c.path("mode").asString("");
        if (MODES.contains(mode)) {
            return mode;
        }
        return c.path("coop").asBoolean(false) ? "coop" : "solo";
    }

    /** 가입일 묶음 중 그날 활동한 수. 아직 오지 않은 날(오늘 포함 — 하루가 끝나지 않음)이면 null */
    private static Integer returned(List<String> ids, Map<Long, Set<String>> active, long day, long today) {
        if (day >= today) {
            return null;
        }
        Set<String> a = active.getOrDefault(day, Set.of());
        int n = 0;
        for (String id : ids) {
            if (a.contains(id)) {
                n++;
            }
        }
        return n;
    }

    /** 기간 안에 처음 연 계정(새 설치)이 각 단계에 닿은 수 */
    private List<Map<String, Object>> funnel(long from) {
        String cohort = "account_id IN (SELECT account_id FROM play_events WHERE name = 'app_open' AND k2 = 'first' "
                + "AND at >= ?)";
        Long first = jdbc.queryForObject("SELECT COUNT(DISTINCT account_id) FROM play_events WHERE name = 'app_open' "
                + "AND k2 = 'first' AND at >= ?", Long.class, from);
        Map<String, Long> hit = new HashMap<>();
        jdbc.query("SELECT name, k, COUNT(DISTINCT account_id) FROM play_events WHERE at >= ? "
                + "AND name IN ('screen', 'tutorial') AND " + cohort + " GROUP BY name, k", rs -> {
                    hit.put(rs.getString(1) + ":" + rs.getString(2), rs.getLong(3));
                }, from, from);
        List<String> steps = new ArrayList<>(List.of("screen:title", "screen:login", "screen:lobby", "tutorial:start"));
        for (String s : TUTORIAL_STEPS) {
            steps.add("tutorial:" + s);
        }
        steps.add("tutorial:done");
        steps.add("tutorial:skip");
        List<Map<String, Object>> out = new ArrayList<>();
        out.add(Map.of("step", "first_open", "accounts", first == null ? 0L : first));
        for (String s : steps) {
            out.add(Map.of("step", s, "accounts", hit.getOrDefault(s, 0L)));
        }
        return out;
    }

    private List<Map<String, Object>> modes(long from, Map<String, int[]> finished) {
        Map<String, long[]> starts = new HashMap<>();
        jdbc.query("SELECT k, COUNT(*), COUNT(DISTINCT account_id) FROM play_events WHERE name = 'match_start' "
                + "AND at >= ? GROUP BY k", rs -> {
                    starts.put(rs.getString(1), new long[] {rs.getLong(2), rs.getLong(3)});
                }, from);
        Set<String> all = new HashSet<>(finished.keySet());
        all.addAll(starts.keySet());
        List<Map<String, Object>> out = new ArrayList<>();
        for (String mode : modeOrder(all)) {
            long[] s = starts.getOrDefault(mode, new long[2]);
            int[] f = finished.getOrDefault(mode, new int[4]);
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("mode", mode);
            row.put("starts", s[0]);
            row.put("start_accounts", s[1]);
            row.put("finished", f[0]);
            row.put("wins", f[1]);
            row.put("losses", f[2]);
            row.put("forfeits", f[3]);
            out.add(row);
        }
        return out;
    }

    private List<Map<String, Object>> matching(long from, boolean[] truncated) {
        Map<String, List<Long>> waits = new LinkedHashMap<>();
        int[] rows = {0};
        capped.query("SELECT k, k2, v FROM play_events WHERE name = 'match_wait' AND at >= ? ORDER BY k, k2", rs -> {
            rows[0]++;
            waits.computeIfAbsent(rs.getString(1) + "|" + rs.getString(2), x -> new ArrayList<>())
                    .add(rs.getLong(3));
        }, from);
        truncated[0] |= rows[0] >= MAX_ROWS;
        List<Map<String, Object>> out = new ArrayList<>();
        for (Map.Entry<String, List<Long>> e : waits.entrySet()) {
            String[] key = e.getKey().split("\\|", -1);
            long[] v = e.getValue().stream().mapToLong(Long::longValue).toArray();
            Arrays.sort(v);
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("kind", key[0]);
            row.put("result", key[1]);
            row.put("count", v.length);
            row.put("p50_sec", seconds(percentile(v, 50)));
            row.put("p90_sec", seconds(percentile(v, 90)));
            out.add(row);
        }
        return out;
    }

    /** 가장 가까운 순위 (nearest-rank) */
    static long percentile(long[] sorted, int p) {
        if (sorted.length == 0) {
            return 0;
        }
        int rank = (int) Math.ceil(p / 100.0 * sorted.length);
        return sorted[Math.max(0, Math.min(sorted.length - 1, rank - 1))];
    }

    /** ms → 초 (소수 한 자리) */
    private static double seconds(long ms) {
        return Math.round(ms / 100.0) / 10.0;
    }

    private static Map<String, Integer> stringKeys(TreeMap<Long, Integer> m) {
        Map<String, Integer> out = new LinkedHashMap<>();
        m.forEach((k, v) -> out.put(Long.toString(k), v));
        return out;
    }

    /** 정한 순서 (solo·random·friend·tutorial), 그 밖(옛 줄의 coop 등)은 뒤에 */
    private static List<String> modeOrder(Set<String> modes) {
        List<String> out = new ArrayList<>();
        for (String m : MODES) {
            if (modes.contains(m)) {
                out.add(m);
            }
        }
        modes.stream().filter(m -> !MODES.contains(m)).sorted().forEach(out::add);
        return out;
    }
}
