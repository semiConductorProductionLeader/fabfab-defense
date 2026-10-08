package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.Economy.PurchaseEvent;
import com.fabdefense.server.econ.Economy.RefundEvent;
import com.fabdefense.server.econ.Economy.RefundResult;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.MemoryAccountStore;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 구현사항 315 §4-1·§4-2: 결제·환불 갈고리 — 성공한 새 결제마다 한 번, 중복·실패는 없음, 듣는 쪽 예외는 삼킨다 */
class EconomyOpsHookTest {
    MemoryAccountStore store;
    long now;
    Economy eco;
    FakeClient c;
    final List<PurchaseEvent> purchases = new ArrayList<>();
    final List<RefundEvent> refunds = new ArrayList<>();
    ReceiptVerifier receipts;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        now = EconomyTest.START_MS;
        c = new FakeClient();
        receipts = (product, receipt) -> {
            if (receipt.startsWith("bad")) {
                return new ReceiptVerifier.Verdict(ReceiptVerifier.Status.INVALID, null);
            }
            if (receipt.startsWith("g")) {
                return ReceiptVerifier.Verdict.ok("google:" + receipt, receipt.startsWith("gt") ? "google_test" : "google");
            }
            return ReceiptVerifier.Verdict.ok("apple:" + receipt, receipt.startsWith("s") ? "sandbox" : "production");
        };
        eco = economy();
    }

    Economy economy() {
        EconProperties props = TestEcon.props();
        Economy e = new Economy(store, TestEcon.DATA, TestEcon.rng(), () -> now,
                new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, EconomyTest.HASH)),
                receipts, Runnable::run, props, TestEcon.audit(0, 0));
        e.onPurchase(purchases::add);
        e.onRefund(refunds::add);
        return e;
    }

    Map<String, Object> buy(String account, String product, int id, String receipt) {
        return EconomyTest.send(eco, c, account, "{'id':" + id + ",'op':'purchase','product':'" + product
                + "','receipt':'" + receipt + "'}");
    }

    @Test
    void purchaseEventOncePerNewPurchase() {
        assertEquals(true, buy("Ab3kZZZZ", "diamonds_m", 1, "p1").get("ok"));
        assertEquals(List.of(new PurchaseEvent("Ab3kZZZZ", "diamonds_m", "production", "apple:p1")), purchases);
        // 같은 영수증 다시 (중복) → 성공으로 답하지만 알리지 않는다
        assertEquals(true, buy("Ab3kZZZZ", "diamonds_m", 2, "p1").get("ok"));
        assertEquals(1, purchases.size(), "중복은 알리지 않는다");
        // 틀린 영수증 → 없음
        assertEquals(false, buy("Ab3kZZZZ", "diamonds_m", 3, "bad1").get("ok"));
        assertEquals(1, purchases.size());
        // 구글·샌드박스·구글 테스트도 Economy는 알린다 (가르는 건 OpsConfig — 315 §4-1)
        assertEquals(true, buy("Zq9fXXXX", "diamonds_s", 4, "g1").get("ok"));
        assertEquals(true, buy("Zq9fXXXX", "diamonds_s", 5, "s1").get("ok"));
        assertEquals(true, buy("Zq9fXXXX", "diamonds_s", 6, "gt1").get("ok"));
        assertEquals(List.of("google", "sandbox", "google_test"),
                purchases.subList(1, 4).stream().map(PurchaseEvent::env).toList());
        assertEquals("google:g1", purchases.get(1).txKey());
        assertTrue(refunds.isEmpty());
    }

    @Test
    void refundEventsForRevokeRestoreAndDeletedAccount() {
        assertEquals(true, buy("Ab3kZZZZ", "diamonds_m", 1, "p1").get("ok"));
        assertEquals(true, buy("Ab3kZZZZ", "diamonds_s", 2, "g2").get("ok"));
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("apple:p1", "apple_refund"));
        assertEquals(List.of(new RefundEvent("Ab3kZZZZ", "diamonds_m", "apple_refund", "apple:p1", false, false)),
                refunds);
        assertEquals(RefundResult.ALREADY, eco.revokePurchase("apple:p1", "apple_refund"));
        assertEquals(RefundResult.UNKNOWN, eco.revokePurchase("apple:nope", "apple_refund"));
        assertEquals(1, refunds.size(), "이미 회수·없는 거래는 알리지 않는다");
        assertEquals(RefundResult.RESTORED, eco.restorePurchase("apple:p1"));
        assertEquals(new RefundEvent("Ab3kZZZZ", "diamonds_m", null, "apple:p1", false, true), refunds.get(1));
        // 지운 계정의 결제: 표시만 하고 "지운 계정"으로 알린다
        store.accounts.put("Ab3kZZZZ", "h");
        eco.deleteAccount("Ab3kZZZZ");
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("google:g2", "google_voided"));
        RefundEvent deleted = refunds.get(2);
        assertEquals("diamonds_s", deleted.product());
        assertEquals("google_voided", deleted.reason());
        assertEquals("google:g2", deleted.txKey());
        assertTrue(deleted.deleted());
        assertFalse(deleted.restored());
        assertEquals(3, refunds.size());
        assertEquals(2, purchases.size());
    }

    @Test
    void listenerFailureDoesNotChangeResults() {
        eco.onPurchase(e -> {
            throw new IllegalStateException("slack down");
        });
        eco.onRefund(e -> {
            throw new IllegalStateException("slack down");
        });
        Map<String, Object> r = buy("Ab3kZZZZ", "diamonds_m", 1, "p1");
        assertEquals(true, r.get("ok"), String.valueOf(r));
        assertEquals("production", store.purchase("apple:p1").env());
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("apple:p1", "apple_refund"));
        assertEquals(RefundResult.RESTORED, eco.restorePurchase("apple:p1"));
        assertNull(store.purchase("apple:p1").revokedAt());
        // 듣는 쪽을 떼면 조용하다
        eco.onPurchase(null);
        eco.onRefund(null);
        assertEquals(true, buy("Ab3kZZZZ", "diamonds_s", 2, "p2").get("ok"));
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("apple:p2", "apple_refund"));
    }
}
