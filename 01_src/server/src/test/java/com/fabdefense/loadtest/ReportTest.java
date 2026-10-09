package com.fabdefense.loadtest;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.ReplayVerifier;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** 207 §3 판정·§4 요약·서버 자원 자르기·JSON */
class ReportTest {
    static Stats of(double... v) {
        Stats s = new Stats();
        for (double x : v) {
            s.add(x);
        }
        return s;
    }

    static RelayResult level(int pairs, double p99, long start, long end) {
        Stats match = new Stats();
        for (int i = 0; i < pairs * 2; i++) {
            match.add(10);
        }
        return new RelayResult(pairs, pairs * 2, 0, of(5), match, of(3), of(p99), 100, 100, 100, Map.of(),
                0, 0, end - start, of(1), start, end, -1, -1, -1);
    }

    /** 207 바뀜 1: DB 표본을 단계 구간으로 잘라 붙이고, 메타·DB 열과 JSON 키 */
    @Test
    void dbStatsAndMetaColumns() throws Exception {
        RelayResult base = level(10, 20, 1000, 2000);
        RelayResult r = new RelayResult(base.pairs(), base.connected(), 0, base.register(), base.match(), base.delay(),
                base.turn(), 100, 100, 100, Map.of(), 0, 0, 1000, of(1), 1000, 2000, -1, -1, -1, of(10, 30), of(50),
                -1, -1, -1);
        List<RelayResult> rs = Report.withDbStats(List.of(r), List.of(new double[] {500, 90, 999999},
                new double[] {1500, 40, 204800}, new double[] {1800, 60, 102400}));
        assertEquals(50, rs.getFirst().dbCpuAvg(), 1e-9);
        assertEquals(60, rs.getFirst().dbCpuMax(), 1e-9);
        assertEquals(200, rs.getFirst().dbMemMaxMb(), 1e-9, "구간 밖 표본은 뺀다");
        String table = Report.relayTable(rs);
        assertTrue(table.contains("메타 2개"), table);
        assertTrue(table.contains("DB CPU 50/60%"), table);
        JsonNode j = JsonMapper.builder().build().readTree(Report.relayJson(rs)).get("levels").get(0);
        assertEquals(2, j.get("meta_count").asInt());
        assertEquals(50, j.get("result_p99_ms").asDouble(), 1e-9);
        assertEquals(200, j.get("db_mem_max_mb").asDouble(), 1e-9);
        assertEquals(-1, JsonMapper.builder().build().readTree(Report.relayJson(List.of(base))).get("levels").get(0)
                .get("meta_p99_ms").asDouble(), 1e-9, "메타가 없으면 −1");
    }

    @Test
    void verdictLargestPassing() {
        String v = Report.relayVerdict(List.of(level(10, 20, 0, 1), level(50, 60, 0, 1), level(100, 400, 0, 1)));
        assertTrue(v.contains("50"), v);
        assertTrue(v.contains("동시 판"), v);
    }

    @Test
    void verdictAllPassAndAllFail() {
        assertTrue(Report.relayVerdict(List.of(level(10, 20, 0, 1), level(50, 30, 0, 1))).contains("한계는 더 위"));
        assertTrue(Report.relayVerdict(List.of(level(10, 400, 0, 1))).contains("모든 단계"));
    }

    @Test
    void serverStatsSlicedByLevelTime() {
        List<double[]> samples = List.of(
                new double[] {1000, 10, 100_000}, new double[] {1500, 30, 200_000},
                new double[] {3000, 90, 900_000});
        List<RelayResult> r = Report.withServerStats(List.of(level(10, 20, 900, 2000), level(50, 20, 2500, 3500)), samples);
        assertEquals(20, r.get(0).cpuAvg(), 1e-9);
        assertEquals(30, r.get(0).cpuMax(), 1e-9);
        assertEquals(200_000 / 1024.0, r.get(0).rssMaxMb(), 1e-9);
        assertEquals(90, r.get(1).cpuMax(), 1e-9);
    }

    @Test
    void verifySummaryUsesServerThreads() {
        ReplayVerifier.Result first = new ReplayVerifier.Result(3, 20, 1, 7, 99, 12600);
        List<VerifyResult> rs = List.of(new VerifyResult(1, 3, of(5000), 15000, 12, 0, first),
                new VerifyResult(2, 6, of(5000), 15000, 24, 0, first));
        String s = Report.verifySummary(rs, 12, 2);
        assertTrue(s.contains("24"), s);
        assertTrue(s.contains("288"), "분당 24 × 12분 = 동시 판 288: " + s);
        assertTrue(Report.verifySummary(rs.subList(0, 1), 12, 2).contains("재지 않았"));
    }

    @Test
    void jsonShape() {
        JsonNode j = JsonMapper.builder().build().readTree(Report.relayJson(List.of(level(10, 20, 0, 1))));
        assertEquals("relay", j.get("command").asString());
        JsonNode l = j.get("levels").get(0);
        assertEquals(10, l.get("pairs").asInt());
        assertEquals(20, l.get("turn_p99_ms").asDouble());
        assertTrue(l.get("passes").asBoolean());
    }

    @Test
    void botLimitedStageIsNotAPass() {
        RelayResult ok = level(10, 20, 0, 1);
        RelayResult late = new RelayResult(50, 100, 0, of(5), ok.match(), of(3), of(20), 100, 100, 100, Map.of(),
                0, 0, 1, of(300), 0, 1, -1, -1, -1);
        assertTrue(late.botLimited());
        assertFalse(late.passes(), "봇이 계획대로 못 보냈으면 서버 통과로 치지 않는다");
        String t = Report.relayTable(List.of(ok, late));
        assertTrue(t.contains("봇 한계"), t);
        assertTrue(t.contains("지각"), t);
        assertTrue(Report.relayVerdict(List.of(ok, late)).contains("10"));
    }

    @Test
    void oneTickLagIsNotBotLimited() {
        RelayResult r = new RelayResult(10, 20, 0, of(5), level(10, 20, 0, 1).match(), of(3), of(20), 100, 100, 100,
                Map.of(), 0, 0, 1, of(60), 0, 1, -1, -1, -1);
        assertFalse(r.botLimited(), "늦은 턴은 다음 틱에 몰아 보내 부하 총량은 같다 — 한두 틱 지각은 봇 한계가 아니다");
        assertTrue(r.passes());
    }

    @Test
    void verdictSaysBotLimitNotServer() {
        RelayResult late = new RelayResult(50, 100, 0, of(5), level(50, 20, 0, 1).match(), of(3), of(20), 100, 100, 100,
                Map.of(), 0, 0, 1, of(300), 0, 1, -1, -1, -1);
        String v = Report.relayVerdict(List.of(late));
        assertTrue(v.contains("봇"), v);
        assertFalse(v.contains("모든 단계가 기준"), v);
    }
}
