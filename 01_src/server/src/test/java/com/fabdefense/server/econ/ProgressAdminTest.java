package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.BadRequest;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.MemoryAccountStore;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/** 구현사항 295 §3: 운영자 진행 초기화·프리셋 — 남기는 것·처음으로 가는 것, 잠금·rev, 밀어 주기 */
class ProgressAdminTest {
    static final ObjectMapper JSON = JsonMapper.builder().build();
    static final ProgressPresets PRESETS = ProgressPresets.load(TestEcon.DATA);

    MemoryAccountStore store;
    long now;
    Economy eco;
    FakeClient c;
    List<Object[]> pushed;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        now = EconomyTest.START_MS;
        newEconomy();
    }

    void newEconomy() {
        EconProperties props = TestEcon.props();
        eco = new Economy(store, TestEcon.DATA, TestEcon.rng(), () -> now,
                new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, EconomyTest.HASH)),
                new FakeReceiptVerifier(props.fakeReceipts()), Runnable::run, props, TestEcon.audit(0, 0));
        pushed = new ArrayList<>();
        eco.onProfilePush((account, msg) -> pushed.add(new Object[] {account, msg}));
        c = new FakeClient();
    }

    void buy(String product, int n) {
        Map<String, Object> r = EconomyTest.send(eco, c, "A", "{'id':" + n + ",'op':'purchase','product':'" + product
                + "','receipt':'fake:" + product + ":" + n + "'}");
        assertEquals(true, r.get("ok"), String.valueOf(r));
    }

    ProfileDoc doc() {
        return ProfileDoc.fromJson(JSON.readTree(store.profiles.get("A").data()));
    }

    void edit(Consumer<ProfileDoc> fn) {
        AccountStore.StoredProfile sp = store.profiles.get("A");
        ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(sp.data()));
        fn.accept(p);
        store.profiles.put("A", new AccountStore.StoredProfile(sp.rev(), JSON.writeValueAsString(p.toMap())));
    }

    /** 결제 셋 + 진행을 쌓은 계정 */
    void grownAccount() {
        store.createAccount("A", "h", 1);
        buy("ad_free", 1);
        buy("starter_pack", 2);
        buy("pass_premium", 3);
        edit(p -> {
            p.gold = 123_456;
            p.diamonds = 7_777;
            p.cores = 55;
            p.unitLevels.put("silicon", 12L);
            p.unitLevels.put("gaming_pc", 14L);
            p.cards.put("silicon", 40L);
            p.cards.put("gaming_pc", 9L);
            p.facilityLevels.put("cleanroom_filter", 7L);
            p.facilityShards.put("chiller", 3L);
            p.passXp = 2_000;
            p.claimedFree.add(1L);
            p.claimedPremium.add(1L);
            p.emotes.add("go");
            p.mailClaimed.add("m1");
            p.tutorialRewarded = true;
            p.nickIntroSeen = true;
            p.attendanceCount = 40;
            p.attendanceDay = "2026-10-04";
            p.firstWinDay = "2026-10-04";
            p.milestoneWave = 20;
            p.wafers = 3;
            p.waferAt = now / 1000;
        });
    }

    @Test
    void resetKeepsEntitlementsIdentityAndPurchases() {
        grownAccount();
        ProfileDoc before = doc();
        long rev = store.profiles.get("A").rev();
        int purchases = store.purchasesOf("A", 100).size();

        Economy.Rewritten r = eco.adminReset("A");

        assertEquals(rev + 1, r.rev());
        assertEquals(rev + 1, store.profiles.get("A").rev(), "같은 rev 길 (조건부 저장)");
        ProfileDoc p = doc();
        // 처음으로
        assertEquals(500, p.gold);
        assertEquals(100, p.diamonds);
        assertEquals(0, p.cores);
        assertTrue(p.unitLevels.isEmpty());
        assertTrue(p.cards.isEmpty());
        assertTrue(p.facilityLevels.isEmpty());
        assertTrue(p.facilityShards.isEmpty());
        assertEquals(0, p.passXp);
        assertTrue(p.claimedFree.isEmpty());
        assertTrue(p.claimedPremium.isEmpty());
        assertEquals(0, p.attendanceCount);
        assertEquals(-1, p.wafers, "웨이퍼 가득");
        // 남김: 결제 권리
        assertTrue(p.adFree);
        assertTrue(p.starterPackBought);
        assertTrue(p.passPremium, "이번 시즌 프리미엄은 그대로");
        assertEquals(before.passSeason, p.passSeason);
        assertEquals(before.emotes, p.emotes);
        // 남김: 계정 표시·오늘 셈
        assertEquals(before.nickA, p.nickA);
        assertEquals(before.nickN, p.nickN);
        assertEquals(before.nickNum, p.nickNum);
        assertTrue(p.nickIntroSeen);
        assertTrue(p.tutorialRewarded, "튜토리얼 보상은 다시 받지 않는다");
        assertEquals(List.of("m1"), p.mailClaimed, "받은 우편은 다시 받지 않는다");
        assertEquals("2026-10-04", p.attendanceDay, "오늘 출석은 다시 받지 않는다");
        assertEquals("2026-10-04", p.firstWinDay);
        assertEquals(0, p.milestoneWave, "돌파 단계는 처음부터 (335)");
        // 결제 줄은 그대로
        assertEquals(purchases, store.purchasesOf("A", 100).size());
        assertEquals(3, purchases);
        // 이 노드의 연결에 profile
        assertEquals(1, pushed.size());
        assertEquals("A", pushed.get(0)[0]);
        @SuppressWarnings("unchecked")
        Map<String, Object> msg = (Map<String, Object>) pushed.get(0)[1];
        assertEquals("profile", msg.get("t"));
        assertEquals(rev + 1, msg.get("rev"));
    }

    @Test
    void resetDoesNotTouchInputAndDropsLastSeasonPremium() {
        grownAccount();
        ProfileDoc old = doc();
        String json = JSON.writeValueAsString(old.toMap());
        long next = MetaRules.seasonIndex(TestEcon.DATA, now / 1000) + 1;
        long later = TestEcon.DATA.pass().get("season_epoch").longValue()
                + next * TestEcon.DATA.pass().get("days").longValue() * 86400 + 60;
        ProfileDoc p = ProgressAdmin.reset(old, TestEcon.DATA, later);
        assertEquals(json, JSON.writeValueAsString(old.toMap()), "받은 프로필은 그대로");
        assertFalse(p.passPremium, "다음 시즌이면 지난 프리미엄은 끝");
        assertEquals(next, p.passSeason);
        assertEquals(1, p.premiumHistory.size(), "지난 시즌 받은 단계는 환불 회수용으로 남는다 (289 §6)");
    }

    @Test
    void presetsFileMatchesData() {
        assertTrue(PRESETS.dropped().isEmpty(), "presets.json이 지금 데이터와 맞지 않는다: " + PRESETS.dropped());
        assertEquals(List.of("f2p_d7", "f2p_d30", "f2p_d60", "f2p_d120", "payer_d30", "payer_d90"),
                PRESETS.list().stream().map(ProgressPresets.Preset::name).toList());
        long prev = 0;
        for (String n : List.of("f2p_d7", "f2p_d30", "f2p_d60", "f2p_d120")) {
            long sum = PRESETS.get(n).unitLevels().values().stream().mapToLong(Long::longValue).sum();
            assertTrue(sum > prev, n + " 레벨 합이 앞 프리셋보다 크다");
            prev = sum;
        }
        assertTrue(PRESETS.get("payer_d30").passPremium());
        assertFalse(PRESETS.get("f2p_d30").passPremium());
    }

    @Test
    void presetSetsProgressAndKeepsIdentity() {
        grownAccount();
        ProfileDoc before = doc();
        ProgressPresets.Preset pr = PRESETS.get("f2p_d60");
        eco.adminApplyPreset("A", pr);
        ProfileDoc p = doc();
        assertEquals(pr.gold(), p.gold);
        assertEquals(pr.diamonds(), p.diamonds);
        assertEquals(pr.cores(), p.cores);
        assertEquals(pr.unitLevels(), p.unitLevels);
        assertEquals(pr.cards(), p.cards);
        assertEquals(pr.attendanceCount(), p.attendanceCount);
        assertEquals(0, p.passXp);
        assertTrue(p.passPremium, "무과금 프리셋도 산 프리미엄은 남긴다");
        assertTrue(p.adFree);
        assertEquals(before.nickNum, p.nickNum);
        assertEquals(List.of("m1"), p.mailClaimed);
        assertEquals(3, store.purchasesOf("A", 100).size());
    }

    @Test
    void payerPresetGrantsPremiumOnFreshAccount() {
        store.createAccount("B", "h", 1);
        eco.profile("B");
        eco.adminApplyPreset("B", PRESETS.get("payer_d30"));
        ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(store.profiles.get("B").data()));
        assertTrue(p.passPremium);
        assertEquals(MetaRules.seasonIndex(TestEcon.DATA, now / 1000), p.passSeason);
        assertTrue(p.tutorialRewarded, "프리셋은 튜토리얼을 끝낸 계정");
        assertFalse(p.adFree);
        assertTrue(store.purchasesOf("B", 100).isEmpty(), "결제 줄을 만들지 않는다");
    }

    @Test
    void conflictLeavesProfileAlone() {
        grownAccount();
        String json = store.profiles.get("A").data();
        MemoryAccountStore failing = new MemoryAccountStore() {
            @Override
            public synchronized boolean putProfile(String id, long rev, String data, long t) {
                return false; // 다른 노드가 먼저 rev를 올렸다
            }
        };
        failing.profiles.putAll(store.profiles);
        store = failing;
        newEconomy();
        assertThrows(IllegalStateException.class, () -> eco.adminReset("A"));
        assertEquals(json, failing.profiles.get("A").data());
        assertTrue(pushed.isEmpty(), "저장 못 하면 밀어 주지 않는다");
    }

    @Test
    void summaryShowsGradesLegendAndPass() {
        grownAccount();
        Map<String, Object> s = eco.adminSummary("A");
        assertNotNull(s);
        assertEquals(123_456L, s.get("gold"));
        assertEquals("gaming_pc", s.get("legend_top"));
        assertEquals(14L, s.get("legend_top_level"));
        assertEquals(9L, s.get("legend_cards"));
        @SuppressWarnings("unchecked")
        List<Double> avg = (List<Double>) s.get("grade_avg");
        assertEquals(5, avg.size());
        assertTrue(avg.get(0) > 1.0);
        assertNotNull(s.get("nickname"));
        assertEquals(null, eco.adminSummary("NOPE"), "프로필이 없으면 만들지 않는다");
        assertFalse(store.profiles.containsKey("NOPE"));
    }

    @Test
    void notAGameRequest() {
        for (String op : List.of("progress_reset", "admin_reset", "preset", "reset")) {
            assertThrows(BadRequest.class,
                    () -> MetaOp.parse(TestJson.tree("{\"t\":\"meta\",\"id\":1,\"op\":\"" + op + "\"}")),
                    "게임 meta 요청으로는 닿지 않는다: " + op);
        }
    }
}
