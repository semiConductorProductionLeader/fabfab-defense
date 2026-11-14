package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.random.RandomGenerator;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/** 13 규칙을 클라이언트와 같은 값으로 (37 §9) */
class MetaRulesTest {
    private static final MetaData D = TestEcon.DATA;
    private static final long EPOCH = 1788220800L;
    private static final long SEASON = 30L * 86400;

    private static ProfileDoc rich() {
        ProfileDoc p = ProfileDoc.start(D);
        p.gold = 1_000_000;
        p.diamonds = 100_000;
        p.cores = 1000;
        for (String id : List.of("cleanroom_filter", "gold_wire", "probe_card")) {
            p.facilityShards.put(id, 1000L);
        }
        return p;
    }

    private static String json(ProfileDoc p) {
        return p.toMap().toString();
    }

    // ---- 광고 제거 (215 §2-3) ----

    @Test
    void adFreeGrantsDiamondsOnceAndRaisesWaferMax() {
        ProfileDoc p = ProfileDoc.start(D);
        long t = EPOCH;
        MetaRules.waferSync(p, D, t);
        assertEquals(30, p.wafers);
        assertEquals(30, MetaRules.waferMax(p, D));
        assertEquals(30, MetaRules.waferRefillAmount(p, D));
        long d0 = p.diamonds;
        List<Map<String, Object>> got = MetaRules.grantProductItems(p, D, "ad_free", t, TestEcon.rng());
        assertEquals(List.of(Map.of("kind", "diamonds", "amount", 300L)), got);
        assertEquals(d0 + 300, p.diamonds);
        assertTrue(p.adFree);
        assertEquals(40, MetaRules.waferMax(p, D));
        assertEquals(40, MetaRules.waferRefillAmount(p, D));
        // 가득(30)이던 시계는 산 때부터: 6분마다 1개, 40에서 멈춘다
        assertEquals(30, MetaRules.waferCount(p, D, t + 359));
        assertEquals(31, MetaRules.waferCount(p, D, t + 360));
        assertEquals(40, MetaRules.waferCount(p, D, t + 360L * 100));
        // 두 번은 못 산다 (다이아 300도 한 번)
        assertNull(MetaRules.grantProductItems(p, D, "ad_free", t, TestEcon.rng()));
        assertEquals(d0 + 300, p.diamonds);
        // 충전 = 늘어난 상한만큼
        p.wafers = 0;
        p.waferAt = t;
        assertTrue(MetaRules.waferRefill(p, D, t));
        assertEquals(40, p.wafers);
    }

    // ---- 유닛 강화 ----

    @Test
    void unitCostByLevelGradeAndLegendary() {
        assertEquals(new MetaRules.UnitCost(100, 2, 0), MetaRules.unitCost(D, D.unit("silicon"), 1));
        assertEquals(new MetaRules.UnitCost(5800, 130, 0), MetaRules.unitCost(D, D.unit("silicon"), 14));
        // 카드 등급 배율, 올림 (구현사항 131 §2)
        assertEquals(117, MetaRules.unitCost(D, D.unit("alloy"), 14).cards());
        assertEquals(98, MetaRules.unitCost(D, D.unit("transistor"), 14).cards());
        assertEquals(78, MetaRules.unitCost(D, D.unit("cpu"), 14).cards());
        assertEquals(2, MetaRules.unitCost(D, D.unit("cpu"), 1).cards());
        assertNull(MetaRules.unitCost(D, D.unit("silicon"), 20)); // 161: 최대 20
        assertNull(MetaRules.unitCost(D, D.unit("silicon"), 0));
        assertEquals(new MetaRules.UnitCost(150, 2, 0), MetaRules.unitCost(D, D.unit("transistor"), 1));
        // 293 §2: 전설도 그 유닛 카드 — 곡선 × 0.35 올림, 코어는 채우기로만
        assertEquals(new MetaRules.UnitCost(300, 1, 0), MetaRules.unitCost(D, D.unit("gaming_pc"), 1));
        assertEquals(new MetaRules.UnitCost(5800 * 3, 46, 0), MetaRules.unitCost(D, D.unit("gaming_pc"), 14));
    }

    /** 293 §2: 모자란 장 s → 코어 ceil(s × upgrade_cores[L−1] / 필요 장). 클라 test_unit_upgrade와 같은 값 */
    @Test
    void fillCostScalesShortfall() {
        ProfileDoc p = ProfileDoc.start(D);
        MetaData.Unit g = D.unit("gaming_pc");
        assertEquals(new MetaRules.UnitCost(300, 0, 1), MetaRules.fillCost(p, D, g), "Lv1: 카드 0장 → 코어 1");
        p.unitLevels.put("gaming_pc", 14L);
        assertEquals(new MetaRules.UnitCost(5800 * 3, 0, 90), MetaRules.fillCost(p, D, g), "카드 없음 = 코어만 값");
        p.cards.put("gaming_pc", 40L);
        assertEquals(new MetaRules.UnitCost(5800 * 3, 40, 12), MetaRules.fillCost(p, D, g), "6장 모자람 → ceil(6×90/46)");
        p.cards.put("gaming_pc", 100L);
        assertEquals(new MetaRules.UnitCost(5800 * 3, 46, 0), MetaRules.fillCost(p, D, g), "넉넉하면 코어 0");
        assertNull(MetaRules.fillCost(p, D, D.unit("silicon")), "전설만");
        p.unitLevels.put("gaming_pc", 20L);
        assertNull(MetaRules.fillCost(p, D, g), "최대");
    }

    /** 293 §3 (리뷰): 본 코어 값이 서버 값과 다르면 막는다. 값을 안 보낸 옛 앱·채우기 아님·전설 아님은 보지 않는다 */
    @Test
    void fillPriceChangedComparesSeenCores() {
        ProfileDoc p = ProfileDoc.start(D);
        p.unitLevels.put("gaming_pc", 14L);
        p.cards.put("gaming_pc", 40L);
        assertFalse(MetaRules.fillPriceChanged(p, D, "gaming_pc", true, 12));
        assertTrue(MetaRules.fillPriceChanged(p, D, "gaming_pc", true, 11));
        assertFalse(MetaRules.fillPriceChanged(p, D, "gaming_pc", true, -1), "옛 앱");
        assertFalse(MetaRules.fillPriceChanged(p, D, "gaming_pc", false, 11), "채우기 아님");
        assertFalse(MetaRules.fillPriceChanged(p, D, "silicon", true, 11), "전설 아님");
        p.unitLevels.put("gaming_pc", 20L);
        assertTrue(MetaRules.fillPriceChanged(p, D, "gaming_pc", true, 12), "그새 최대 레벨");
    }

    @Test
    void fillUpgradePaysCardsAndCores() {
        ProfileDoc p = rich();
        p.unitLevels.put("gaming_pc", 14L);
        p.cards.put("gaming_pc", 40L);
        p.cores = 12;
        long gold = p.gold;
        assertFalse(MetaRules.upgradeUnit(p, D, "gaming_pc"), "카드만으로는 모자람");
        p.cores = 11;
        String before = json(p);
        assertFalse(MetaRules.upgradeUnit(p, D, "gaming_pc", true), "코어 모자람");
        assertEquals(before, json(p));
        p.cores = 12;
        assertTrue(MetaRules.upgradeUnit(p, D, "gaming_pc", true));
        assertEquals(List.of(15L, 0L, 0L, gold - 5800 * 3),
                List.of(p.unitLevel("gaming_pc"), p.cardCount("gaming_pc"), p.cores, p.gold));
        // 전설이 아니면 fill은 무시 (카드 규칙 그대로)
        assertFalse(MetaRules.upgradeUnit(p, D, "silicon", true));
    }

