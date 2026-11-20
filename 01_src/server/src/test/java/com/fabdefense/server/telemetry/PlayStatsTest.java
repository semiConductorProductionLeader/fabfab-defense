package com.fabdefense.server.telemetry;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.store.JdbcAccountStore;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 262 §5: 운영자 지표 계산 (H2 메모리, PostgresPlayStatsTest가 PostgreSQL에서) */
class PlayStatsTest {
    private static final AtomicInteger DB = new AtomicInteger();
    static final long DAY = PlayEvents.DAY_MS;
    static final int OFFSET_MIN = 540;
    /** 오늘 (KST 날 번호) */
    static final long TODAY = 20_000;
    DataSource ds;
    JdbcAccountStore accounts;
    PlayEventStore events;
    PlayStats stats;
    long now;
    long day0;
    final List<PlayEventStore.Row> rows = new ArrayList<>();

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:stats" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        return h2;
    }

    @BeforeEach
    void setUp() {
        ds = newDataSource();
        accounts = new JdbcAccountStore(ds);
        events = new PlayEventStore(ds);
        stats = new PlayStats(ds, () -> now, OFFSET_MIN);
        now = stats.dayStart(TODAY) + 12 * 3_600_000L;
        day0 = TODAY - 9;
    }

    /** d날(KST) 정오쯤 */
    long at(long d) {
        return stats.dayStart(d) + 12 * 3_600_000L;
    }

    void ev(String account, long d, String name, String k, String k2, long v, String session, String app, String os) {
        rows.add(new PlayEventStore.Row(account, at(d), name, k, k2, v, session, app, os, at(d)));
    }

    void ev(String account, long d, String name, String k, String k2, long v) {
        ev(account, d, name, k, k2, v, "s" + account.toLowerCase(), "1.0.3", "Android");
    }

    void audit(String id, String account, long d, String claim) {
        accounts.addAudit(new AccountStore.Audit(id, 0, account, "done", null, claim, "{}", "", 0, 0, at(d)));
    }

    static String claim(String mode, int outcome, long wave, boolean forfeit) {
        return "{\"claim\":{\"outcome\":" + outcome + ",\"wave_reached\":" + wave + "},\"forfeit\":" + forfeit
                + (mode == null ? ",\"coop\":true" : ",\"mode\":\"" + mode + "\"") + "}";
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> find(Object list, String key, Object val) {
        for (Map<String, Object> m : (List<Map<String, Object>>) list) {
            if (val.equals(m.get(key))) {
                return m;
            }
        }
        return null;
    }

    @Test
    void dayBoundaryIsKst() {
        // KST 자정 = UTC 15:00 전날
        long kstMidnight = stats.dayStart(TODAY);
        assertEquals(TODAY, stats.day(kstMidnight));
        assertEquals(TODAY - 1, stats.day(kstMidnight - 1));
        assertEquals(0, Math.floorMod(kstMidnight + OFFSET_MIN * 60_000L, DAY));
    }

    @Test
    void computesAllSections() {
        assertTrue(accounts.createAccount("A", "h", at(day0)));
        assertTrue(accounts.createAccount("B", "h", at(day0)));
        assertTrue(accounts.createAccount("C", "h", at(TODAY)));
        // 활동: A는 0·1·7일, B는 0일 + 1일 판 결과
        ev("A", day0, "app_open", "ko", "first", 0);
        ev("A", day0 + 1, "app_open", "ko", "", 0);
        ev("A", day0 + 7, "app_open", "ko", "", 0);
        ev("B", day0, "app_open", "en", "", 0, "sb", "1.0.2", "iOS");
        audit("m1", "B", day0 + 1, claim("solo", 1, 40, false));
        // 세션: A 한 세션에 두 번(최댓값 120), B 30
        ev("A", day0, "session_end", "", "", 60);
        ev("A", day0, "session_end", "", "", 120);
        ev("B", day0, "session_end", "", "", 30);
        // 깔때기: A만 새 설치
        ev("A", day0, "screen", "title", "", 0);
        ev("A", day0, "screen", "lobby", "", 0);
        ev("A", day0, "tutorial", "start", "", 0);
        ev("A", day0, "tutorial", "slot", "", 0);
        ev("A", day0, "tutorial", "upgrade", "", 5);  // 344 전 앱의 옛 단계: 저장은 되나 깔때기에는 없다
        ev("B", day0, "screen", "title", "", 0);
        // 판
        audit("m2", "A", day0 + 1, claim("random", 2, 12, false));
        audit("m3", "A", day0 + 2, claim("solo", 0, 3, true));
        audit("m4", "A", day0 + 2, claim(null, 3, 25, false));
        ev("A", day0 + 1, "match_start", "random", "", 0);
        ev("A", day0 + 1, "match_start", "random", "", 0);
        // 매칭
        ev("A", day0 + 1, "match_wait", "random", "matched", 1000);
        ev("A", day0 + 1, "match_wait", "random", "matched", 3000);
        ev("A", day0 + 1, "match_wait", "random", "cancel", 5000);
        // 313 §7: 스토어 평가 요청 — A는 두 번(첫 승리·5판째), B는 설정에서 스토어
        ev("A", day0 + 1, "review", "prompt", "first_win", 1);
        ev("A", day0 + 2, "review", "prompt", "match_5", 2);
        ev("B", day0 + 2, "review", "store_page", "manual", 0);
        ev("A", day0 + 2, "review", "store_page", "manual", 0);
        // 기간 밖 (세지 않음)
        ev("A", day0 - 1, "app_open", "ko", "first", 0);
        audit("old", "A", day0 - 1, claim("solo", 1, 40, false));
        events.insert(rows);

        Map<String, Object> s = stats.compute(10);
        assertEquals(PlayStats.date(day0), s.get("from"));
        assertEquals(PlayStats.date(TODAY), s.get("to"));
        assertEquals(false, s.get("truncated"));

        Map<String, Object> d0 = find(s.get("daily"), "day", PlayStats.date(day0));
        assertEquals(2, d0.get("dau"));
        assertEquals(2, d0.get("new_accounts"));
        assertEquals(2L, d0.get("sessions"));
        assertEquals(75L, d0.get("avg_session_sec"));
        Map<String, Object> d1 = find(s.get("daily"), "day", PlayStats.date(day0 + 1));
        assertEquals(2, d1.get("dau"), "판 결과만 있는 B도 활동");
        assertEquals(Map.of("solo", 1, "random", 1), d1.get("matches"));
        assertEquals(1, find(s.get("daily"), "day", PlayStats.date(TODAY)).get("new_accounts"));

        Map<String, Object> r0 = find(s.get("retention"), "day", PlayStats.date(day0));
        assertEquals(2, r0.get("cohort"));
        assertEquals(2, r0.get("d1"));
        assertEquals(1, r0.get("d7"));
        Map<String, Object> rToday = find(s.get("retention"), "day", PlayStats.date(TODAY));
        assertNull(rToday.get("d1"), "아직 오지 않은 날");
        assertNull(find(s.get("retention"), "day", PlayStats.date(TODAY - 1)).get("d1"), "오늘은 아직 끝나지 않음");

        assertEquals(1L, find(s.get("funnel"), "step", "first_open").get("accounts"));
        assertEquals(1L, find(s.get("funnel"), "step", "screen:title").get("accounts"), "B는 새 설치가 아니다");
        assertEquals(1L, find(s.get("funnel"), "step", "tutorial:slot").get("accounts"));
        assertEquals(0L, find(s.get("funnel"), "step", "tutorial:done").get("accounts"));
        // 344 §5: 튜토리얼 깔때기는 새 다섯 단계
        @SuppressWarnings("unchecked")
        List<String> funnelSteps = ((List<Map<String, Object>>) s.get("funnel")).stream()
                .map(m -> (String) m.get("step")).toList();
        assertEquals(List.of("first_open", "screen:title", "screen:login", "screen:lobby", "tutorial:start",
                "tutorial:slot", "tutorial:place", "tutorial:more", "tutorial:combine", "tutorial:deploy",
                "tutorial:done", "tutorial:skip"), funnelSteps);

        Map<String, Object> random = find(s.get("modes"), "mode", "random");
        assertEquals(2L, random.get("starts"));
        assertEquals(1L, random.get("start_accounts"));
        assertEquals(1, random.get("finished"));
        assertEquals(1, random.get("losses"));
        Map<String, Object> solo = find(s.get("modes"), "mode", "solo");
        assertEquals(2, solo.get("finished"));
        assertEquals(1, solo.get("wins"));
        assertEquals(1, solo.get("forfeits"));
        assertNotNull(find(s.get("modes"), "mode", "coop"), "mode 없는 옛 줄");

        assertEquals(Map.of("12", 1), find(s.get("waves"), "mode", "random").get("lost_at"));
        assertEquals(Map.of("3", 1), find(s.get("waves"), "mode", "solo").get("forfeit_at"));
        assertEquals(Map.of("25", 1), find(s.get("waves"), "mode", "coop").get("lost_at"));

        Map<String, Object> matched = find(s.get("matching"), "result", "matched");
        assertEquals(2, matched.get("count"));
        assertEquals(1.0, matched.get("p50_sec"));
        assertEquals(3.0, matched.get("p90_sec"));
        assertEquals(5.0, find(s.get("matching"), "result", "cancel").get("p50_sec"));

        @SuppressWarnings("unchecked")
        List<Map<String, Object>> review = (List<Map<String, Object>>) s.get("review");
        assertEquals(3, review.size(), "kind·trigger 묶음");
        Map<String, Object> firstWin = find(review, "trigger", "first_win");
        assertEquals("prompt", firstWin.get("kind"));
        assertEquals(1L, firstWin.get("count"));
        assertEquals(1L, firstWin.get("accounts"));
        Map<String, Object> manual = find(review, "trigger", "manual");
        assertEquals("store_page", manual.get("kind"));
        assertEquals(2L, manual.get("count"));
        assertEquals(2L, manual.get("accounts"));

        @SuppressWarnings("unchecked")
        List<Map<String, Object>> versions = (List<Map<String, Object>>) s.get("versions");
        assertEquals(1, versions.size(), "최근 7일 app_open: A의 7일째(2일 전)만");
        assertEquals("1.0.3", versions.get(0).get("app"));
    }

    @Test
    void versionsCountLastSevenDays() {
        ev("A", TODAY, "app_open", "ko", "", 0);
        ev("A", TODAY - 1, "app_open", "ko", "", 0);
        ev("B", TODAY, "app_open", "en", "", 0, "sb", "1.0.2", "iOS");
        ev("C", TODAY - 8, "app_open", "en", "", 0, "sc", "0.9", "iOS");
        events.insert(rows);
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> v = (List<Map<String, Object>>) stats.compute(14).get("versions");
        assertEquals(2, v.size(), "8일 전은 빠짐");
        Map<String, Object> android = find(v, "app", "1.0.3");
        assertEquals("Android", android.get("os"));
        assertEquals(1L, android.get("accounts"), "계정 수 (줄 수 아님)");
        assertEquals("iOS", find(v, "app", "1.0.2").get("os"));
    }

    @Test
    void emptyDatabaseAndDayClamp() {
        Map<String, Object> s = stats.compute(1000);
        assertEquals(PlayStats.MAX_DAYS, s.get("days"));
        assertEquals(PlayStats.MAX_DAYS, ((List<?>) s.get("daily")).size());
        assertEquals(0L, find(s.get("funnel"), "step", "first_open").get("accounts"));
        assertEquals(List.of(), s.get("matching"));
        assertEquals(List.of(), s.get("review"));
    }

    @Test
    void percentileIsNearestRank() {
        assertEquals(0, PlayStats.percentile(new long[0], 50));
        assertEquals(5, PlayStats.percentile(new long[] {5}, 90));
        assertEquals(2, PlayStats.percentile(new long[] {1, 2, 3, 4}, 50));
        assertEquals(9, PlayStats.percentile(new long[] {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}, 90));
    }
}
