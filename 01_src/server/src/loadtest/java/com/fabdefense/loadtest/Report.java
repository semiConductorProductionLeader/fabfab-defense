package com.fabdefense.loadtest;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/** 보고서 (207 §3·§4): 사람이 읽는 표, 판정, JSON */
public final class Report {
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private Report() {
    }

    public static String relayTable(List<RelayResult> rs) {
        StringBuilder b = new StringBuilder();
        b.append(String.format("%6s %9s %13s %13s %30s %9s %9s %6s %6s %9s %8s %11s %s%n", "판", "연결 실패", "등록 p50/p99",
                "매칭 p50/p99", "턴 왕복 p50/p95/p99/최대 ms", "되돌아옴", "동료 턴", "오류", "끊김", "CPU 평균/최대", "RSS 최대", "봇 지각 p99", "판정"));
        for (RelayResult r : rs) {
            double sent = Math.max(1, r.sentTurns());
            b.append(String.format("%6d %4d/%-4d %6.0f/%-6.0f %6.0f/%-6.0f %7.1f/%5.1f/%5.1f/%6.1f %8.2f%% %8.2f%% %6d %6d %s %s %9.1fms %s%n",
                    r.pairs(), r.connectFailed(), r.pairs() * 2, r.register().p50(), r.register().p99(),
                    r.match().p50(), r.match().p99(), r.turn().p50(), r.turn().p95(), r.turn().p99(), r.turn().max(),
                    r.echoedTurns() / sent * 100, r.partnerTurns() / sent * 100,
                    r.errors().values().stream().mapToInt(Integer::intValue).sum(), r.closedMidway() + r.unfinished(),
                    r.cpuAvg() < 0 ? "        -" : String.format("%4.0f/%-4.0f", r.cpuAvg(), r.cpuMax()),
                    r.rssMaxMb() < 0 ? "-" : String.format("%.0fMB", r.rssMaxMb()),
                    r.lag().p99(), r.botLimited() ? "봇 한계" : r.passes() ? "통과" : "넘음"));
            if (r.meta().count() > 0 || r.result().count() > 0 || r.dbCpuAvg() >= 0) {
                // 바뀜 1: 메타 왕복·판 결과 왕복 (--meta-sec), DB 자원 (--db-stats)
                b.append(String.format("       메타 %d개 p50/p99 %.0f/%.0fms · 판 결과 %d개 p50/p99 %.0f/%.0fms · DB CPU %s · DB 메모리 %s%n",
                        r.meta().count(), r.meta().p50(), r.meta().p99(), r.result().count(), r.result().p50(),
                        r.result().p99(), r.dbCpuAvg() < 0 ? "-" : String.format("%.0f/%.0f%%", r.dbCpuAvg(), r.dbCpuMax()),
                        r.dbMemMaxMb() < 0 ? "-" : String.format("%.0fMB", r.dbMemMaxMb())));
            }
            if (!r.errors().isEmpty()) {
                b.append("       오류: ").append(r.errors()).append('\n');
            }
        }
        if (rs.stream().anyMatch(RelayResult::botLimited)) {
            b.append("!! 봇 한계: 봇 스케줄러가 계획 시각보다 " + (int) RelayResult.LAG_LIMIT_MS
                    + "ms 넘게 지각(p99) — 실제 부하가 표시보다 작다. 봇을 다른 기계에서 돌린다\n");
        }
        return b.toString();
    }

    /** 판 p99 ≤ 150ms·되돌아옴 99.9%·오류 0인 가장 큰 단계 (§3 끝) */
    public static String relayVerdict(List<RelayResult> rs) {
        int best = -1;
        int max = 0;
        for (RelayResult r : rs) {
            max = Math.max(max, r.pairs());
            if (r.passes()) {
                best = Math.max(best, r.pairs());
            }
        }
        if (best < 0 && rs.stream().anyMatch(RelayResult::botLimited)) {
            return "판정: 봇 한계로 서버를 판정하지 못했다 (봇 스케줄러 지각 p99 > " + (int) RelayResult.LAG_LIMIT_MS
                    + "ms) — 봇을 다른 기계에서 돌린다";
        }
        if (best < 0) {
            return "판정: 모든 단계가 기준(턴 왕복 p99 ≤ " + (int) RelayResult.P99_LIMIT_MS + "ms, 오류·끊김 0)을 넘었다";
        }
        if (best == max && rs.stream().allMatch(RelayResult::passes)) {
            return "판정: 마지막 단계 동시 판 " + max + "개까지 통과 (한계는 더 위)";
        }
        return "판정: 이 환경에서 버틴 동시 판 = " + best + "개 (턴 왕복 p99 ≤ " + (int) RelayResult.P99_LIMIT_MS + "ms)";
    }

    /** 스크립트가 적은 서버 자원 표본 [유닉스ms, cpu%, rssKB]을 단계 시간 구간으로 잘라 붙인다 */
    public static List<RelayResult> withServerStats(List<RelayResult> rs, List<double[]> samples) {
        List<RelayResult> out = new ArrayList<>();
        for (RelayResult r : rs) {
            double[] a = window(r, samples);
            out.add(a == null ? r : r.withServer(a[0], a[1], a[2]));
        }
        return out;
    }

    /** 바뀜 1: DB 자원 표본 [유닉스ms, cpu%, memKB]을 단계 시간 구간으로 잘라 붙인다 */
    public static List<RelayResult> withDbStats(List<RelayResult> rs, List<double[]> samples) {
        List<RelayResult> out = new ArrayList<>();
        for (RelayResult r : rs) {
            double[] a = window(r, samples);
            out.add(a == null ? r : r.withDb(a[0], a[1], a[2]));
        }
        return out;
    }