    @Test
    void upgradePaysAndRaisesLevel() {
        ProfileDoc p = ProfileDoc.start(D);
        p.cards.put("silicon", 5L);
        assertTrue(MetaRules.upgradeUnit(p, D, "silicon"));
        assertEquals(400, p.gold);
        assertEquals(3, p.cardCount("silicon"));
        assertEquals(2, p.unitLevel("silicon"));

        ProfileDoc l = ProfileDoc.start(D);
        l.cards.put("gaming_pc", 1L);
        l.cores = 1;
        assertTrue(MetaRules.upgradeUnit(l, D, "gaming_pc"));
        assertEquals(200, l.gold);
        assertEquals(1, l.cores, "293 §2: 전설 카드로 올리면 코어는 그대로");
        assertEquals(0, l.cardCount("gaming_pc"));
    }

    @Test
    void upgradeRefusalsChangeNothing() {
        ProfileDoc p = ProfileDoc.start(D);
        String before = json(p);
        assertFalse(MetaRules.upgradeUnit(p, D, "silicon")); // 카드 없음
        assertFalse(MetaRules.upgradeUnit(p, D, "gaming_pc")); // 전설 카드 없음
        assertFalse(MetaRules.upgradeUnit(p, D, "gaming_pc", true)); // 코어도 없음
        assertFalse(MetaRules.upgradeUnit(p, D, "nope"));
        p.cards.put("silicon", 100L);
        p.gold = 99;
        before = json(p);
        assertFalse(MetaRules.upgradeUnit(p, D, "silicon")); // 골드 모자람
        assertEquals(before, json(p));
        ProfileDoc m = rich();
        m.unitLevels.put("silicon", 20L);
        m.cards.put("silicon", 1000L);
        before = json(m);
        assertFalse(MetaRules.upgradeUnit(m, D, "silicon")); // 최대
        assertEquals(before, json(m));
    }

    // ---- 유물 (설비) ----

    @Test
    void facilityCostMaxAndCounterBonus() {
        assertEquals(new MetaRules.FacilityCost(5, 200), MetaRules.facilityCost(D, "cleanroom_filter", 0));
        assertEquals(new MetaRules.FacilityCost(8, 350), MetaRules.facilityCost(D, "cleanroom_filter", 3));
        assertNull(MetaRules.facilityCost(D, "cleanroom_filter", 50));
        assertNull(MetaRules.facilityCost(D, "gold_wire", 50)); // 151: 모든 유물 최대 50
        assertEquals(new MetaRules.FacilityCost(54, 2650), MetaRules.facilityCost(D, "gold_wire", 49));
        assertNull(MetaRules.facilityCost(D, "nope", 0));
        ProfileDoc p = rich();
        assertTrue(MetaRules.levelUpFacility(p, D, "cleanroom_filter"));
        assertEquals(995, p.shardCount("cleanroom_filter"));
        assertEquals(1000, p.shardCount("gold_wire"));
        assertEquals(1_000_000 - 200, p.gold);
        assertEquals(1, MetaRules.counterBonus(p, D));
        p.facilityLevels.put("cleanroom_filter", 50L);
        assertFalse(MetaRules.levelUpFacility(p, D, "cleanroom_filter"));
        assertEquals(10, MetaRules.counterBonus(p, D)); // 151: 5레벨마다 +1 (올림)
        ProfileDoc poor = ProfileDoc.start(D);
        String before = json(poor);
        assertFalse(MetaRules.levelUpFacility(poor, D, "cleanroom_filter")); // 조각 없음
        assertEquals(before, json(poor));
    }

    @Test
    void relicLevelUpUsesOnlyItsOwnShards() {
        ProfileDoc p = ProfileDoc.start(D);
        p.facilityShards.put("cleanroom_filter", 100L);
        p.facilityShards.put("probe_card", 4L);
        String before = json(p);
        assertFalse(MetaRules.levelUpFacility(p, D, "gold_wire")); // 다른 유물 조각으로는 못 올린다
        assertFalse(MetaRules.levelUpFacility(p, D, "probe_card")); // 4 < 5
        assertEquals(before, json(p));
        p.facilityShards.put("gold_wire", 5L);
        assertTrue(MetaRules.levelUpFacility(p, D, "gold_wire"));
        assertEquals(0, p.shardCount("gold_wire"));
        assertEquals(100, p.shardCount("cleanroom_filter"));
        assertEquals(300, p.gold);
        assertEquals(1, p.facilityLevel("gold_wire"));
        assertEquals(0, MetaRules.counterBonus(p, D));
    }

    @Test
    void relicEffectSums() {
        ProfileDoc p = ProfileDoc.start(D);
        p.facilityLevels.put("cleanroom_filter", 7L);
        p.facilityLevels.put("gold_wire", 3L);
        p.facilityLevels.put("probe_card", 5L);
        assertEquals(2, MetaRules.counterBonus(p, D)); // ceil(7 / 5) × 1
        assertEquals(120, MetaRules.goldBp(p, D)); // 3 × 40
        p.facilityLevels.put("cleanroom_filter", 999L);
        assertEquals(10, MetaRules.counterBonus(p, D)); // 최대 50으로 자름
    }

    @Test
    void relicValueRoundsUp() {
        ProfileDoc p = ProfileDoc.start(D);
        long[][] cases = {{0, 0}, {1, 1}, {5, 1}, {6, 2}, {50, 10}};
        for (long[] c : cases) {
            p.facilityLevels.put("cleanroom_filter", c[0]);
            assertEquals(c[1], MetaRules.counterBonus(p, D), "Lv " + c[0]);
        }
    }

    @Test
    void boostRewardFloors() {
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.Reward r = new MetaRules.Reward(601, 99);
        assertEquals(r, MetaRules.boostReward(p, D, r)); // 유물 없음 = 그대로
        p.facilityLevels.put("gold_wire", 3L);
        p.facilityLevels.put("probe_card", 5L);
        // 601 × 1.012 = 608.2 → 608, 경험치 유물은 없앴다 (151) → 99 그대로
        assertEquals(new MetaRules.Reward(608, 99), MetaRules.boostReward(p, D, r));
        assertEquals(new MetaRules.Reward(0, 0), MetaRules.boostReward(p, D, new MetaRules.Reward(0, 0)));
    }

    @Test
    void relicShardsItemWithFacilityIdIsFixed() {
        // 149 리뷰 I-2: 결제 상품·패스 보상은 유물이 정해져 있다
        RandomGenerator rng = TestEcon.rng();
        ProfileDoc p = ProfileDoc.start(D);
        for (int k = 0; k < 10; k++) {
            List<Map<String, Object>> got = MetaRules.grantItem(p, D,
                    TestJson.tree("{\"kind\":\"relic_shards\",\"min\":5,\"max\":5,\"facility_id\":\"probe_card\"}"), rng);
            assertEquals("probe_card", got.get(0).get("facility_id"));
            assertEquals(5L, got.get(0).get("amount"));
        }
        assertEquals(50, p.shardCount("probe_card"));
    }

    @Test
    void relicShardsItemPicksARelic() {
        RandomGenerator rng = TestEcon.rng();
        java.util.Set<String> seen = new java.util.HashSet<>();
        for (int k = 0; k < 200; k++) {
            ProfileDoc p = ProfileDoc.start(D);
            List<Map<String, Object>> got = MetaRules.grantItem(p, D,
                    TestJson.tree("{\"kind\":\"relic_shards\",\"min\":3,\"max\":6}"), rng);
            assertEquals(1, got.size());
            Map<String, Object> it = got.get(0);
            assertEquals("relic_shards", it.get("kind"));
            assertFalse(it.containsKey("unit_id"));
            String id = (String) it.get("facility_id");
            assertNotNull(D.facility(id));
            long n = (Long) it.get("amount");
            assertTrue(n >= 3 && n <= 6);
            assertEquals(n, p.shardCount(id));
            seen.add(id);
        }
        assertEquals(java.util.Set.of("cleanroom_filter", "chiller", "probe_card", "ion_implanter", "etch_chamber",
                "wafer_cassette", "gold_wire"), seen); // 151: 7종
    }

