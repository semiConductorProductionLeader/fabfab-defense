package com.fabdefense.server.ads;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.store.JdbcAccountStore;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;

/** 264 §7-3·§7-5: ad_views 표, 문 세 방식, 콜백 받는 곳, 계정 삭제 */
class AdViewGateTest {
    private static final AtomicInteger DB = new AtomicInteger();
    static final String N1 = "0123456789abcdef0123456789abcdef";
    static final String N2 = "fedcba9876543210fedcba9876543210";

    DataSource ds;
    JdbcAccountStore accounts;
    AdViewStore store;
    long now = 1_790_000_000_000L;

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:ads" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        ds = h2;
        accounts = new JdbcAccountStore(ds);
        store = new AdViewStore(ds);
    }

    AdViewGate gate(AdsProperties.Mode m) {
        return new AdViewGate(m, store, () -> now);
    }

    @Test
    void storeRecordsAndClaimsOnce() {
        assertEquals(AdViewStore.Ssv.RECORDED, store.recordSsv(N1, "A", "gold", "tx1", now));
        assertEquals(AdViewStore.Ssv.AGAIN, store.recordSsv(N1, "A", "gold", "tx1", now + 5), "구글 재시도");
        assertEquals(AdViewStore.Ssv.MISMATCH, store.recordSsv(N1, "B", "gold", "tx1", now));
        assertEquals(AdViewStore.Ssv.MISMATCH, store.recordSsv(N1, "A", "wafers", "tx1", now));
        AdViewStore.Row r = store.find(N1);
        assertEquals(now, r.ssvAt());
        assertEquals("tx1", r.tx());
        assertFalse(store.claim(N1, "B", "gold", now), "다른 계정");
        assertTrue(store.claim(N1, "A", "gold", now + 10));
        assertFalse(store.claim(N1, "A", "gold", now + 11), "두 번 못 씀");
        assertEquals(now + 10, store.find(N1).claimedAt());
        // 지급이 먼저, 콜백이 나중 (log 방식): 짝 맞춤
        assertTrue(store.claim(N2, "A", "free_box", now));
        assertEquals(0, store.find(N2).ssvAt());
        assertEquals(AdViewStore.Ssv.RECORDED, store.recordSsv(N2, "A", "free_box", "x".repeat(100), now + 3));
        assertEquals(now + 3, store.find(N2).ssvAt());
        assertEquals(80, store.find(N2).tx().length(), "거래 id는 80자까지");
    }

    @Test
    void purgeAndDeleteAccount() {
        assertTrue(accounts.createAccount("A", "h", 1));
        assertTrue(accounts.createAccount("B", "h", 1));
        store.recordSsv(N1, "A", "gold", "t", now);
        store.recordSsv(N2, "B", "gold", "t", now - 31L * 86_400_000L);
        assertEquals(1, store.purgeBefore(now - 30L * 86_400_000L));
        assertNull(store.find(N2));
        store.recordSsv(N2, "B", "gold", "t", now);
        assertTrue(accounts.deleteAccount("A", now).existed());
        assertNull(store.find(N1), "계정 삭제가 지운다");
        assertEquals("B", store.find(N2).account());
        assertEquals(AdViewStore.Ssv.DELETED, store.recordSsv(N1, "A", "gold", "t", now), "지운 계정 콜백은 적지 않음");
        assertEquals(0, new JdbcTemplate(ds).queryForObject("SELECT COUNT(*) FROM ad_views WHERE account_id = 'A'",
                Integer.class));
    }

    @Test
    void offAlwaysGrants() {
        AdViewGate g = gate(AdsProperties.Mode.OFF);
        assertNull(g.check("A", "gold", null));
        assertNull(g.check("A", "gold", N1));
        assertTrue(g.claim("A", "gold", N1));
        assertNull(store.find(N1), "적지 않음");
    }

    @Test
    void logGrantsAndRecords() {
        AdViewGate g = gate(AdsProperties.Mode.LOG);
        assertNull(g.check("A", "gold", null), "옛 앱");
        assertTrue(g.claim("A", "gold", null));
        assertNull(g.check("A", "gold", N1), "콜백 아직이어도 지급");
        assertTrue(g.claim("A", "gold", N1));
        assertEquals("AD_USED", g.check("A", "gold", N1));
        assertFalse(g.claim("A", "gold", N1));
        store.recordSsv(N2, "B", "wafers", "t", now);
        assertEquals("AD_UNVERIFIED", g.check("A", "wafers", N2), "남의 nonce");
        assertEquals("AD_UNVERIFIED", g.check("B", "gold", N2), "다른 자리");
        assertNull(g.check("B", "wafers", N2));
    }

    @Test
    void enforceNeedsCallback() {
        AdViewGate g = gate(AdsProperties.Mode.ENFORCE);
        assertEquals("AD_UNVERIFIED", g.check("A", "gold", null));
        assertEquals("AD_PENDING", g.check("A", "gold", N1));
        store.recordSsv(N1, "A", "gold", "t", now);
        assertNull(g.check("A", "gold", N1));
        assertTrue(g.claim("A", "gold", N1));
        assertEquals("AD_USED", g.check("A", "gold", N1));
    }

    @Test
    void propertiesModes() {
        assertEquals(AdsProperties.Mode.LOG, AdsProperties.defaults().mode(), "기본 log");
        assertEquals(AdsProperties.Mode.OFF, new AdsProperties("OFF", "", "u", 30).mode());
        assertThrows(IllegalStateException.class, () -> new AdsProperties("strict", "", "u", 30).mode());
        assertThrows(IllegalStateException.class, () -> new AdsProperties("enforce", " ", "u", 30).check(),
                "enforce에는 광고 단위가 필요");
        AdsProperties p = new AdsProperties("enforce", "ca-app-pub-1/2, ca-app-pub-1/3", "u", 30);
        p.check();
        assertTrue(p.allowsUnit("ca-app-pub-1/3"));
        assertFalse(p.allowsUnit("ca-app-pub-9/9"));
        assertFalse(p.allowsUnit(null));
        assertTrue(AdsProperties.defaults().allowsUnit("anything"), "목록이 비면 모두");
    }

    // ---- 콜백 받는 곳 (§7-2·§7-6) ----

    AdMobSsvController controller(String units) {
        AdMobSsv ssv = new AdMobSsv(id -> id.equals("42") ? AdMobSsvTest.KEY.getPublic() : null);
        return new AdMobSsvController(ssv, store, new AdsProperties("log", units, "u", 30), () -> now);
    }

    static String q(String unit, String custom, String user) {
        return AdMobSsvTest.signedQuery(AdMobSsvTest.KEY, "42", AdMobSsvTest.content(unit, custom, user));
    }

    @Test
    void controllerRecordsValidCallback() {
        ResponseEntity<String> r = controller("").handle(q("u1", "gold." + N1, "ABCD123456"));
        assertEquals(200, r.getStatusCode().value());
        AdViewStore.Row row = store.find(N1);
        assertEquals("ABCD123456", row.account());
        assertEquals("gold", row.kind());
        assertEquals("tx123", row.tx());
        assertEquals(200, controller("").handle(q("u1", "gold." + N1, "ABCD123456")).getStatusCode().value(),
                "다시 와도 200");
    }

    @Test
    void controllerRejectsBadSignatureAndIgnoresOthers() {
        String bad = q("u1", "gold." + N1, "ABCD123456").replace("ABCD123456", "EVIL000000");
        assertEquals(403, controller("").handle(bad).getStatusCode().value());
        assertEquals(403, controller("").handle(null).getStatusCode().value());
        assertNull(store.find(N1));
        assertEquals(200, controller("ca-app-pub-1/2").handle(q("other", "gold." + N1, "ABCD123456"))
                .getStatusCode().value(), "허용하지 않는 단위");
        assertNull(store.find(N1), "적지 않음");
        assertEquals(200, controller("").handle(q("u1", "", "")).getStatusCode().value(), "콘솔 시험 콜백");
        assertEquals(200, controller("").handle(q("u1", "gold.xyz", "ABCD123456")).getStatusCode().value());
        assertEquals(0, new JdbcTemplate(ds).queryForObject("SELECT COUNT(*) FROM ad_views", Integer.class));
        assertEquals(200, controller("ca-app-pub-1/2").handle(q("ca-app-pub-1%2F2", "gold." + N1, "ABCD123456"))
                .getStatusCode().value());
        assertEquals("gold", store.find(N1).kind(), "허용 단위는 디코딩한 값으로 맞춘다");
    }
}