    /** 단계 구간 안 표본의 {cpu 평균, cpu 최대, 메모리 최대 MB}. 표본이 없으면 null */
    private static double[] window(RelayResult r, List<double[]> samples) {
        double sum = 0;
        double max = -1;
        double mem = -1;
        int n = 0;
        for (double[] s : samples) {
            if (s[0] >= r.startMs() && s[0] <= r.endMs()) {
                sum += s[1];
                max = Math.max(max, s[1]);
                mem = Math.max(mem, s[2] / 1024.0);
                n++;
            }
        }
        return n == 0 ? null : new double[] {sum / n, max, mem};
    }

    public static String verifyTable(List<VerifyResult> rs) {
        StringBuilder b = new StringBuilder();
        b.append(String.format("%6s %6s %28s %14s %6s%n", "동시", "횟수", "한 번 p50/p95/최대 초", "분당 처리 판", "실패"));
        for (VerifyResult r : rs) {
            b.append(String.format("%6d %6d %10.1f/%6.1f/%8.1f %14.1f %6d%n", r.threads(), r.count(),
                    r.each().p50() / 1000, r.each().p95() / 1000, r.each().max() / 1000, r.perMinute(), r.failures()));
        }
        VerifyResult any = rs.stream().filter(r -> r.first() != null).findFirst().orElse(null);
        if (any != null) {
            b.append(String.format("녹화: %d턴, 웨이브 %d, 결과 %d%n", any.first().turns(), any.first().wave(), any.first().outcome()));
        }
        if (rs.stream().anyMatch(r -> r.failures() > 0)) {
            b.append("!! 실패가 있다 — 검증 오류이거나 같은 녹화의 결과가 달라졌다 (결정론 깨짐)\n");
        }
        return b.toString();
    }

    /** 서버 설정 verify-threads 기준 분당 처리와 따라가는 동시 판 수 (§4 끝) */
    public static String verifySummary(List<VerifyResult> rs, int matchMinutes, int serverThreads) {
        for (VerifyResult r : rs) {
            if (r.threads() == serverThreads && r.failures() > 0) {
                return "서버 설정 verify-threads=" + serverThreads + ": 검증 실패 " + r.failures()
                        + "번 — 처리량을 믿을 수 없다 (Godot 경로·녹화를 확인)";
            }
            if (r.threads() == serverThreads) {
                long concurrent = Math.round(r.perMinute() * matchMinutes);
                return String.format("서버 설정 verify-threads=%d: 분당 %.0f판 검증. 한 판이 평균 %d분이면 동시 판 약 %d개까지 검증이 따라간다",
                        serverThreads, r.perMinute(), matchMinutes, concurrent);
            }
        }
        return "서버 설정 verify-threads=" + serverThreads + " 단계를 재지 않았다 (--threads에 넣으면 요약이 나온다)";
    }

    public static String relayJson(List<RelayResult> rs) {
        List<Map<String, Object>> levels = new ArrayList<>();
        for (RelayResult r : rs) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("pairs", r.pairs());
            m.put("connected", r.connected());
            m.put("connect_failed", r.connectFailed());
            m.put("register_p50_ms", r.register().p50());
            m.put("register_p99_ms", r.register().p99());
            m.put("matched", r.match().count());
            m.put("match_p50_ms", r.match().p50());
            m.put("match_p99_ms", r.match().p99());
            m.put("delay_p50_turns", r.delay().p50());
            m.put("turn_p50_ms", r.turn().p50());
            m.put("turn_p95_ms", r.turn().p95());
            m.put("turn_p99_ms", r.turn().p99());
            m.put("turn_max_ms", r.turn().max());
            m.put("sent_turns", r.sentTurns());
            m.put("echoed_turns", r.echoedTurns());
            m.put("partner_turns", r.partnerTurns());
            m.put("errors", r.errors());
            m.put("closed_midway", r.closedMidway());
            m.put("unfinished", r.unfinished());
            m.put("elapsed_ms", r.elapsedMs());
            m.put("bot_lag_p99_ms", r.lag().p99());
            m.put("bot_lag_max_ms", r.lag().max());
            m.put("bot_limited", r.botLimited());
            m.put("cpu_avg", r.cpuAvg());
            m.put("cpu_max", r.cpuMax());
            m.put("rss_max_mb", r.rssMaxMb());
            m.put("meta_count", r.meta().count());
            m.put("meta_p50_ms", r.meta().count() == 0 ? -1 : r.meta().p50());
            m.put("meta_p99_ms", r.meta().count() == 0 ? -1 : r.meta().p99());
            m.put("result_count", r.result().count());
            m.put("result_p50_ms", r.result().count() == 0 ? -1 : r.result().p50());
            m.put("result_p99_ms", r.result().count() == 0 ? -1 : r.result().p99());
            m.put("db_cpu_avg", r.dbCpuAvg());
            m.put("db_cpu_max", r.dbCpuMax());
            m.put("db_mem_max_mb", r.dbMemMaxMb());
            m.put("start_ms", r.startMs());
            m.put("end_ms", r.endMs());
            m.put("passes", r.passes());
            levels.add(m);
        }
        return JSON.writeValueAsString(Map.of("command", "relay", "levels", levels, "verdict", relayVerdict(rs)));
    }

    public static String verifyJson(List<VerifyResult> rs, String summary) {
        List<Map<String, Object>> levels = new ArrayList<>();
        for (VerifyResult r : rs) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("threads", r.threads());
            m.put("count", r.count());
            m.put("each_p50_ms", r.each().p50());
            m.put("each_p95_ms", r.each().p95());
            m.put("each_max_ms", r.each().max());
            m.put("per_minute", r.perMinute());
            m.put("failures", r.failures());
            levels.add(m);
        }
        return JSON.writeValueAsString(Map.of("command", "verify", "levels", levels, "summary", summary));
    }
}