    @Test
    void relicDrawPaysAndGrants() {
        RandomGenerator rng = TestEcon.rng();
        ProfileDoc p = ProfileDoc.start(D);
        p.diamonds = 600;
        p.gold = 12_000;
        List<Map<String, Object>> one = MetaRules.relicDraw(p, D, rng, 1);
        assertEquals(1, one.size());
        assertEquals(550, p.diamonds);
        List<Map<String, Object>> ten = MetaRules.relicDraw(p, D, rng, 10);
        assertEquals(10, ten.size());
        assertEquals(50, p.diamonds);
        long total = 0;
        for (Map<String, Object> it : ten) {
            assertEquals("relic_shards", it.get("kind"));
            assertNotNull(D.facility((String) it.get("facility_id")));
            long n = (Long) it.get("amount");
            assertTrue(n >= 3 && n <= 6);
            total += n;
        }
        total += (Long) one.get(0).get("amount");
        assertEquals(total, p.facilityShards.values().stream().mapToLong(Long::longValue).sum());
        assertEquals(12_000, p.gold); // 9h: 값은 다이아만
    }

    @Test
    void relicDrawRefusalsChangeNothing() {
        ProfileDoc p = ProfileDoc.start(D);
        p.diamonds = 499;
        p.gold = 999_999;
        String before = json(p);
        assertNull(MetaRules.relicDraw(p, D, TestEcon.rng(), 10)); // 다이아 500 모자람
        assertNull(MetaRules.relicDraw(p, D, TestEcon.rng(), 2));
        assertNull(MetaRules.relicDraw(p, D, TestEcon.rng(), 0));
        assertEquals(before, json(p));
        p.diamonds = 49;
        before = json(p);
        assertNull(MetaRules.relicDraw(p, D, TestEcon.rng(), 1));
        assertEquals(before, json(p));
    }

    @Test
    void dataHasNoPartsItems() {
        // 149 §5: 옛 parts 항목은 모두 relic_shards로 (상자·패스·상품·튜토리얼)
        assertFalse(D.meta().toString().contains("\"parts"), "parts가 남았다");
        assertFalse(D.startProfile().has("parts"));
    }

    // ---- 상자 ----

    @Test
    void boxPaysRollsAndCardsFromGradePool() {
        RandomGenerator rng = TestEcon.rng();
        int legendSeen = 0;
        for (int k = 0; k < 50; k++) {
            ProfileDoc p = ProfileDoc.start(D);
            List<Map<String, Object>> items = MetaRules.openBox(p, D, "normal", rng, true);
            assertEquals(40, p.diamonds);
            assertEquals(4, items.size()); // 골드 확정 1 + 뽑기 3
            long gold = 500;
            for (Map<String, Object> it : items) {
                if (it.get("kind").equals("cards")) {
                    MetaData.Unit u = D.unit((String) it.get("unit_id"));
                    long count = (Long) it.get("amount");
                    assertEquals(new long[] {3, 1, 1, 1, 2}[u.grade()], count);
                    legendSeen += u.grade() == MetaRules.LEGENDARY ? 1 : 0;
                } else {
                    assertEquals("gold", it.get("kind"));
                    long n = (Long) it.get("amount");
                    assertEquals(200, n); // 13 §7: 골드는 확정
                    gold += n;
                }
            }
            assertEquals(gold, p.gold);
            assertEquals(0, p.cores, "293 §4: 일반 상자 코어 자리는 전설 카드");
        }
        assertTrue(legendSeen > 0, "293 §4: 일반(광고) 상자에서 전설 카드가 나온다");
    }

    @Test
    void legendaryBoxHasGuaranteedLegendCards() {
        ProfileDoc p = rich();
        List<Map<String, Object>> items = MetaRules.openBox(p, D, "legendary", TestEcon.rng(), true);
        assertEquals(Map.of("kind", "gold", "amount", 3500L), items.get(0));
        // 293 §4: 전설 카드 5 + 코어 1 + 유니크 카드
        assertEquals(MetaRules.LEGENDARY, D.unit((String) items.get(1).get("unit_id")).grade());
        assertEquals(5L, items.get(1).get("amount"));
        assertEquals(Map.of("kind", "cores", "amount", 1L), items.get(2));
        assertEquals(3, D.unit((String) items.get(3).get("unit_id")).grade()); // 유니크 카드 확정
        assertEquals(10, items.size()); // 확정 4 + 뽑기 6
        assertEquals(100_000 - 480, p.diamonds);
    }

    @Test
    void boxesNeverGiveFacilityParts() {
        // 173 §1: 설비 부품은 설비 뽑기로만 (상자에서 뺌)
        ProfileDoc p = rich();
        RandomGenerator rng = TestEcon.rng();
        Map<String, Long> before = Map.copyOf(p.facilityShards);
        for (String id : List.of("normal", "rare", "legendary")) {
            for (int i = 0; i < 100; i++) {
                for (Map<String, Object> it : MetaRules.openBox(p, D, id, rng, false)) {
                    assertNotEquals("relic_shards", it.get("kind"), id);
                }
            }
        }
        assertEquals(before, Map.copyOf(p.facilityShards), "부품이 늘지 않는다");
    }

    @Test
    void boxRefusalsAndOpenMany() {
        ProfileDoc p = ProfileDoc.start(D);
        p.diamonds = 59;
        String before = json(p);
        assertNull(MetaRules.openBox(p, D, "normal", TestEcon.rng(), true));
        assertNull(MetaRules.openBox(p, D, "nope", TestEcon.rng(), true));
        assertEquals(before, json(p));
        p.diamonds = 599;
        before = json(p);
        assertNull(MetaRules.openMany(p, D, "normal", TestEcon.rng(), 10));
        assertEquals(before, json(p));
        p.diamonds = 600;
        assertEquals(40, MetaRules.openMany(p, D, "normal", TestEcon.rng(), 10).size());
        assertEquals(0, p.diamonds);
    }

    @Test
    void boxInsideBoxOpensFree() {
        ProfileDoc p = ProfileDoc.start(D);
        List<Map<String, Object>> items = MetaRules.grantItem(p, D,
                TestJson.tree("{\"kind\":\"box\",\"id\":\"normal\"}"), TestEcon.rng());
        assertEquals(4, items.size());
        assertEquals(100, p.diamonds);
    }

    // ---- 패스 ----

    @Test
    void seasonIndexAndRefresh() {
        assertEquals(-1, MetaRules.seasonIndex(D, EPOCH - 1));
        assertEquals(-2, MetaRules.seasonIndex(D, EPOCH - SEASON - 1));
        assertEquals(0, MetaRules.seasonIndex(D, EPOCH));
        assertEquals(0, MetaRules.seasonIndex(D, EPOCH + SEASON - 1));
        assertEquals(1, MetaRules.seasonIndex(D, EPOCH + SEASON));
        ProfileDoc p = ProfileDoc.start(D);
        p.passSeason = 0;
        p.passXp = 500;
        p.passPremium = true;
        p.claimedFree.add(1L);
        MetaRules.refreshPass(p, D, EPOCH + 10);
        assertEquals(500, p.passXp); // 같은 시즌
        MetaRules.refreshPass(p, D, EPOCH + SEASON);
        assertEquals(1, p.passSeason);
        assertEquals(0, p.passXp);
        assertFalse(p.passPremium);
        assertTrue(p.claimedFree.isEmpty());
        MetaRules.refreshPass(p, D, EPOCH); // 시계를 뒤로 돌려도 그대로
        assertEquals(1, p.passSeason);
    }

