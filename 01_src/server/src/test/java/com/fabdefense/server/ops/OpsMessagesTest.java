package com.fabdefense.server.ops;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.MetaData;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;

/** 315 §4: 고정 입력 → 정확한 한국어 글 (실제 meta.json 기준가) */
class OpsMessagesTest {
    static final MetaData DATA = MetaData.load(Path.of("../client/data"));

    @Test
    void purchaseLines() {
        assertEquals("💳 결제 diamonds_m (구글) $4.99 / ₩5,900 · 계정 Ab3k…",
                OpsMessages.purchase("Ab3kZZZZ", "diamonds_m", "google", "google:abcdef", DATA));
        assertEquals("💳 결제 pass_premium (애플) $7.99 / ₩9,900 · 계정 Zq9f…",
                OpsMessages.purchase("Zq9fXXXX", "pass_premium", "production", "apple:12345", DATA));
        assertEquals("💳 결제 diamonds_s (구글) $0.99 / ₩1,200 · 계정 Ab3k… · google_promo",
                OpsMessages.purchase("Ab3kZZZZ", "diamonds_s", "google_promo", "google:x", DATA));
        // 기준가가 없는 상품·모르는 스토어·짧은 계정
        assertEquals("💳 결제 unknown_product (shop) · 계정 AB",
                OpsMessages.purchase("AB", "unknown_product", "production", "shop:1", DATA));
        assertEquals("💳 결제 ad_free (?) $4.99 / ₩5,900 · 계정 ?",
                OpsMessages.purchase("", "ad_free", null, null, DATA));
        assertNull(OpsMessages.listPrice(DATA, "nope"));
        assertNull(OpsMessages.listPrice(null, "diamonds_s"));
    }

    @Test
    void testEnvs() {
        assertTrue(OpsMessages.testEnv("sandbox"));
        assertTrue(OpsMessages.testEnv("google_test"));
        assertTrue(OpsMessages.testEnv("fake"));
        assertFalse(OpsMessages.testEnv("production"));
        assertFalse(OpsMessages.testEnv("google"));
        assertFalse(OpsMessages.testEnv("google_promo"));
        assertFalse(OpsMessages.testEnv(null), "옛 줄(env 없음)은 실제 결제로");
    }

    @Test
    void refundLines() {
        assertEquals("↩️ 환불 회수 diamonds_m (구글, google_voided) · 계정 Ab3k…",
                OpsMessages.refund("Ab3kZZZZ", "diamonds_m", "google_voided", "google:abc", false, false));
        assertEquals("↩️ 환불 회수 ad_free (애플, apple_refund) · 지운 계정",
                OpsMessages.refund("-deleted-", "ad_free", "apple_refund", "apple:1", true, false));
        assertEquals("↩️ 환불 회수 diamonds_s (가짜) · 계정 A",
                OpsMessages.refund("A", "diamonds_s", "", "fake:diamonds_s:1", false, false));
        assertEquals("🔁 환불 되돌림 diamonds_m (애플) · 계정 Ab3k…",
                OpsMessages.refund("Ab3kZZZZ", "diamonds_m", null, "apple:1", false, true));
    }

    @Test
    void digestFull() {
        Map<String, Long> starts = new LinkedHashMap<>();
        starts.put("solo", 78L);
        starts.put("random", 50L);
        starts.put("friend", 10L);
        starts.put("tutorial", 2L);
        Map<String, Long> by = new LinkedHashMap<>();
        by.put("diamonds_m", 2L);
        by.put("pass_premium", 1L);
        OpsMessages.DigestReport r = new OpsMessages.DigestReport(LocalDate.of(2026, 10, 8), 12, 85, 1, starts, 50, 20,
                70, 35, 3, 1797, 21700, by, 0, 2, 45, false, 3, "n1", (3 * 24 + 4) * 3_600_000L + 5 * 60_000L,
                "PostgreSQL 17.2");
        assertEquals("""
                ☀️ 아침 요약 2026-10-08 (목) KST
                계정: 새 12 · 활성 85 · 삭제 1
                판: 시작 140 (협동 60 · 혼자 78 · 튜토리얼 2) · 끝 120 — 협동 50 (승 20, 40%) · 혼자 70 (승 35, 50%)
                결제: 3건 $17.97 / ₩21,700 (diamonds_m 2, pass_premium 1) · 환불 회수 0 · 테스트 2
                광고: 보상 45 · 평가 요청 3
                서버: n1 · 가동 3일 4시간 · PostgreSQL 17.2""", OpsMessages.digest(r));
    }

    @Test
    void digestEmptyDay() {
        OpsMessages.DigestReport r = new OpsMessages.DigestReport(LocalDate.of(2026, 10, 11), 0, 0, 0, Map.of(), 0, 0,
                0, 0, 0, 0, 0, Map.of(), 0, 0, 0, true, 0, "단일", 7 * 60_000L, "H2 2.3.232");
        assertEquals("""
                ☀️ 아침 요약 2026-10-11 (일) KST
                계정: 새 0 · 활성 0 · 삭제 0
                판: 시작 0 (협동 0 · 혼자 0) · 끝 0 — 협동 0 (-) · 혼자 0 (-)
                결제: 0건 · 환불 회수 0 · 테스트 0
                광고: 보상 - (off) · 평가 요청 0
                서버: 단일 · 가동 7분 · H2 2.3.232""", OpsMessages.digest(r));
    }

    @Test
    void helpers() {
        assertEquals("$0.99", OpsMessages.money(99, -1));
        assertEquals("₩1,200", OpsMessages.money(-1, 1200));
        assertEquals("$10.00 / ₩0", OpsMessages.money(1000, 0));
        assertEquals("59분", OpsMessages.uptime(59 * 60_000L + 59_000));
        assertEquals("1시간 0분", OpsMessages.uptime(3_600_000L));
        assertEquals("23시간 59분", OpsMessages.uptime(24 * 3_600_000L - 1));
        assertEquals("1일 0시간", OpsMessages.uptime(24 * 3_600_000L));
        assertEquals("3 (승 1, 33%)", OpsMessages.finished(3, 1));
        assertEquals("3 (승 2, 67%)", OpsMessages.finished(3, 2));
        assertEquals("Ab3k…", OpsMessages.shortId("Ab3kZ"));
        assertEquals("Ab3k", OpsMessages.shortId("Ab3k"));
        assertEquals("?", OpsMessages.shortId(null));
        assertEquals("?", OpsMessages.storeName(null));
        assertEquals("?", OpsMessages.storeName(":x"));
    }
}
