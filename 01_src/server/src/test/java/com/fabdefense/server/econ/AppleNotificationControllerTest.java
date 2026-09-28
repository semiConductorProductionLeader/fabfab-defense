package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.MemoryAccountStore;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;
import tools.jackson.databind.json.JsonMapper;

/** 구현사항 246 §8: 앱스토어 서버 알림 V2 — 시험 사슬(src/test/resources/iap)로 서명한 알림 */
class AppleNotificationControllerTest {
    static final String BUNDLE = AppleReceiptVerifierTest.BUNDLE;
    static final String TID = "2000000123456789";

    MemoryAccountStore store;
    Economy eco;
    AppleNotificationController ctl;
    long now = 1_790_000_000_000L;

    @BeforeEach
    void setUp() throws Exception {
        store = new MemoryAccountStore();
        eco = TestEcon.economy(store, () -> now);
        ctl = new AppleNotificationController(new AppleReceiptVerifier(AppleReceiptVerifierTest.cert("root.der"), BUNDLE,
                List.of("Production", "Sandbox"), AppleReceiptVerifierTest.CATALOG), eco);
    }

    static String sign(Map<String, Object> payload) throws Exception {
        return AppleReceiptVerifierTest.good(payload).substring(AppleReceiptVerifier.PREFIX.length());
    }

    static Map<String, Object> tx(String tid, String otid) {
        Map<String, Object> m = AppleReceiptVerifierTest.payload("diamonds_s", "Consumable");
        m.put("transactionId", tid);
        m.put("originalTransactionId", otid);
        return m;
    }

    static Map<String, Object> notification(String type, String env, String bundle, String signedTx) {
        Map<String, Object> data = new HashMap<>();
        data.put("bundleId", bundle);
        data.put("environment", env);
        if (signedTx != null) {
            data.put("signedTransactionInfo", signedTx);
        }
        Map<String, Object> n = new HashMap<>();
        n.put("notificationType", type);
        n.put("notificationUUID", UUID.randomUUID().toString());
        n.put("version", "2.0");
        n.put("signedDate", System.currentTimeMillis());
        n.put("data", data);
        return n;
    }

    ResponseEntity<Map<String, Object>> post(String signedPayload) {
        MockHttpServletRequest r = new MockHttpServletRequest("POST", AppleNotificationController.PATH);
        r.setContent(JsonMapper.builder().build().writeValueAsBytes(Map.of("signedPayload", signedPayload)));
        return ctl.receive(r);
    }

    ResponseEntity<Map<String, Object>> post(String type, Map<String, Object> tx) throws Exception {
        return post(sign(notification(type, "Sandbox", BUNDLE, tx == null ? null : sign(tx))));
    }

    /** 스토어 확인 뒤 지급된 것처럼 거래 줄 (애플 소모성 키 = transactionId) */
    void bought(String account, String key) {
        eco.profile(account);
        var sp = store.profiles.get(account);
        assertTrue(store.putProfileWithPurchase(account, sp.rev() + 1, sp.data(), now, key, "diamonds_s",
                "[{\"kind\":\"diamonds\",\"amount\":120}]"));
    }

    long diamonds(String account) {
        return ProfileDoc.fromJson(JsonMapper.builder().build().readTree(store.profiles.get(account).data())).diamonds;
    }

    @Test
    void refundRevokesOnceAndReversalRestores() throws Exception {
        bought("A", "apple:" + TID);
        long d0 = diamonds("A");
        var r = post("REFUND", tx(TID, TID));
        assertEquals(200, r.getStatusCode().value());
        assertEquals("REVOKED", r.getBody().get("result"));
        assertEquals(d0 - 120, diamonds("A"));
        assertEquals("apple_refund", store.purchase("apple:" + TID).revokeReason());

        r = post("REFUND", tx(TID, TID));
        assertEquals(200, r.getStatusCode().value(), "애플이 다시 보내도");
        assertEquals("ALREADY", r.getBody().get("result"));
        assertEquals(d0 - 120, diamonds("A"));

        r = post("REFUND_REVERSED", tx(TID, TID));
        assertEquals("RESTORED", r.getBody().get("result"));
        assertEquals(d0, diamonds("A"));
        assertNull(store.purchase("apple:" + TID).revokedAt());
    }

