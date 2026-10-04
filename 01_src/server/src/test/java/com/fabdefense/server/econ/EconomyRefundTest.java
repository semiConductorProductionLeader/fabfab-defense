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

    /** 293 §3: unit_upgrade cores = 모자란 전설 카드를 코어로 채운다. 없으면(옛 앱) 카드만. 코어가 음수여도 카드로 올리는 건 막지 않는다 */
    @Test
    void legendUpgradeWithCardsOrCoreFill() {
        eco.profile("A");
        edit("A", p -> {
            p.cores = -5;
            p.gold = 1_000_000;
            p.cards.put("gaming_pc", 1L);
        });
        assertEquals(true, send("A", "{'id':1,'op':'unit_upgrade','unit':'gaming_pc'}").get("ok"), "전설 카드 1장으로 Lv2");
        assertEquals("DENIED", send("A", "{'id':2,'op':'unit_upgrade','unit':'gaming_pc'}").get("code"), "카드 없음");
        assertEquals("DENIED", send("A", "{'id':3,'op':'unit_upgrade','unit':'gaming_pc','cores':true}").get("code"),
                "코어 음수");
        edit("A", p -> p.cores = 2);
        assertEquals(true, send("A", "{'id':4,'op':'unit_upgrade','unit':'gaming_pc','cores':true}").get("ok"),
                "Lv2→3: 카드 2장 모자람 → 코어 2");
        assertEquals(List.of(3L, 0L), List.of(doc("A").unitLevel("gaming_pc"), doc("A").cores));
    }

    @Test
    void legendFillDeniedWhenSeenCoreCostDiffers() {
        eco.profile("A");
        edit("A", p -> {
            p.cores = 100;
            p.gold = 1_000_000;
            p.unitLevels.put("gaming_pc", 2L);
        });
        // Lv2→3: 카드 3장 모두 모자람 → 코어 2 (293 §2). 본 값이 다르면 PRICE_CHANGED, 아무것도 안 바뀜
        Map<String, Object> r = send("A", "{'id':1,'op':'unit_upgrade','unit':'gaming_pc','cores':true,'cost':1}");
        assertEquals(List.of(false, "PRICE_CHANGED"), List.of(r.get("ok"), r.get("code")));
        assertEquals(List.of(2L, 100L), List.of(doc("A").unitLevel("gaming_pc"), doc("A").cores));
        assertEquals(true, send("A", "{'id':2,'op':'unit_upgrade','unit':'gaming_pc','cores':true,'cost':2}").get("ok"));
        // 두 번 누름: 첫 요청으로 값이 올랐으니 같은 값(2)을 본 두 번째 요청은 막힌다
        assertEquals("PRICE_CHANGED",
                send("A", "{'id':3,'op':'unit_upgrade','unit':'gaming_pc','cores':true,'cost':2}").get("code"));
        assertEquals(List.of(3L, 98L), List.of(doc("A").unitLevel("gaming_pc"), doc("A").cores));
        // 옛 앱 (cost 없음)은 그대로 서버 값으로
        assertEquals(true, send("A", "{'id':4,'op':'unit_upgrade','unit':'gaming_pc','cores':true}").get("ok"));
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
        // 50 다이아, 1000 골드, 희귀 상자(180 다이아어치), 카드 등급 2 ×2 (30 × 2), 이모트(겹치면 100 다이아)
        edit("A", p -> p.claimedPremium = new ArrayList<>(List.of(1L, 3L, 5L, 2L, 15L)));
        ProfileDoc p0 = doc("A");
        assertTrue(p0.passPremium);
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:pass_premium:1", "apple_refund"));
        ProfileDoc p = doc("A");
        assertFalse(p.passPremium);
        // 289 §6: 카드·상자·이모트도 다이아어치로 뺀다 (음수 가능)
        assertEquals(p0.diamonds - 50 - 180 - 60 - 100, p.diamonds);
        assertEquals(p0.gold - 1000, p.gold);
        assertEquals(List.of(1L, 3L, 5L, 2L, 15L), p.claimedPremium, "받은 단계는 그대로 (두 번 못 받음)");
        JsonNode detail = JSON.readTree(store.purchase("fake:pass_premium:1").revokeDetail());
        assertTrue(detail.path("skipped").isMissingNode(), detail.toString());
        assertEquals("box", detail.path("items").get(2).path("for").asString());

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

    /** 289 §6: 시즌이 지나도 그 시즌에 받은 프리미엄 단계(premium_history)만큼 뺀다. 되돌림은 다시 더한다 */
    @Test
    void passPremiumPastSeasonUsesHistory() {
        buy("A", "pass_premium", 1);
        edit("A", p -> p.claimedPremium = new ArrayList<>(List.of(1L, 5L))); // 50 다이아 + 희귀 상자 180
        now += 31L * 86_400_000L;
        ProfileDoc p0 = doc("A");
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:pass_premium:1", "google_voided"));
        ProfileDoc p = doc("A");
        // 새 시즌으로 넘어갈 때 지난 시즌 받은 단계를 남긴다
        assertEquals(1, p.premiumHistory.size());
        assertEquals(List.of(1L, 5L), p.premiumHistory.get(0).tiers());
        assertTrue(p.claimedPremium.isEmpty());
        assertEquals(p0.diamonds - 230, p.diamonds);
        assertFalse(p.passPremium);
        JsonNode detail = JSON.readTree(store.purchase("fake:pass_premium:1").revokeDetail());
        assertTrue(detail.path("season_over").asBoolean());
        assertFalse(detail.has("pass_premium"), "지난 시즌: 프리미엄 끄기 없음");
        assertEquals(RefundResult.RESTORED, eco.restorePurchase("fake:pass_premium:1"));
        assertEquals(p0.diamonds, doc("A").diamonds);
        assertFalse(doc("A").passPremium, "새 시즌 프리미엄은 주지 않는다");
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
    void repeatedRefundsFlagButNoBan() {
        for (int i = 1; i <= 4; i++) {
            buy("A", "diamonds_s", i);
            assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:diamonds_s:" + i, "google_voided"));
            // 289 §6: 기준(3)부터 계정 표시 — 판 보상은 재생 확인 뒤
            assertEquals(Math.max(0, i - 2), store.flagCount("A"));
        }
        assertEquals(4, store.refundCount("A"));
        assertEquals("refunds", store.flagReasons.get("A"));
        assertEquals(true, buy("A", "diamonds_s", 9).get("ok"), "결제는 막지 않는다");
    }
}
