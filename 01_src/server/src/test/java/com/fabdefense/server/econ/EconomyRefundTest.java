package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.Economy.RefundResult;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.MemoryAccountStore;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/** 구현사항 246 §3~§7: 환불 회수·되돌림 (가짜 영수증 결제로) */
class EconomyRefundTest {
    static final ObjectMapper JSON = JsonMapper.builder().build();
    MemoryAccountStore store;
    long now;
    Economy eco;
    FakeClient c;
    List<Object[]> pushed;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        now = EconomyTest.START_MS;
        EconProperties props = TestEcon.props();
        eco = new Economy(store, TestEcon.DATA, TestEcon.rng(), () -> now,
                new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, EconomyTest.HASH)),
                new FakeReceiptVerifier(props.fakeReceipts()), Runnable::run, props, TestEcon.audit(0, 0));
        pushed = new ArrayList<>();
        eco.onProfilePush((account, msg) -> pushed.add(new Object[] {account, msg}));
        c = new FakeClient();
    }

    Map<String, Object> send(String account, String json) {
        return EconomyTest.send(eco, c, account, json);
    }

    Map<String, Object> buy(String account, String product, int n) {
        Map<String, Object> r = send(account, "{'id':" + n + ",'op':'purchase','product':'" + product
                + "','receipt':'fake:" + product + ":" + n + "'}");
        assertEquals(true, r.get("ok"), String.valueOf(r));
        return r;
    }

    ProfileDoc doc(String account) {
        return ProfileDoc.fromJson(JSON.readTree(store.profiles.get(account).data()));
    }

    /** 저장된 프로필을 고친다 (rev 그대로) */
    void edit(String account, Consumer<ProfileDoc> fn) {
        AccountStore.StoredProfile sp = store.profiles.get(account);
        ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(sp.data()));
        fn.accept(p);
        store.profiles.put(account, new AccountStore.StoredProfile(sp.rev(), JSON.writeValueAsString(p.toMap())));
    }

    @Test
    void diamondsRevokedOnceWithMailPushAndCount() {
        buy("A", "diamonds_s", 1);
        long before = doc("A").diamonds;
        long rev = store.profiles.get("A").rev();
        assertNotNull(store.purchase("fake:diamonds_s:1").items(), "지급 항목을 저장한다");

        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:diamonds_s:1", "apple_refund"));
        assertEquals(before - 120, doc("A").diamonds);
        assertEquals(rev + 1, store.profiles.get("A").rev());
        AccountStore.StoredPurchase row = store.purchase("fake:diamonds_s:1");
        assertEquals(now, row.revokedAt());
        assertEquals("apple_refund", row.revokeReason());
        assertEquals(1, store.refundCount("A"));
        assertEquals(0, store.flagCount("A"), "판 보상 보류 표시는 올리지 않는다 (246 §2-2)");
        assertEquals(1, store.mails.size());
        assertTrue(store.mails.get(0).title().contains("환불된 구매 회수"));
        assertEquals(1, pushed.size());
        assertEquals("A", pushed.get(0)[0]);
        assertEquals(rev + 1, ((Map<?, ?>) pushed.get(0)[1]).get("rev"));

        assertEquals(RefundResult.ALREADY, eco.revokePurchase("fake:diamonds_s:1", "apple_refund"), "같은 알림 다시");
        assertEquals(before - 120, doc("A").diamonds);
        assertEquals(1, store.refundCount("A"));
        assertEquals(1, store.mails.size());
        assertEquals(RefundResult.UNKNOWN, eco.revokePurchase("apple:nope", "apple_refund"));
    }

    @Test
    void negativeBalanceBlocksThatCurrencyOnly() {
        buy("A", "diamonds_xxl", 1);
        edit("A", p -> p.diamonds = 100); // 대부분 썼다
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:diamonds_xxl:1", "google_voided"));
        assertEquals(100 - 7800, doc("A").diamonds, "0 아래로 뺀다");
        Map<String, Object> r = send("A", "{'id':5,'op':'box_open','box':'normal','n':1}");
        assertEquals("DENIED", r.get("code"));
        assertEquals(-7700L, EconomyTest.data(r).get("diamonds"));
        // 판 보상처럼 들어오는 재화는 빚 위에 더해진다
        edit("A", p -> p.diamonds += 7800);
        assertEquals(true, send("A", "{'id':6,'op':'box_open','box':'normal','n':1}").get("ok"));
    }

    @Test
    void negativeCoresDoNotBlockUpgradeWithoutCoreCost() {
        eco.profile("A");
        edit("A", p -> {
            p.cores = -5;
            p.gold = 1_000_000;
            p.cards.put("silicon", 1000L);
        });
        assertEquals(true, send("A", "{'id':1,'op':'unit_upgrade','unit':'silicon'}").get("ok"), "코어 비용 0");
        edit("A", p -> p.gold = -1);
        assertEquals("DENIED", send("A", "{'id':2,'op':'unit_upgrade','unit':'silicon'}").get("code"), "골드 음수");
    }

    @Test
    void starterPackTakesRecordedShardsAndStaysBought() {
        buy("A", "starter_pack", 1);
        JsonNode items = JSON.readTree(store.purchase("fake:starter_pack:1").items());
        String facility = null;
        for (JsonNode it : items) {
            if (it.path("kind").asString("").equals("relic_shards")) {
                facility = it.path("facility_id").asString();
            }
        }
        assertNotNull(facility);
        ProfileDoc p0 = doc("A");
        final String f = facility;
        edit("A", p -> p.facilityShards.put(f, 3L)); // 조각을 썼다
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:starter_pack:1", "admin"));
        ProfileDoc p = doc("A");
        assertEquals(p0.diamonds - 300, p.diamonds);
        assertEquals(p0.gold - 3000, p.gold);
        assertEquals(3 - 10, p.shardCount(facility));
        assertTrue(p.starterPackBought, "다시 살 수 없다");
        assertFalse(MetaRules.canBuy(p, TestEcon.DATA, "starter_pack", now / 1000));

        assertEquals(RefundResult.RESTORED, eco.restorePurchase("fake:starter_pack:1"));
        p = doc("A");
        assertEquals(p0.diamonds, p.diamonds);
        assertEquals(p0.gold, p.gold);
        assertEquals(3, p.shardCount(facility));
        assertNull(store.purchase("fake:starter_pack:1").revokedAt());
        assertEquals(0, store.refundCount("A"));
        assertEquals(2, store.mails.size(), "회수·되돌림 우편");
        assertEquals(RefundResult.NOT_REVOKED, eco.restorePurchase("fake:starter_pack:1"));
        assertEquals(RefundResult.UNKNOWN, eco.restorePurchase("fake:nope"));
    }

    @Test
    void adFreeRevokedCanBeBoughtAgain() {
        buy("A", "ad_free", 1);
        ProfileDoc p0 = doc("A");
        assertTrue(p0.adFree);
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:ad_free:1", "apple_refund"));
        ProfileDoc p = doc("A");
        assertFalse(p.adFree);
        assertEquals(p0.diamonds - 300, p.diamonds);
        assertTrue(MetaRules.canBuy(p, TestEcon.DATA, "ad_free", now / 1000));
        assertEquals(RefundResult.RESTORED, eco.restorePurchase("fake:ad_free:1"));
        assertTrue(doc("A").adFree);
        assertEquals(p0.diamonds, doc("A").diamonds);
    }

    @Test
    void passPremiumSameSeasonTakesClaimedFixedRewards() {
        buy("A", "pass_premium", 1);
        edit("A", p -> p.claimedPremium = new ArrayList<>(List.of(1L, 3L, 5L))); // 50 다이아, 1000 골드, 상자
        ProfileDoc p0 = doc("A");
        assertTrue(p0.passPremium);
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:pass_premium:1", "apple_refund"));
        ProfileDoc p = doc("A");
        assertFalse(p.passPremium);
        assertEquals(p0.diamonds - 50, p.diamonds);
        assertEquals(p0.gold - 1000, p.gold);
        assertEquals(List.of(1L, 3L, 5L), p.claimedPremium, "받은 단계는 그대로 (두 번 못 받음)");
        JsonNode detail = JSON.readTree(store.purchase("fake:pass_premium:1").revokeDetail());
        assertEquals("box", detail.path("skipped").get(0).asString());

        assertEquals(RefundResult.RESTORED, eco.restorePurchase("fake:pass_premium:1"));
        p = doc("A");
        assertTrue(p.passPremium);
        assertEquals(p0.diamonds, p.diamonds);
        assertEquals(p0.gold, p.gold);
    }

    @Test
    void passPremiumPastSeasonOnlyMarks() {
        buy("A", "pass_premium", 1);
        now += 31L * 86_400_000L;
        eco.profile("A"); // 새 시즌으로
        ProfileDoc p0 = doc("A");
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:pass_premium:1", "google_voided"));
        ProfileDoc p = doc("A");
        assertEquals(p0.diamonds, p.diamonds);
        assertEquals(p0.gold, p.gold);
        assertTrue(JSON.readTree(store.purchase("fake:pass_premium:1").revokeDetail()).path("season_over").asBoolean());
        assertEquals(1, store.refundCount("A"));
    }

    @Test
    void oldRowWithoutItemsUsesFixedDefinition() {
        eco.profile("A");
        ProfileDoc p0 = doc("A");
        assertTrue(store.addPurchase("apple:old", "A", "starter_pack", now - 1000));
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("apple:old", "apple_refund"));
        ProfileDoc p = doc("A");
        assertEquals(p0.diamonds - 300, p.diamonds);
        assertEquals(p0.gold - 3000, p.gold);
        assertEquals(p0.facilityShards, p.facilityShards, "무작위 조각은 빼지 않는다");
        JsonNode detail = JSON.readTree(store.purchase("apple:old").revokeDetail());
        assertTrue(detail.path("from_definition").asBoolean());
        assertEquals("relic_shards", detail.path("skipped").get(0).asString());
    }

    @Test
    void deletedAccountPurchaseOnlyMarked() {
        buy("A", "diamonds_s", 1);
        store.accounts.put("A", "h");
        eco.deleteAccount("A");
        assertEquals(AccountStore.DELETED_ACCOUNT, store.purchase("fake:diamonds_s:1").account());
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:diamonds_s:1", "apple_refund"));
        assertNotNull(store.purchase("fake:diamonds_s:1").revokedAt());
        assertEquals(RefundResult.ALREADY, eco.revokePurchase("fake:diamonds_s:1", "apple_refund"));
        assertEquals(0, store.mails.size());
        assertTrue(pushed.isEmpty());
        assertNull(store.profiles.get("A"));
    }

    @Test
    void repeatedRefundsCountButNoBan() {
        for (int i = 1; i <= 4; i++) {
            buy("A", "diamonds_s", i);
            assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:diamonds_s:" + i, "google_voided"));
        }
        assertEquals(4, store.refundCount("A"));
        assertEquals(0, store.flagCount("A"));
        assertEquals(true, buy("A", "diamonds_s", 9).get("ok"), "막지 않는다");
    }
}