    @Test
    void revokeFindsNonConsumableByOriginalId() throws Exception {
        bought("A", "apple:1000");
        var r = post("REVOKE", tx("1005", "1000"));
        assertEquals("REVOKED", r.getBody().get("result"));
        assertEquals("apple_revoke", store.purchase("apple:1000").revokeReason());
    }

    @Test
    void unknownTransactionIsOk() throws Exception {
        var r = post("REFUND", tx("999", "999"));
        assertEquals(200, r.getStatusCode().value());
        assertEquals("UNKNOWN", r.getBody().get("result"));
    }

    @Test
    void testAndOtherTypesAreLoggedOnly() throws Exception {
        bought("A", "apple:" + TID);
        for (String t : new String[] {"TEST", "CONSUMPTION_REQUEST", "REFUND_DECLINED", "DID_RENEW"}) {
            var r = post(t, t.equals("TEST") ? null : tx(TID, TID));
            assertEquals(200, r.getStatusCode().value(), t);
            assertEquals("IGNORED", r.getBody().get("result"));
        }
        assertNull(store.purchase("apple:" + TID).revokedAt());
    }

    @Test
    void refusesBadSignatureBundleAndEnvironment() throws Exception {
        bought("A", "apple:" + TID);
        String signedTx = sign(tx(TID, TID));
        // 다른 뿌리로 서명
        String forged = AppleReceiptVerifierTest.jws(notification("REFUND", "Sandbox", BUNDLE, signedTx), "otherleaf.key.der",
                "otherleaf.der", "otherinter.der", "root.der").substring(6);
        assertEquals(400, post(forged).getStatusCode().value());
        assertEquals(400, post("not-a-jws").getStatusCode().value());
        assertEquals(400, post(sign(notification("REFUND", "Sandbox", "com.other.app", signedTx))).getStatusCode().value());
        assertEquals(400, post(sign(notification("REFUND", "Xcode", BUNDLE, signedTx))).getStatusCode().value());
        // 알림은 맞지만 안의 거래 서명이 틀림
        String forgedTx = AppleReceiptVerifierTest.jws(tx(TID, TID), "otherleaf.key.der", "leaf.der", "inter.der", "root.der")
                .substring(6);
        assertEquals(400, post(sign(notification("REFUND", "Sandbox", BUNDLE, forgedTx))).getStatusCode().value());
        assertEquals(400, post(sign(notification("REFUND", "Sandbox", BUNDLE, null))).getStatusCode().value());
        MockHttpServletRequest raw = new MockHttpServletRequest("POST", AppleNotificationController.PATH);
        raw.setContent("{}".getBytes());
        assertEquals(400, ctl.receive(raw).getStatusCode().value());
        raw = new MockHttpServletRequest("POST", AppleNotificationController.PATH);
        raw.setContent(new byte[AppleNotificationController.MAX_BODY_BYTES + 1]);
        assertEquals(413, ctl.receive(raw).getStatusCode().value());
        assertNull(store.purchase("apple:" + TID).revokedAt(), "거부된 알림은 회수하지 않는다");
    }

    @Test
    void storeErrorIs500SoAppleRetries() throws Exception {
        MemoryAccountStore broken = new MemoryAccountStore() {
            @Override
            public synchronized AccountStore.StoredPurchase purchase(String txKey) {
                throw new IllegalStateException("db down");
            }
        };
        ctl = new AppleNotificationController(new AppleReceiptVerifier(AppleReceiptVerifierTest.cert("root.der"), BUNDLE,
                List.of("Sandbox"), AppleReceiptVerifierTest.CATALOG), TestEcon.economy(broken, () -> now));
        assertEquals(500, post("REFUND", tx(TID, TID)).getStatusCode().value());
    }
}
