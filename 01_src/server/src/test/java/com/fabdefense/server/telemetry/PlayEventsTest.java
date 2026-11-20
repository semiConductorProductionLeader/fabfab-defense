package com.fabdefense.server.telemetry;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.store.JdbcAccountStore;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** 262 §4-2·§4-3: 플레이 기록 받기 (H2 메모리) */
class PlayEventsTest {
    private static final AtomicInteger DB = new AtomicInteger();
    static final JsonMapper JSON = JsonMapper.builder().build();
    long now = 100L * PlayEvents.DAY_MS;
    DataSource ds;
    JdbcTemplate jdbc;
    PlayEventStore store;
    PlayEvents events;

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:events" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        return h2;
    }

    @BeforeEach
    void setUp() {
        ds = newDataSource();
        jdbc = new JdbcTemplate(ds);
        new JdbcAccountStore(ds);
        store = new PlayEventStore(ds);
        events = new PlayEvents(TelemetryProperties.defaults(), store, () -> now);
    }

    static JsonNode j(String s) {
        return JSON.readTree(s.replace('\'', '"'));
    }

    String ev(String n, String k, String k2, long v, long ts) {
        return "{'n':'" + n + "','k':'" + k + "','k2':'" + k2 + "','v':" + v + ",'ts':" + ts + ",'s':'a1b2c3d4'}";
    }

    JsonNode batch(String... evs) {
        return j("{'t':'events','id':7,'app':'1.0.3','os':'Android','ev':[" + String.join(",", evs) + "]}");
    }

    int rows() {
        return jdbc.queryForObject("SELECT COUNT(*) FROM play_events", Integer.class);
    }

    @Test
    void storesValidEventsWithAccountAndBatchFields() {
        Map<String, Object> r = events.accept("ACC", batch(ev("app_open", "ko", "first", 0, now - 1000),
                ev("match_wait", "random", "cancel", 4200, now)));
        assertEquals("events_result", r.get("t"));
        assertEquals(7L, r.get("id"));
        assertEquals(true, r.get("ok"));
        assertEquals(2, r.get("stored"));
        assertEquals(0, rows(), "DB는 쓰기 스레드가 (웹소켓은 기다리지 않는다)");
        assertEquals(2, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE account_id = 'ACC' AND name = "
                + "'match_wait' AND k = 'random' AND k2 = 'cancel' AND v = 4200 AND app = '1.0.3' AND os = 'Android' "
                + "AND session = 'a1b2c3d4' AND at = ? AND received_at = ?", Integer.class, now, now));
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'app_open' AND at = ?",
                Integer.class, now - 1000));
    }

    @Test
    void dropsOnlyBadEvents() {
        Map<String, Object> r = events.accept("ACC", batch(
                ev("app_open", "ko", "", 0, now),
                ev("buy_gems", "x", "", 0, now), // 모르는 이름
                ev("screen", "Lobby", "", 0, now), // 대문자
                ev("screen", "a".repeat(33), "", 0, now), // 너무 김
                ev("match_wait", "random", "matched", -1, now), // 음수
                ev("match_wait", "random", "matched", PlayEvents.MAX_V + 1, now),
                "{'n':'screen','k':'lobby','v':0,'ts':1,'s':'XYZ'}", // 세션 모양
                "{'n':'screen','k':'lobby','v':'0','ts':1,'s':'ab'}", // 글자 숫자
                "{'n':'screen','v':0,'ts':" + now + ",'s':'ab'}", // k 없으면 ""
                "7"));
        assertEquals(2, r.get("stored"));
        events.drain();
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'screen' AND k = ''",
                Integer.class));
    }

    @Test
    void clampsDeviceTimeOutsideWindow() {
        events.accept("ACC", batch(ev("app_open", "ko", "", 0, now - 8 * PlayEvents.DAY_MS),
                ev("app_open", "en", "", 0, now + 10 * 60_000L), ev("app_open", "ja", "", 0, now + 60_000L)));
        events.drain();
        assertEquals(now, jdbc.queryForObject("SELECT at FROM play_events WHERE k = 'en'", Long.class), "5분 넘게 앞");
        assertEquals(now + 60_000L, jdbc.queryForObject("SELECT at FROM play_events WHERE k = 'ja'", Long.class));
        assertEquals(now, jdbc.queryForObject("SELECT at FROM play_events WHERE k = 'ko'", Long.class), "7일 넘게 뒤");
    }

    @Test
    void refusesWholeBatchWithCodes() {
        assertEquals("AUTH", events.accept(null, batch(ev("app_open", "ko", "", 0, now))).get("code"));
        assertEquals("BAD", events.accept("ACC", j("{'t':'events','id':1,'app':'1.0','os':'iOS','ev':{}}")).get("code"));
        assertEquals("BAD", events.accept("ACC", j("{'t':'events','app':'1.0','ev':[]}")).get("code"), "os 없음");
        assertEquals("BAD", events.accept("ACC", j("{'t':'events','app':'1.0<script>','os':'iOS','ev':[]}"))
                .get("code"));
        String[] many = new String[51];
        java.util.Arrays.fill(many, ev("app_open", "ko", "", 0, now));
        Map<String, Object> big = events.accept("ACC", batch(many));
        assertEquals(false, big.get("ok"));
        assertEquals("BAD", big.get("code"));
        assertEquals(7L, big.get("id"));
        var off = new PlayEvents(new TelemetryProperties(false, 180, 50, 600, 100), store, () -> now);
        assertFalse(off.enabled());
        assertEquals("OFF", off.accept("ACC", batch(ev("app_open", "ko", "", 0, now))).get("code"));
        events.drain();
        assertEquals(0, rows());
    }

    @Test
    void hourlyLimitPerAccount() {
        var small = new PlayEvents(new TelemetryProperties(true, 180, 50, 5, 100), store, () -> now);
        String e = ev("screen", "lobby", "", 0, now);
        assertEquals(3, small.accept("A", batch(e, e, e)).get("stored"));
        assertEquals(2, small.accept("A", batch(e, e, e)).get("stored"), "한도까지만");
        assertEquals(0, small.accept("A", batch(e)).get("stored"));
        assertEquals(1, small.accept("B", batch(e)).get("stored"), "계정마다 따로");
        now += PlayEvents.HOUR_MS;
        assertEquals(3, small.accept("A", batch(e, e, e)).get("stored"), "다음 시간 창");
    }

    @Test
    void fullQueueDropsWithoutBlocking() {
        var tiny = new PlayEvents(new TelemetryProperties(true, 180, 50, 600, 2), store, () -> now);
        String e = ev("screen", "lobby", "", 0, now);
        assertEquals(2, tiny.accept("A", batch(e, e, e)).get("stored"));
        assertEquals(2, tiny.drain());
        assertEquals(1, tiny.accept("A", batch(e)).get("stored"));
    }

    @Test
    void purgeRemovesOldRows() {  // 기본 보관 90일 (262 §4-4, 2026-10-09 바뀜)
        store.insert(List.of(
                new PlayEventStore.Row("A", now - 91 * PlayEvents.DAY_MS, "app_open", "ko", "", 0, "a", "1", "iOS", 0),
                new PlayEventStore.Row("A", now - 89 * PlayEvents.DAY_MS, "app_open", "ko", "", 0, "a", "1", "iOS", 0)));
        assertEquals(1, events.purge());
        assertEquals(1, rows());
    }

    @Test
    void writerThreadWritesAndCloseFlushes() throws Exception {
        events.start();
        events.accept("ACC", batch(ev("app_open", "ko", "", 0, now)));
        for (int i = 0; i < 100 && rows() == 0; i++) {
            Thread.sleep(20);
        }
        assertEquals(1, rows(), "쓰기 스레드");
        events.close();
        var later = new PlayEvents(TelemetryProperties.defaults(), store, () -> now);
        later.accept("ACC", batch(ev("app_open", "ko", "", 0, now)));
        later.close();
        assertEquals(2, rows(), "끌 때 남은 줄을 쓴다");
    }

    @Test
    void deletedAccountRowsAreNotWritten() {
        jdbc.update("INSERT INTO deleted_accounts (id, at) VALUES ('GONE', 1)");
        events.accept("GONE", batch(ev("app_open", "ko", "", 0, now)));
        events.accept("ACC", batch(ev("app_open", "ko", "", 0, now)));
        assertEquals(1, events.drain());
        assertEquals(List.of("ACC"), jdbc.queryForList("SELECT account_id FROM play_events", String.class));
    }

    /** 313 §7: 스토어 평가 이벤트 review (종류·계기·몇 번째) */
    @Test
    void acceptsReviewEvent() {
        Map<String, Object> r = events.accept("ACC", batch(ev("review", "prompt", "first_win", 1, now),
                ev("review", "store_page", "manual", 0, now)));
        assertEquals(2, r.get("stored"));
        assertEquals(2, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'review' AND k = 'prompt' "
                + "AND k2 = 'first_win' AND v = 1", Integer.class));
    }

    /** 335 §4: 판 도중 깬 웨이브 wave (모드·깬 웨이브) */
    @Test
    void acceptsWaveEvent() {
        Map<String, Object> r = events.accept("ACC", batch(ev("wave", "solo", "", 5, now)));
        assertEquals(1, r.get("stored"));
        assertEquals(1, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'wave' AND k = 'solo' AND v = 5",
                Integer.class));
    }

    /** 336 §1·§2·§3: 시작 로그인 결과 login, 혼자 하기 도우미 coach, 광고 실패 까닭 failed_consent */
    @Test
    void acceptsLoginCoachAndAdDetail() {
        Map<String, Object> r = events.accept("ACC", batch(ev("login", "google", "cancelled", 3200, now),
                ev("coach", "slot", "", 1, now), ev("ad", "double_reward", "failed_consent", 190, now)));
        assertEquals(3, r.get("stored"));
        assertEquals(3, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'login' AND k = 'google' "
                + "AND k2 = 'cancelled' AND v = 3200", Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'coach' AND k = 'slot' AND v = 1",
                Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'ad' AND k2 = 'failed_consent'",
                Integer.class));
    }

    /** 339 §6: 혼자 하기 다시 도전 retry (offer·accept·decline, 웨이브) */
    /** 340 §7: 오늘의 도전 open·start(free/wafer)·finish */
    @Test
    void acceptsDailyEvent() {
        Map<String, Object> r = events.accept("ACC", batch(ev("daily", "open", "", 0, now),
                ev("daily", "start", "free", 0, now), ev("daily", "finish", "lose", 31, now)));
        assertEquals(3, r.get("stored"));
        assertEquals(3, events.drain());
        assertEquals(3, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'daily'", Integer.class));
    }

    /** 343 §7: 로컬 알림 push (묻기·권한·설정 줄·예약 수) */
    @Test
    void acceptsPushEvent() {
        Map<String, Object> r = events.accept("ACC", batch(ev("push", "ask_shown", "", 0, now),
                ev("push", "granted", "", 0, now), ev("push", "scheduled", "", 5, now)));
        assertEquals(3, r.get("stored"));
        assertEquals(3, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'push' AND k = 'scheduled' AND v = 5",
                Integer.class));
        assertEquals(3, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'push'", Integer.class));
    }

    @Test
    void acceptsRetryEvent() {
        Map<String, Object> r = events.accept("ACC", batch(ev("retry", "offer", "", 27, now),
                ev("retry", "accept", "", 21, now), ev("ad", "retry", "rewarded", 9100, now)));
        assertEquals(3, r.get("stored"));
        assertEquals(3, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'retry' AND k = 'offer' AND v = 27",
                Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'retry' AND k = 'accept' AND v = 21",
                Integer.class));
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'ad' AND k = 'retry'",
                Integer.class));
    }

    /** 264 §8: 광고 이벤트 ad (자리·결과·걸린 ms) */
    @Test
    void acceptsAdEvent() {
        Map<String, Object> r = events.accept("ACC", batch(ev("ad", "gold", "rewarded", 8200, now)));
        assertEquals(1, r.get("stored"));
        assertEquals(1, events.drain());
        assertEquals(1, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE name = 'ad' AND k = 'gold' "
                + "AND k2 = 'rewarded' AND v = 8200", Integer.class));
    }
}