    @Test
    void tierAndClaim() {
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 250);
        MetaRules.addXp(p, D, now, -5);
        assertEquals(2, MetaRules.passTier(p, D, now));
        List<Map<String, Object>> got = MetaRules.claimPass(p, D, now, 1, false, TestEcon.rng());
        assertEquals(List.of(Map.of("kind", "gold", "amount", 200L)), got);
        assertEquals(700, p.gold);
        assertNull(MetaRules.claimPass(p, D, now, 1, false, TestEcon.rng())); // 중복
        assertNull(MetaRules.claimPass(p, D, now, 3, false, TestEcon.rng())); // 미도달
        assertNull(MetaRules.claimPass(p, D, now, 0, false, TestEcon.rng()));
        assertNull(MetaRules.claimPass(p, D, now, 1, true, TestEcon.rng())); // 프리미엄 없음
        p.passPremium = true;
        assertEquals(List.of(Map.of("kind", "diamonds", "amount", 50L)), // 185 §2-2
                MetaRules.claimPass(p, D, now, 1, true, TestEcon.rng()));
        MetaRules.addXp(p, D, now, 100_000);
        assertEquals(30, MetaRules.passTier(p, D, now));
    }

    @Test
    void passRewardCyclesAndOverrides() {
        assertEquals("gold", MetaRules.passReward(D, 1, false).get("kind").asString());
        assertEquals("box", MetaRules.passReward(D, 5, false).get("kind").asString());
        assertEquals("gold", MetaRules.passReward(D, 6, false).get("kind").asString());
        assertEquals("legendary", MetaRules.passReward(D, 10, true).get("id").asString());
        assertEquals("legendary", MetaRules.passReward(D, 20, true).get("id").asString());
        // 185 §2-2: 15 = 전용 이모트, 30 = 최종 묶음
        assertEquals("cheer", MetaRules.passReward(D, 15, true).get("id").asString());
        assertEquals("bundle", MetaRules.passReward(D, 30, true).get("kind").asString());
        // 293 §4: 무료 10·30단계는 전설 카드 4장, 20단계는 코어
        assertEquals(4, MetaRules.passReward(D, 10, false).get("grade").asInt());
        assertEquals(4, MetaRules.passReward(D, 30, false).get("count").asInt());
        assertEquals("cores", MetaRules.passReward(D, 20, false).get("kind").asString());
        assertEquals("box", MetaRules.passReward(D, 15, false).get("kind").asString());
    }

    @Test
    void passHasNoFacilityParts() {
        // 175 §1: 패스 부품 자리는 다이아
        for (int t = 1; t <= 30; t++) {
            for (boolean prem : new boolean[] {false, true}) {
                assertNotEquals("relic_shards", MetaRules.passReward(D, t, prem).get("kind").asString(), t + " " + prem);
            }
        }
        assertEquals("diamonds", MetaRules.passReward(D, 4, false).get("kind").asString());
        assertEquals(30, MetaRules.passReward(D, 4, false).get("min").asInt());
        assertEquals(4, MetaRules.passReward(D, 4, true).get("grade").asInt()); // 293 §4: 코어 자리 → 전설 카드
        assertEquals("cores", MetaRules.passReward(D, 8, true).get("kind").asString());
    }

    @Test
    void starterPackPartsGoToRandomFacility() {
        // 175 §2: 부품 10개를 설비 하나에, 설비는 무작위
        java.util.Set<String> got = new java.util.HashSet<>();
        for (int s = 0; s < 12; s++) {
            ProfileDoc p = ProfileDoc.start(D);
            assertTrue(MetaRules.grantProduct(p, D, "starter_pack", EPOCH, new java.util.SplittableRandom(s)));
            List<String> ids = p.facilityShards.entrySet().stream().filter(e -> e.getValue() > 0).map(Map.Entry::getKey).toList();
            assertEquals(1, ids.size());
            assertEquals(10L, p.facilityShards.get(ids.get(0)));
            got.add(ids.get(0));
        }
        assertTrue(got.size() > 1, "시드마다 다른 설비가 나올 수 있다");
    }

    @Test
    void maxSpeedByPremium() {
        ProfileDoc p = ProfileDoc.start(D);
        assertEquals(2, MetaRules.maxSpeed(p, D, EPOCH));
        MetaRules.grantProduct(p, D, "pass_premium", EPOCH, TestEcon.rng());
        assertEquals(4, MetaRules.maxSpeed(p, D, EPOCH));
        assertEquals(2, MetaRules.maxSpeed(p, D, EPOCH + SEASON)); // 다음 시즌
    }

    // ---- 판 보상 ----

    @Test
    void matchRewardFormula() {
        // 211 §5: 골드 식 그대로 (웨이브당 13(285)·승리 300·빠른 처치 100), 경험치 웨이브당 2·승리 10
        assertEquals(new MetaRules.Reward(130, 20), MetaRules.computeReward(D, 2, 10, 0, 0));
        assertEquals(new MetaRules.Reward(195, 20), MetaRules.computeReward(D, 2, 10, 0, 1));
        assertEquals(new MetaRules.Reward((650 + 300 + 200) * 3 / 2, 110), MetaRules.computeReward(D, 1, 50, 2, 1));
        assertEquals(new MetaRules.Reward(1450, 110), MetaRules.computeReward(D, 1, 50, 5, 0));
        assertEquals(new MetaRules.Reward(950, 110), MetaRules.computeReward(D, 1, 50, 0, 0));
    }

    /** 189 §2-1: 하루 첫 판 보너스 — 보상이 있는 판만, 하루 한 번 (클라이언트 MatchRewards.first_match_bonus) */
    @Test
    void firstMatchBonus() {
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.Reward r = new MetaRules.Reward(100, 60);
        assertEquals(new MetaRules.Reward(0, 0, 0), MetaRules.firstMatchBonus(p, D, "2026-09-27", new MetaRules.Reward(0, 0)));
        assertEquals("", p.firstMatchDay, "보상 없는 판은 안 센다");
        assertEquals(new MetaRules.Reward(100, 130, 70), MetaRules.firstMatchBonus(p, D, "2026-09-27", r)); // 211 §5: +70
        assertEquals("2026-09-27", p.firstMatchDay);
        assertEquals(new MetaRules.Reward(100, 60, 0), MetaRules.firstMatchBonus(p, D, "2026-09-27", r), "같은 날 두 번째");
        assertEquals(70, MetaRules.firstMatchBonus(p, D, "2026-09-28", r).bonusXp(), "날이 바뀜");
        Map<String, Object> m = new MetaRules.Reward(1, 2, 3).toMap();
        assertEquals(Map.of("gold", 1L, "xp", 2L, "bonus_xp", 3L, "items", List.of(), "first_win", false, "milestones",
                List.of()), m);
        assertEquals(new MetaRules.Reward(200, 110, 50),
                MetaRules.applyReward(p, D, EPOCH, new MetaRules.Reward(100, 110, 50), true), "지급해도 보너스 표시는 남는다");
    }

    /** 189 §4-1: 모두 받기 — 단계 순서, 같은 단계 무료 → 프리미엄(보유 시), 한 칸 받기와 같은 지급. 없으면 null */
    @Test
    void claimPassAllInOrder() {
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 350);
        p.passPremium = true;
        p.claimedFree.add(2L);
        ProfileDoc twin = ProfileDoc.fromJson(TestJson.JSON.valueToTree(p.toMap()));
        RandomGenerator r1 = TestEcon.rng();
        List<Map<String, Object>> got = MetaRules.claimPassAll(p, D, now, r1);
        RandomGenerator r2 = TestEcon.rng();
        List<Map<String, Object>> seq = new java.util.ArrayList<>();
        seq.addAll(MetaRules.claimPass(twin, D, now, 1, false, r2));
        seq.addAll(MetaRules.claimPass(twin, D, now, 1, true, r2));
        seq.addAll(MetaRules.claimPass(twin, D, now, 2, true, r2));
        seq.addAll(MetaRules.claimPass(twin, D, now, 3, false, r2));
        seq.addAll(MetaRules.claimPass(twin, D, now, 3, true, r2));
        assertEquals(seq, got);
        assertEquals(twin.gold, p.gold);
        assertEquals(List.of(1L, 2L, 3L), p.claimedPremium);
        assertNull(MetaRules.claimPassAll(p, D, now, TestEcon.rng()), "받을 것이 없다");
    }

    /** 219 §2: 30단계(3000) 뒤 500마다 하나, 최대 30. 클라 test_bonus_earned_boundaries와 같은 값 */
    @Test
    void passBonusEarnedBoundaries() {
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 2999);
        assertEquals(0, MetaRules.passBonusEarned(p, D, now), "30단계 전");
        MetaRules.addXp(p, D, now, 500);
        assertEquals(0, MetaRules.passBonusEarned(p, D, now), "3499");
        MetaRules.addXp(p, D, now, 1);
        assertEquals(1, MetaRules.passBonusEarned(p, D, now), "3500");
        MetaRules.addXp(p, D, now, 100000);
        assertEquals(30, MetaRules.passBonusEarned(p, D, now), "최대 30");
    }

    /** 219 §2: 모두 받기가 단계 칸 다음에 보너스 상자(굴림 rolls번)를 연다. 코어·다이아 없음 */
    @Test
    void claimPassAllOpensBonusAfterTiers() {
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 4000);
        ProfileDoc twin = ProfileDoc.fromJson(TestJson.JSON.valueToTree(p.toMap()));
        RandomGenerator r1 = TestEcon.rng();
        List<Map<String, Object>> got = MetaRules.claimPassAll(p, D, now, r1);
        RandomGenerator r2 = TestEcon.rng();
        List<Map<String, Object>> seq = new java.util.ArrayList<>();
        for (long t = 1; t <= 30; t++) {
            seq.addAll(MetaRules.claimPass(twin, D, now, t, false, r2));
        }
        JsonNode b = D.pass().get("bonus");
        for (int i = 0; i < 2 * b.get("rolls").intValue(); i++) {
            seq.addAll(MetaRules.grantItem(twin, D, MetaRules.rollItem(b, r2), r2));
        }
        assertEquals(seq, got, "단계 칸 먼저, 그다음 보너스");
        assertEquals(2, p.passBonusClaimed);
        assertEquals(0, MetaRules.passBonusPending(p, D, now));
        assertNull(MetaRules.claimPassAll(p, D, now, TestEcon.rng()), "받을 것이 없다");
        // 받을 것이 보너스만일 때
        MetaRules.addXp(p, D, now, 500);
        long c0 = p.cores;
        long d0 = p.diamonds;
        List<Map<String, Object>> bonus = MetaRules.claimPassAll(p, D, now, TestEcon.rng());
        assertNotNull(bonus);
        assertEquals(2, bonus.size(), "굴림 2번");
        for (Map<String, Object> it : bonus) {
            assertTrue(List.of("gold", "cards").contains(it.get("kind")), "코어·다이아 없음");
        }
        assertEquals(List.of(c0, d0), List.of(p.cores, p.diamonds));
        assertEquals(3, p.passBonusClaimed);
    }

    @Test
    void passBonusResetsWithSeason() {
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 5000);
        MetaRules.claimPassAll(p, D, now, TestEcon.rng());
        assertEquals(4, p.passBonusClaimed);
        assertEquals(0, MetaRules.passBonusPending(p, D, now + SEASON));
        assertEquals(0, p.passBonusClaimed, "새 시즌");
    }

    @Test
    void claimPassAllFreeOnlyWithoutPremium() {
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 250);
        assertNotNull(MetaRules.claimPassAll(p, D, now, TestEcon.rng()));
        assertEquals(List.of(1L, 2L), p.claimedFree);
        assertEquals(List.of(), p.claimedPremium);
    }

    @Test
    void applyAddsGoldAndPassXp() {
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.Reward got = MetaRules.applyReward(p, D, EPOCH, new MetaRules.Reward(100, 20), false);
        assertEquals(new MetaRules.Reward(100, 20), got);
        assertEquals(600, p.gold);
        assertEquals(0, p.passSeason);
        assertEquals(20, p.passXp);
        assertEquals(new MetaRules.Reward(200, 20),
                MetaRules.applyReward(p, D, EPOCH, new MetaRules.Reward(100, 20), true));
        assertEquals(800, p.gold);
    }

    // ---- 광고·상품 ----

    @Test
    void dayKeyKstBoundary() {
        long kstMidnight = Instant.parse("2026-09-25T15:00:00Z").getEpochSecond();
        assertEquals("2026-09-25", MetaRules.dayKey(kstMidnight - 1, 540 * 60));
        assertEquals("2026-09-26", MetaRules.dayKey(kstMidnight, 540 * 60));
        assertEquals("2026-09-25", MetaRules.dayKey(kstMidnight, 0));
    }

    // ---- 일일 상점 (85) ----

    private static final long D0 = 20721L * 86400;
    private static final long KST = 32400;

    @Test
    void dailyPickMatchesClientTable() {
        String[] day0 = {"gold", "germanium", "substrate", "transistor", "ssd"}; // 309: 유닛 34종
        String[] day1 = {"indium", "tungsten", "doping", "ic", "psu"};
        List<Map<String, Object>> a = MetaRules.dailyOffers(D, 20721);
        List<Map<String, Object>> b = MetaRules.dailyOffers(D, 20722);
        assertEquals(6, a.size());
        for (int i = 0; i < 5; i++) {
            assertEquals(day0[i], a.get(i).get("unit_id"));
            assertEquals(day1[i], b.get(i).get("unit_id"));
        }
        assertEquals("cores", a.get(5).get("kind"));
        assertFalse(a.get(5).containsKey("unit_id"));
        assertEquals(20721, MetaRules.dailyIndex(D0 - KST, KST));
        assertEquals(20720, MetaRules.dailyIndex(D0 - KST - 1, KST));
        assertEquals(-1, MetaRules.dailyIndex(-1, 0));
    }

    /** 221 §2: r = 0은 85 표 그대로, r 확인 표 — 클라 test_daily_shop REFRESH_1·2와 같은 값. 무료·코어 칸은 r과 관계없음 */
    @Test
    void dailyPickWithRefreshMatchesClientTable() {
        assertEquals(MetaRules.dailyOffers(D, 20721), MetaRules.dailyOffers(D, 20721, 0));
        String[] r1 = {"gold", "indium", "silicon_wafer", "ic", "cpu"}; // 309
        String[] r2 = {"gold", "gold", "doping", "ic", "psu"};
        List<Map<String, Object>> a = MetaRules.dailyOffers(D, 20721, 1);
        List<Map<String, Object>> b = MetaRules.dailyOffers(D, 20721, 2);
        for (int i = 0; i < 5; i++) {
            assertEquals(r1[i], a.get(i).get("unit_id"));
            assertEquals(r2[i], b.get(i).get("unit_id"));
        }
    }

    /** 221 §2 (바뀜: 광고 전용): 값 없음, 하루 최대 = ads.daily.shop_refresh, 골드 칸 산 표시만 지움, 날 바뀌면 0 */
    @Test
    void dailyRefreshRules() {
        ProfileDoc p = ProfileDoc.start(D);
        long now = D0 - KST + 100;
        p.gold = 5000;
        p.diamonds = 100;
        assertEquals(1, MetaRules.dailyRefreshFree(D), "221 바뀜 2: 첫 번째 무료");
        assertEquals(3, MetaRules.dailyRefreshMax(D), "무료 1 + 광고 2");
        for (int s : new int[] {0, 1, 2, 5}) {
            assertNotNull(MetaRules.dailyBuy(p, D, now, KST, s));
        }
        p.diamonds = 0;
        assertTrue(MetaRules.dailyRefresh(p, D, now, KST), "다이아 0이어도");
        assertEquals(0, p.diamonds, "값 없음");
        assertEquals(1, p.dailyRefresh);
        assertEquals(List.of(0L, 5L), p.dailyBought, "골드 칸만 지움");
        assertNull(MetaRules.dailyBuy(p, D, now, KST, 0), "무료 칸 다시 못 받음");
        assertEquals(List.of(Map.of("kind", "cards", "amount", 10L, "unit_id", "indium")),
                MetaRules.dailyBuy(p, D, now, KST, 1), "새 품목");
        assertTrue(MetaRules.dailyRefresh(p, D, now, KST));
        assertTrue(MetaRules.dailyRefresh(p, D, now, KST));
        assertEquals(3, p.dailyRefresh);
        String before = json(p);
        assertFalse(MetaRules.dailyRefresh(p, D, now, KST), "하루 최대");
        assertEquals(before, json(p));
        assertEquals(0, MetaRules.dailyRefreshCount(p, MetaRules.dayKey(now + 86400, KST)), "날 바뀌면 0");
        assertTrue(MetaRules.dailyRefresh(p, D, now + 86400, KST), "다음 날 다시");
        assertEquals(1, p.dailyRefresh);
        assertEquals(List.of(), p.dailyBought);
    }

    /** 새로 고침 광고: adAvailable은 daily.refresh를 보고 (무료 차례엔 광고 없음), ad_reward(grantAd)로는 새로 고치지 않는다 */
    @Test
    void shopRefreshAdKind() {
        ProfileDoc p = ProfileDoc.start(D);
        String day = MetaRules.dayKey(D0 - KST + 100, KST);
        assertFalse(MetaRules.adAvailable(p, D, MetaRules.SHOP_REFRESH_AD, day), "무료 차례");
        p.dailyDay = day;
        p.dailyRefresh = 1;
        assertTrue(MetaRules.adAvailable(p, D, MetaRules.SHOP_REFRESH_AD, day));
        String before = json(p);
        assertNull(MetaRules.grantAd(p, D, MetaRules.SHOP_REFRESH_AD, day, TestEcon.rng()));
        assertEquals(before, json(p));
        p.dailyDay = day;
        p.dailyRefresh = 3;
        assertFalse(MetaRules.adAvailable(p, D, MetaRules.SHOP_REFRESH_AD, day));
        assertFalse(MetaRules.adAvailable(p, D, MetaRules.SHOP_REFRESH_AD, "2099-01-01"), "다른 날 = 다시 무료 차례");
    }

    @Test
    void dailyBuyFreeGoldAndDiamonds() {
        ProfileDoc p = ProfileDoc.start(D);
        long now = D0 - KST + 100;
        assertEquals(List.of(Map.of("kind", "cards", "amount", 5L, "unit_id", "gold")),
                MetaRules.dailyBuy(p, D, now, KST, 0));
        assertEquals(5, p.cardCount("gold"));
        assertEquals("2026-09-25", p.dailyDay);
        assertEquals(List.of(0L), p.dailyBought);
        assertEquals(List.of(Map.of("kind", "cards", "amount", 10L, "unit_id", "germanium")),
                MetaRules.dailyBuy(p, D, now, KST, 1));
        assertEquals(250, p.gold);
        assertEquals(List.of(Map.of("kind", "cores", "amount", 1L)), MetaRules.dailyBuy(p, D, now, KST, 5));
        assertEquals(0, p.diamonds);
        assertEquals(1, p.cores);
        assertEquals(List.of(0L, 1L, 5L), p.dailyBought);
    }

    @Test
    void dailyBuyRefusals() {
        ProfileDoc p = ProfileDoc.start(D);
        long now = D0 - KST + 100;
        assertNotNull(MetaRules.dailyBuy(p, D, now, KST, 0));
        String before = json(p);
        assertNull(MetaRules.dailyBuy(p, D, now, KST, 0)); // 오늘 이미
        assertNull(MetaRules.dailyBuy(p, D, now, KST, 4)); // 골드 500 < 1600
        assertNull(MetaRules.dailyBuy(p, D, now, KST, -1));
        assertNull(MetaRules.dailyBuy(p, D, now, KST, 6));
        assertEquals(before, json(p));
        // 다음 날: 산 칸이 비고 품목이 바뀐다
        assertEquals(List.of(Map.of("kind", "cards", "amount", 5L, "unit_id", "indium")),
                MetaRules.dailyBuy(p, D, now + 86400, KST, 0));
        assertEquals("2026-09-26", p.dailyDay);
        assertEquals(List.of(0L), p.dailyBought);
    }

    @Test
    void adDailyLimitAndDayRoll() {
        ProfileDoc p = ProfileDoc.start(D);
        for (int i = 0; i < 3; i++) {
            assertEquals(List.of(Map.of("kind", "gold", "amount", 200L)),
                    MetaRules.grantAd(p, D, "gold", "2026-09-25", TestEcon.rng()));
        }
        assertEquals(1100, p.gold);
        assertNull(MetaRules.grantAd(p, D, "gold", "2026-09-25", TestEcon.rng()));
        assertNotNull(MetaRules.grantAd(p, D, "gold", "2026-09-26", TestEcon.rng()));
        assertEquals(1L, p.adCounts.get("gold"));
        assertEquals(4, MetaRules.grantAd(p, D, "free_box", "2026-09-26", TestEcon.rng()).size());
        assertEquals(100, p.diamonds); // 공짜
        assertNull(MetaRules.grantAd(p, D, "free_box", "2026-09-26", TestEcon.rng()));
        assertNull(MetaRules.grantAd(p, D, "nope", "2026-09-26", TestEcon.rng()));
        // 266 §1: 보상 2배는 하루 3번 (285) (횟수만, 지급은 applyReward·grantCards)
        for (int i = 0; i < 3; i++) {
            assertEquals(List.of(), MetaRules.grantAd(p, D, "double_reward", "2026-09-26", TestEcon.rng()));
        }
        assertNull(MetaRules.grantAd(p, D, "double_reward", "2026-09-26", TestEcon.rng()), "네 번째는 거절");
        assertEquals(List.of(), MetaRules.grantAd(p, D, "double_reward", "2026-09-27", TestEcon.rng()), "다음 날 다시");
    }

    @Test
    void doubleCardsCopiesAllMatchCards() {
        // 266 §1: 판 카드 전부(유니크 포함)를 같은 수·순서로, 전설·모르는 id·카드 아닌 항목은 뺀다
        String common = D.unitsOfGrade(0).get(0).id();
        String rare = D.unitsOfGrade(2).get(0).id();
        String unique = D.unitsOfGrade(3).get(0).id();
        String legend = D.unitsOfGrade(4).get(0).id();
        List<Map<String, Object>> cards = List.of(
                Map.of("kind", "cards", "amount", 3L, "unit_id", rare),
                Map.of("kind", "cards", "amount", 2L, "unit_id", unique),
                Map.of("kind", "cards", "amount", 4L, "unit_id", common),
                Map.of("kind", "cards", "amount", 1L, "unit_id", "nope"),
                Map.of("kind", "cards", "amount", 1L, "unit_id", legend),
                Map.of("kind", "gold", "amount", 200L));
        assertEquals(List.of(
                Map.of("kind", "cards", "amount", 3L, "unit_id", rare),
                Map.of("kind", "cards", "amount", 2L, "unit_id", unique),
                Map.of("kind", "cards", "amount", 4L, "unit_id", common)), MetaRules.doubleCards(D, cards));
        assertEquals(List.of(), MetaRules.doubleCards(D, List.of()));
    }

    @Test
    void productsOnceAndRepeatable() {
        ProfileDoc p = ProfileDoc.start(D);
        assertTrue(MetaRules.grantProduct(p, D, "ad_free", EPOCH, TestEcon.rng()));
        assertTrue(p.adFree);
        assertFalse(MetaRules.canBuy(p, D, "ad_free", EPOCH));
        assertFalse(MetaRules.grantProduct(p, D, "ad_free", EPOCH, TestEcon.rng()));
        assertTrue(MetaRules.grantProduct(p, D, "starter_pack", EPOCH, TestEcon.rng()));
        assertEquals(700, p.diamonds); // 광고 제거 300 (215 §2-3) + 스타터 400
        assertEquals(3500, p.gold);
        assertEquals(10, p.facilityShards.values().stream().mapToLong(Long::longValue).sum());
        String before = json(p);
        assertFalse(MetaRules.grantProduct(p, D, "starter_pack", EPOCH, TestEcon.rng()));
        assertEquals(before, json(p));
        assertTrue(MetaRules.grantProduct(p, D, "pass_premium", EPOCH, TestEcon.rng()));
        assertFalse(MetaRules.canBuy(p, D, "pass_premium", EPOCH));
        assertTrue(MetaRules.canBuy(p, D, "pass_premium", EPOCH + SEASON));
        assertTrue(MetaRules.grantProduct(p, D, "diamonds_s", EPOCH, TestEcon.rng()));
        assertTrue(MetaRules.grantProduct(p, D, "diamonds_s", EPOCH, TestEcon.rng()));
        assertEquals(940, p.diamonds);
        assertFalse(MetaRules.canBuy(p, D, "nope", EPOCH));
    }

    @Test
    void slotMetaFromProfile() {
        ProfileDoc p = ProfileDoc.start(D);
        p.facilityLevels.put("cleanroom_filter", 4L);
        p.unitLevels.put("silicon", 3L);
        MetaRules.SlotMeta s = MetaRules.slotMeta(p, D, EPOCH);
        assertEquals(1, s.facilityBonus()); // ceil(4 / 5)
        assertEquals(2, s.maxSpeed());
        assertEquals(Map.of("silicon", 3L), s.unitLevels());
        assertEquals(Map.of("cleanroom_filter", 4L), s.relicLevels()); // 151 §3
        p.facilityLevels.put("cleanroom_filter", 5L);
        assertEquals(Map.of("cleanroom_filter", 4L), s.relicLevels()); // 사본
    }

    @Test
    void emoteRewardAndDuplicate() {
        // 185 §3-1: 처음이면 프로필에, 가졌으면 dup 다이아
        ProfileDoc p = ProfileDoc.start(D);
        JsonNode it = MetaRules.passReward(D, 15, true);
        assertEquals(List.of(Map.of("kind", "emote", "id", "cheer")), MetaRules.grantItem(p, D, it, TestEcon.rng()));
        assertEquals(List.of("cheer"), p.emotes);
        long d0 = p.diamonds;
        assertEquals(List.of(Map.of("kind", "diamonds", "amount", 100L)), MetaRules.grantItem(p, D, it, TestEcon.rng()));
        assertEquals(d0 + 100, p.diamonds);
        assertEquals(List.of("cheer"), p.emotes);
    }

    @Test
    void finalBundleGrantsAll() {
        // 185 §3-2: 전설 상자(확정 골드·전설 카드·코어·유니크 + 뽑기 6, 293 §4) + 골드 5000 + 다이아 150 + 이모트
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 3000);
        p.passPremium = true;
        long g0 = p.gold;
        long d0 = p.diamonds;
        List<Map<String, Object>> got = MetaRules.claimPass(p, D, now, 30, true, TestEcon.rng());
        assertEquals(10 + 3, got.size());
        assertEquals(Map.of("kind", "emote", "id", "crown"), got.get(got.size() - 1));
        assertTrue(p.gold >= g0 + 5000);
        assertEquals(d0 + 150, p.diamonds);
        assertTrue(p.emotes.contains("crown"));
    }

    @Test
    void finalBundleOwnedEmoteGivesDup() {
        // 185 §3-1: 묶음 안 이모트를 이미 가졌으면 dup 다이아 200 (묶음 다이아 150과 따로)
        long now = EPOCH + 100;
        ProfileDoc p = ProfileDoc.start(D);
        MetaRules.addXp(p, D, now, 3000);
        p.passPremium = true;
        p.emotes.add("crown");
        long d0 = p.diamonds;
        List<Map<String, Object>> got = MetaRules.claimPass(p, D, now, 30, true, TestEcon.rng());
        assertEquals(d0 + 350, p.diamonds);
        assertEquals(List.of("crown"), p.emotes);
        for (Map<String, Object> it : got) {
            assertNotEquals("emote", it.get("kind"));
        }
    }

    @Test
    void freeTrackUnchanged() {
        // 185 §2-1: 무료 줄은 9y 전과 같다
        String[] kinds = {"gold", "cards", "gold", "diamonds", "box"};
        for (int t = 1; t <= 30; t++) {
            String want = t == 20 ? "cores" : t % 10 == 0 ? "cards" : kinds[(t - 1) % 5]; // 293 §4
            assertEquals(want, MetaRules.passReward(D, t, false).get("kind").asString(), "무료 " + t);
        }
    }

    // ---- 판 보상 카드 (213) ----

    @Test
    void cardCount() {
        assertEquals(20, MetaRules.cardCount(D, MetaRules.OUTCOME_WIN, 30, true), "(12 + 5) × 1.2");
        assertEquals(8, MetaRules.cardCount(D, 2, 20, false));
        assertEquals(0, MetaRules.cardCount(D, 2, 0, true));
        assertEquals(4, MetaRules.cardCount(D, MetaRules.OUTCOME_NONE, 10, false), "포기: 깬 웨이브를 넘긴다");
    }

    private static long total(List<Map<String, Object>> items) {
        return items.stream().mapToLong(it -> (Long) it.get("amount")).sum();
    }

    @Test
    void pickCardsMergedNoLegend() {
        RandomGenerator rng = new java.util.SplittableRandom(7);
        List<Map<String, Object>> items = MetaRules.pickCards(D, 300, List.of("gaming_pc"), rng);
        assertEquals(300, total(items));
        java.util.Set<Object> seen = new java.util.HashSet<>();
        for (Map<String, Object> it : items) {
            assertEquals("cards", it.get("kind"));
            assertTrue(seen.add(it.get("unit_id")), "같은 유닛은 합친다");
            assertTrue(D.unit((String) it.get("unit_id")).grade() < MetaRules.LEGENDARY, "전설 없음 (쓴 유닛이 전설이어도)");
        }
        assertEquals(List.of(), MetaRules.pickCards(D, 0, List.of(), rng));
        long mine = MetaRules.pickCards(D, 1000, List.of("transistor", "nope"), new java.util.SplittableRandom(11)).stream()
                .filter(it -> "transistor".equals(it.get("unit_id"))).mapToLong(it -> (Long) it.get("amount")).sum();
        assertTrue(mine >= 550 && mine <= 700, "60% + 우연히: " + mine);
    }

    /** 217 §2~§4: 하루 한 번, 빠져도 이어짐, 7일 뒤 1일 */
    @Test
    void claimAttendanceCycle() {
        ProfileDoc p = ProfileDoc.start(D);
        RandomGenerator rng = TestEcon.rng();
        long g0 = p.gold;
        assertEquals(List.of(Map.of("kind", "gold", "amount", 500L)), MetaRules.claimAttendance(p, D, "2026-09-01", rng));
        assertEquals(g0 + 500, p.gold);
        assertEquals("2026-09-01", p.attendanceDay);
        assertEquals(1L, p.attendanceCount);
        assertNull(MetaRules.claimAttendance(p, D, "2026-09-01", rng), "같은 날 두 번째");
        assertEquals(1L, p.attendanceCount);
        long d0 = p.diamonds;
        assertEquals(List.of(Map.of("kind", "diamonds", "amount", 10L)), MetaRules.claimAttendance(p, D, "2026-09-05", rng),
                "빠진 날이 있어도 다음 칸");
        assertEquals(d0 + 10, p.diamonds);
        for (String d : List.of("06", "07", "08", "09")) {
            assertNotNull(MetaRules.claimAttendance(p, D, "2026-09-" + d, rng));
        }
        List<Map<String, Object>> seventh = MetaRules.claimAttendance(p, D, "2026-09-10", rng);
        // 293 §4: 7일째 = 전설 카드 3 + 코어 2 + 일반 상자
        assertEquals(MetaRules.LEGENDARY, D.unit((String) seventh.get(0).get("unit_id")).grade());
        assertEquals(3L, seventh.get(0).get("amount"));
        assertEquals(Map.of("kind", "cores", "amount", 2L), seventh.get(1));
        assertTrue(seventh.size() > 1, "상자 내용");
        assertEquals(7L, p.attendanceCount);
        assertEquals(List.of(Map.of("kind", "gold", "amount", 500L)), MetaRules.claimAttendance(p, D, "2026-09-11", rng),
                "7일째 뒤 1일째");
        p.attendanceCount = -3;
        assertNotNull(MetaRules.claimAttendance(p, D, "2026-09-12", rng), "잘못된 값에서 멈추지 않는다");
    }

    /** 335 §1·§2: 깬 웨이브 이하이고 아직 안 받은 단계를 차례로, 꼬리표, 한 번씩 */
    @Test
    void milestoneItemsOncePerStep() {
        ProfileDoc p = ProfileDoc.start(D);
        RandomGenerator rng = new java.util.SplittableRandom(5);
        long d0 = p.diamonds;
        long c0 = p.cores;
        assertEquals(List.of(), MetaRules.milestoneItems(p, D, 4, rng), "5웨이브 전");
        assertEquals(0, p.milestoneWave);
        List<Map<String, Object>> got = MetaRules.milestoneItems(p, D, 12, rng);
        assertEquals(List.of(5L, 10L), MetaRules.milestonesOf(got));
        assertEquals(10, p.milestoneWave);
        assertEquals(d0 + 60, p.diamonds);
        long cards = 0;
        for (Map<String, Object> it : got) {
            assertTrue(it.containsKey(MetaRules.MILESTONE));
            if ("cards".equals(it.get("kind"))) {
                long want = Long.valueOf(10).equals(it.get(MetaRules.MILESTONE)) ? MetaRules.LEGENDARY : 0;
                assertEquals(want, D.unit((String) it.get("unit_id")).grade());
                assertEquals(it.get("amount"), p.cardCount((String) it.get("unit_id")));
                cards += (Long) it.get("amount");
            }
        }
        assertEquals(6, cards, "커먼 5 + 전설 1");
        assertEquals(List.of(), MetaRules.milestoneItems(p, D, 12, rng), "같은 곳까지 다시");
        assertEquals(List.of(15L, 20L, 25L, 30L, 35L, 40L, 45L, 50L),
                MetaRules.milestonesOf(MetaRules.milestoneItems(p, D, 50, rng)));
        assertEquals(50, p.milestoneWave);
        assertEquals(d0 + 600, p.diamonds);
        assertEquals(c0 + 3, p.cores);
        assertEquals(List.of(), MetaRules.milestoneItems(p, D, 50, rng));
        // 답에는 항목의 꼬리표에서 단계를 뽑는다
        assertEquals(List.of(5L, 10L), new MetaRules.Reward(1, 2, 0, got, false).toMap().get("milestones"));
        // 표의 끝 단계는 웨이브 수를 넘지 않는다 (넘으면 못 받는 단계)
        JsonNode table = D.matchRewards().get("milestones");
        long prev = 0;
        for (JsonNode step : table) {
            assertTrue(step.get("wave").longValue() > prev, "오름차순");
            prev = step.get("wave").longValue();
        }
        assertEquals(50, prev);
    }

    @Test
    void firstWinItemsOncePerDay() {
        ProfileDoc p = ProfileDoc.start(D);
        RandomGenerator rng = new java.util.SplittableRandom(3);
        assertEquals(List.of(), MetaRules.firstWinItems(p, D, false, "2026-09-27", rng), "진 판");
        assertEquals("", p.firstWinDay);
        long g0 = p.gold;
        List<Map<String, Object>> items = MetaRules.firstWinItems(p, D, true, "2026-09-27", rng);
        assertFalse(items.isEmpty());
        assertEquals("2026-09-27", p.firstWinDay);
        long cards = 0;
        for (Map<String, Object> it : items) {
            assertTrue(List.of("gold", "cards").contains(it.get("kind")), "전설·코어 없음");
            if ("cards".equals(it.get("kind"))) {
                cards += (Long) it.get("amount");
                assertTrue(D.unit((String) it.get("unit_id")).grade() <= 2);
            }
        }
        assertTrue(p.gold > g0 || cards > 0);
        assertEquals(List.of(), MetaRules.firstWinItems(p, D, true, "2026-09-27", rng), "같은 날");
        assertFalse(MetaRules.firstWinItems(p, D, true, "2026-09-28", rng).isEmpty(), "다음 날");
    }

    @Test
    void rewardMapHasItemsAndFirstWin() {
        MetaRules.Reward r = new MetaRules.Reward(1, 2, 3).withItems(List.of(Map.of("kind", "cards", "amount", 1L, "unit_id", "silicon")), true);
        Map<String, Object> m = r.toMap();
        assertEquals(List.of(Map.of("kind", "cards", "amount", 1L, "unit_id", "silicon")), m.get("items"));
        assertEquals(true, m.get("first_win"));
        assertEquals(r.items(), MetaRules.boostReward(ProfileDoc.start(D), D, r).items(), "유물 보너스가 카드를 지우지 않는다");
        assertEquals(true, MetaRules.firstMatchBonus(ProfileDoc.start(D), D, "d", r).firstWin());
    }

    /** 224 §3-5: 웨이브에 이르는 최소 틱 (waves.json, WaveSystem의 협동 두 루프 스케줄) */
    @Test
    void waveReachTicks() {
        MetaData d = TestEcon.DATA;
        org.junit.jupiter.api.Assertions.assertEquals(0, d.waveReachTicks(1));
        org.junit.jupiter.api.Assertions.assertEquals(1103, d.waveReachTicks(2), "30마리 × 38틱 간격: 1102 + 1 < 1200 (333: 1웨이브 절반)");
        org.junit.jupiter.api.Assertions.assertEquals(51126, d.waveReachTicks(50)); // 285: 엘리트 수를 줄여 W50까지 조금 빨라짐, 333: 1·2웨이브 절반
        org.junit.jupiter.api.Assertions.assertEquals(0, d.waveReachTicks(99));
        org.junit.jupiter.api.Assertions.assertEquals(50, d.waveCount());
        org.junit.jupiter.api.Assertions.assertEquals(java.util.List.of(10, 20, 30, 40, 50), d.bossWaves());
    }
}
