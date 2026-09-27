package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.ws.WsConfig;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;

/** 앞머리로 검증기 고르기·상품표·운영 가짜 금지 (215 §6-1, §6-6) */
class StoreReceiptVerifierTest {
    static final StoreCatalog CATALOG = StoreCatalog.load(Path.of("../client/data"));

    /** 받은 영수증을 적어 두고 정해진 답 */
    static final class Recording implements ReceiptVerifier {
        final List<String> seen = new ArrayList<>();
        final Verdict answer;

        Recording(Verdict answer) {
            this.answer = answer;
        }

        @Override
        public Verdict verify(String product, String receipt) {
            seen.add(product + " " + receipt);
            return answer;
        }
    }

    @Test
    void dispatchesByPrefix() {
        Recording fake = new Recording(ReceiptVerifier.Verdict.ok("f"));
        Recording apple = new Recording(ReceiptVerifier.Verdict.ok("a"));
        Recording google = new Recording(ReceiptVerifier.Verdict.UNAVAILABLE);
        StoreReceiptVerifier v = new StoreReceiptVerifier(fake, apple, google, CATALOG);
        assertEquals("f", v.verify("diamonds_s", "fake:diamonds_s:1").txKey());
        // 최종 리뷰 M4: 가짜 영수증은 거래 키 열(200자)에 들어가는 길이만
        FakeReceiptVerifier real = new FakeReceiptVerifier(true);
        assertEquals(ReceiptVerifier.Status.OK, real.verify("diamonds_s", "fake:diamonds_s:" + "x".repeat(184)).status());
        assertEquals(ReceiptVerifier.Verdict.INVALID, real.verify("diamonds_s", "fake:diamonds_s:" + "x".repeat(185)));
        assertEquals("a", v.verify("ad_free", "apple:jws").txKey());
        assertEquals(ReceiptVerifier.Verdict.UNAVAILABLE, v.verify("pass_premium", "google:tok"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "amazon:x"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", ""));
        // 상품표에 없는 상품은 아무 검증기에도 가지 않는다
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("free_money", "apple:jws"));
        assertEquals(List.of("diamonds_s fake:diamonds_s:1"), fake.seen);
        assertEquals(List.of("ad_free apple:jws"), apple.seen);
        assertEquals(List.of("pass_premium google:tok"), google.seen);
    }

    @Test
    void catalogMatchesMetaProducts() {
        // 스토어 상품표 = meta.json 상품 (215 §2): 같은 id, 번들 앞머리
        List<String> meta = new ArrayList<>();
        TestEcon.DATA.meta().get("products").forEach(p -> meta.add(p.get("id").asString()));
        for (String id : meta) {
            StoreCatalog.Entry e = CATALOG.entry(id);
            assertNotNull(e, id);
            assertEquals("com.factoryjam.fabfabdefense." + id, e.storeId());
        }
        assertEquals(meta.size(), meta.stream().filter(id -> CATALOG.entry(id) != null).count());
        assertEquals("com.factoryjam.fabfabdefense", CATALOG.bundleId());
        assertEquals("Non-Consumable", CATALOG.entry("ad_free").appleType());
        assertFalse(CATALOG.entry("ad_free").consumable());
        // 패스는 애플에서도 소모성으로 등록했다 (시즌 권리는 서버 계정, 215 §2-3)
        assertEquals("Consumable", CATALOG.entry("pass_premium").appleType());
        assertTrue(CATALOG.entry("pass_premium").consumable());
        for (String id : meta) {
            assertEquals(1, CATALOG.entries(id).size(), "지금은 게임 상품마다 스토어 상품 하나 " + id);
        }
        assertEquals("Consumable", CATALOG.entry("diamonds_xxl").appleType());
    }

    /** 215 §2-1: 한 게임 상품에 스토어 상품 여럿 — 맨 앞을 팔고, 스토어 id가 겹치면 안 된다 */
    @Test
    void severalStoreIdsPerProduct() {
        StoreCatalog c = new StoreCatalog("b", List.of(new StoreCatalog.Entry("pass_premium", "b.pass_premium2", "non_renewing"),
                new StoreCatalog.Entry("pass_premium", "b.pass_premium", "consumable")));
        assertEquals("b.pass_premium2", c.storeId("pass_premium"));
        assertEquals(2, c.entries("pass_premium").size());
        assertEquals(List.of(), c.entries("nope"));
        assertThrows(IllegalStateException.class, () -> new StoreCatalog("b",
                List.of(new StoreCatalog.Entry("a", "b.x", "consumable"), new StoreCatalog.Entry("c", "b.x", "consumable"))));
    }

    @Test
    void prodRefusesFakeReceipts() {
        assertThrows(IllegalStateException.class, () -> WsConfig.checkFakeReceipts(true, true));
        assertDoesNotThrow(() -> WsConfig.checkFakeReceipts(true, false));
        assertDoesNotThrow(() -> WsConfig.checkFakeReceipts(false, true));
    }
}
