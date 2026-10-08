package com.fabdefense.server.ops;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.ads.AdViewStore;
import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.store.JdbcAccountStore;
import com.fabdefense.server.telemetry.PlayEventStore;
import com.fabdefense.server.telemetry.PlayStats;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DelegatingDataSource;
import tools.jackson.databind.json.JsonMapper;

/** 315 §4-3·§5: 어제(KST)만 세고, 09:00 뒤 그날 한 번만, 노드 둘이면 하나만 */
class OpsDigestTest {
    static final AtomicInteger DB = new AtomicInteger();
    static final MetaData DATA = MetaData.load(Path.of("../client/data"));
    static final ZoneId KST = ZoneId.of("Asia/Seoul");
    static final JsonMapper JSON = JsonMapper.builder().build();
    static final LocalDate TODAY = LocalDate.of(2026, 10, 9);

    DataSource ds;
    JdbcTemplate jdbc;
    JdbcAccountStore accounts;
    PlayEventStore events;
    AdViewStore ads;
    final List<String> posted = new CopyOnWriteArrayList<>();
    SlackNotifier notifier;
    long now;
    final List<PlayEventStore.Row> rows = new ArrayList<>();

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:opsdigest" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        ds = h2;
        jdbc = new JdbcTemplate(ds);
        accounts = new JdbcAccountStore(ds);
        events = new PlayEventStore(ds);
        ads = new AdViewStore(ds);
        notifier = new SlackNotifier(json -> {
            posted.add(JSON.readTree(json).get("text").asString());
            return 200;
        }, 10, 20, () -> now);
        now = kst(TODAY, 9, 0);
    }

    static long kst(LocalDate day, int hour, int minute) {
        return LocalDateTime.of(day, LocalTime.of(hour, minute)).atZone(KST).toInstant().toEpochMilli();
    }

    OpsDigest digest(String node, boolean adsOff) {
        PlayStats stats = new PlayStats(ds, () -> now, 540);
        return new OpsDigest(OpsSlackProperties.defaults(), ds, stats, DATA, notifier, () -> now, () -> 90 * 60_000L,
                node, adsOff);
    }

    void ev(String account, long at, String name, String k, String k2, long v) {
        rows.add(new PlayEventStore.Row(account, at, name, k, k2, v, "s", "1.0.3", "Android", at));
    }

    void audit(String id, String account, long at, String mode, int outcome, boolean forfeit) {
        String claim = "{\"claim\":{\"outcome\":" + outcome + ",\"wave_reached\":10},\"forfeit\":" + forfeit
                + (mode == null ? ",\"coop\":true" : ",\"mode\":\"" + mode + "\"") + "}";
        accounts.addAudit(new AccountStore.Audit(id, 0, account, "done", null, claim, "{}", "", 0, 0, at));
    }

    void purchase(String tx, String account, String product, long at, String env) {
        jdbc.update("INSERT INTO purchases (receipt, account_id, product, at, items, env) VALUES (?, ?, ?, ?, '', ?)", tx,
                account, product, at, env);
    }

    @Test
    void countsYesterdayOnlyWithSourcesSplit() throws Exception {
        LocalDate y = TODAY.minusDays(1);
        long yStart = kst(y, 0, 0);
        long yEnd = kst(TODAY, 0, 0);
        long mid = kst(y, 12, 0);
        // 계정: 어제 새 2 (경계 포함), 그제 1, 오늘 1
        assertTrue(accounts.createAccount("A1", "h", yStart));
        assertTrue(accounts.createAccount("A2", "h", yEnd - 1));
        assertTrue(accounts.createAccount("B1", "h", yStart - 1));
        assertTrue(accounts.createAccount("C1", "h", yEnd));
        // 활성: A1(app_open) · B1(판) · A2(session_end) = 3, C1은 오늘 → 안 셈
        ev("A1", mid, "app_open", "ko", "", 0);
        ev("A2", mid, "session_end", "", "", 60);
        ev("C1", yEnd, "app_open", "ko", "", 0);
        ev("B1", yStart - 1, "app_open", "ko", "", 0);
        audit("m1", "B1", mid, "random", 1, false); // 협동 승
        audit("m2", "A1", mid, "friend", 2, false); // 협동 패
        audit("m3", "A1", mid, null, 1, true); // 옛 줄 coop, 포기 → 승 아님
        audit("m4", "A2", mid, "solo", 1, false); // 혼자 승
        audit("m5", "A2", mid, "tutorial", 1, false); // 튜토리얼은 혼자 쪽
        audit("m6", "C1", yEnd, "solo", 1, false); // 오늘
        ev("A1", mid, "match_start", "random", "", 0);
        ev("A1", mid, "match_start", "random", "", 0);
        ev("A2", mid, "match_start", "solo", "", 0);
        ev("A2", yStart - 1, "match_start", "solo", "", 0);
        ev("A1", mid, "review", "prompt", "first_win", 1);
        ev("A1", mid, "review", "store", "", 1);
        ev("A2", yEnd, "review", "prompt", "n5", 1);
        events.insert(rows);
        // 결제: 실제 4 (구글 2 diamonds_m, 애플 1 pass_premium, 옛 줄 env null 1), 테스트 2 (sandbox·fake), 그제 1
        purchase("google:1", "A1", "diamonds_m", mid, "google");
        purchase("google:2", "A2", "diamonds_m", yEnd - 1, "google_promo");
        purchase("apple:1", "B1", "pass_premium", yStart, "production");
        purchase("apple:2", "B1", "diamonds_s", mid, "sandbox");
        purchase("fake:1", "A1", "diamonds_s", mid, "fake");
        purchase("apple:old", "A1", "diamonds_s", mid, null);
        purchase("apple:3", "A1", "diamonds_l", yStart - 1, "production");
        // 환불 회수: 어제 1 (산 날은 그제), 오늘 1
        jdbc.update("UPDATE purchases SET revoked_at = ?, revoke_reason = 'apple_refund' WHERE receipt = 'apple:3'", mid);
        jdbc.update("UPDATE purchases SET revoked_at = ? WHERE receipt = 'apple:old'", yEnd);
        // 광고 보상: 어제 2, 오늘 1, 콜백만 오고 지급 안 된 것 1
        assertTrue(ads.claim("n1", "A1", "double", mid));
        assertTrue(ads.claim("n2", "A2", "double", yEnd - 1));
        assertTrue(ads.claim("n3", "A1", "double", yEnd));
        ads.recordSsv("n4", "A1", "double", "t", mid);
        // 삭제: 어제 1, 오늘 1
        jdbc.update("INSERT INTO deleted_accounts (id, at) VALUES ('D1', ?)", mid);
        jdbc.update("INSERT INTO deleted_accounts (id, at) VALUES ('D2', ?)", yEnd);

        try (OpsDigest d = digest("n1", false)) {
            OpsMessages.DigestReport r = d.collect(y);
            assertEquals(y, r.day());
            assertEquals(2, r.newAccounts());
            assertEquals(3, r.active());
            assertEquals(1, r.deleted());
            assertEquals(Map.of("random", 2L, "solo", 1L), r.starts());
            assertEquals(3, r.finishedCoop());
            assertEquals(1, r.winsCoop());
            assertEquals(2, r.finishedSolo());
            assertEquals(2, r.winsSolo());
            assertEquals(4, r.purchases(), "실제 결제 = google·google_promo·production·옛 줄");
            assertEquals(2, r.testPurchases());
            assertEquals(499 * 2 + 799 + 99, r.usdCents());
            assertEquals(5900 * 2 + 9900 + 1200, r.krw());
            assertEquals(List.of("diamonds_m", "diamonds_s", "pass_premium"), new ArrayList<>(r.byProduct().keySet()),
                    "많은 순, 같으면 이름 순");
            assertEquals(Map.of("diamonds_m", 2L, "diamonds_s", 1L, "pass_premium", 1L), r.byProduct());
            assertEquals(1, r.refunds());
            assertEquals(2, r.adRewards());
            assertFalse(r.adsOff());
            assertEquals(1, r.reviewPrompts());
            assertEquals("n1", r.node());
            assertEquals(90 * 60_000L, r.uptimeMs());
            assertTrue(r.db().startsWith("H2 "), r.db());
            assertEquals("""
                    ☀️ 아침 요약 2026-10-08 (목) KST
                    계정: 새 2 · 활성 3 · 삭제 1
                    판: 시작 3 (협동 2 · 혼자 1) · 끝 5 — 협동 3 (승 1, 33%) · 혼자 2 (승 2, 100%)
                    결제: 4건 $18.96 / ₩22,900 (diamonds_m 2, diamonds_s 1, pass_premium 1) · 환불 회수 1 · 테스트 2
                    광고: 보상 2 · 평가 요청 1
                    """ + "서버: n1 · 가동 1시간 30분 · " + r.db(), OpsMessages.digest(r));
        }
        try (OpsDigest d = digest("", true)) {
            OpsMessages.DigestReport r = d.collect(y);
            assertEquals(0, r.adRewards(), "광고 off면 세지 않는다");
            assertTrue(r.adsOff());
            assertEquals("단일", r.node());
        }
    }

    @Test
    void sendsOnceADayAfterHourAcrossNodes() throws Exception {
        try (OpsDigest n1 = digest("n1", false); OpsDigest n2 = digest("n2", false)) {
            now = kst(TODAY, 8, 59);
            assertFalse(n1.tick(), "09:00 전");
            assertFalse(n2.tick());
            assertEquals(0, posted.size());
            now = kst(TODAY, 9, 0);
            assertTrue(n1.tick(), "첫 tick이 보낸다");
            assertFalse(n2.tick(), "다른 노드는 선점에 져서 안 보낸다");
            assertFalse(n1.tick(), "같은 날 두 번 안 보낸다");
            now = kst(TODAY, 23, 59);
            assertFalse(n1.tick());
            assertFalse(n2.tick());
            assertTrue(notifier.awaitIdle(5000));
            assertEquals(1, posted.size());
            assertTrue(posted.get(0).startsWith("☀️ 아침 요약 2026-10-08 (목) KST\n"), posted.get(0));
            // 다음 날: 이번엔 n2가 먼저
            now = kst(TODAY.plusDays(1), 9, 1);
            assertTrue(n2.tick());
            assertFalse(n1.tick());
            assertTrue(notifier.awaitIdle(5000));
            assertEquals(2, posted.size());
            assertTrue(posted.get(1).startsWith("☀️ 아침 요약 2026-10-09 (금) KST\n"), posted.get(1));
            // 재시작한 노드(메모리 비움)도 DB 줄 때문에 안 보낸다
            try (OpsDigest n3 = digest("n3", false)) {
                assertFalse(n3.tick());
            }
            assertEquals(2, posted.size());
        }
    }

    @Test
    void collectFailureKeepsClaimAndRetriesNextTick() throws Exception {
        AtomicBoolean broken = new AtomicBoolean(true);
        DataSource flaky = new DelegatingDataSource(ds) {
            @Override
            public Connection getConnection() throws SQLException {
                if (broken.get()) {
                    throw new SQLException("db away");
                }
                return super.getConnection();
            }
        };
        PlayStats stats = new PlayStats(flaky, () -> now, 540); // 선점(guard)은 멀쩡한 ds, 계산만 끊긴다
        try (OpsDigest d = new OpsDigest(OpsSlackProperties.defaults(), ds, stats, DATA, notifier, () -> now,
                () -> 0L, "n1", false); OpsDigest other = digest("n2", false)) {
            now = kst(TODAY, 9, 0);
            assertFalse(d.tick(), "계산 실패 — 선점은 했다");
            assertFalse(other.tick(), "다른 노드는 못 보낸다 (선점은 n1)");
            now += OpsDigest.TICK_MS;
            assertFalse(d.tick());
            broken.set(false);
            now += OpsDigest.TICK_MS;
            assertTrue(d.tick(), "다음 분에 다시 보낸다");
            assertFalse(d.tick());
            assertTrue(notifier.awaitIdle(5000));
            assertEquals(1, posted.size());
        }
        // 계속 실패하면 30번 뒤 포기 (그날은 다시 시도하지 않는다)
        posted.clear();
        broken.set(true);
        try (OpsDigest d = new OpsDigest(OpsSlackProperties.defaults(), ds, stats, DATA, notifier, () -> now,
                () -> 0L, "n1", false)) {
            now = kst(TODAY.plusDays(1), 9, 0);
            for (int i = 0; i < OpsDigest.MAX_RETRIES; i++) {
                assertFalse(d.tick());
                now += OpsDigest.TICK_MS;
            }
            broken.set(false);
            assertFalse(d.tick(), "포기한 뒤에는 그날 안 보낸다");
            assertEquals(0, posted.size());
        }
    }

    @Test
    void disabledNotifierNeverPosts() throws Exception {
        try (SlackNotifier off = new SlackNotifier(null, 10, 20, () -> now);
                OpsDigest d = new OpsDigest(OpsSlackProperties.defaults(), ds, new PlayStats(ds, () -> now, 540), DATA,
                        off, () -> now, () -> 0L, "n1", false)) {
            now = kst(TODAY, 9, 0);
            assertTrue(d.tick(), "선점·계산은 되지만");
            assertTrue(off.awaitIdle(10));
            assertEquals(0, posted.size());
        }
    }
}
