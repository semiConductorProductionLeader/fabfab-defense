package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.Economy.RefundResult;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.BadRequest;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.Meta;
import com.fabdefense.server.game.MemoryAccountStore;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import tools.jackson.databind.JsonNode;
import java.util.List;
import java.util.Map;
import java.util.Queue;
import java.util.Set;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** 37 §9 EconomyTest: 메모리 저장소, 가짜 시계·검증기, 같은 스레드 실행기 */
class EconomyTest {
    static final long HASH = 123;
    static final String VERSION = "p7-" + HASH;
    /** 판 끝 턴: 50웨이브 승리 청구가 "너무 빠름"(224 §3-5)에 걸리지 않는 길이 */
    static final int TURNS = 30000;
    static final long START_MS = 1_790_000_000_000L;
    static final long HOUR = 3_600_000L;

    MemoryAccountStore store;
    long now;
    FakeReplayVerifier verifier;
    Queue<Runnable> pending;
    boolean manualExecutor;
    boolean rejectExecutor;
    Economy eco;
    /** null이면 가짜 영수증 확인 */
    ReceiptVerifier receipts;
    FakeClient c;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        now = START_MS;
        verifier = new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, HASH));
        pending = new ArrayDeque<>();
        eco = economy(TestEcon.props());
        c = new FakeClient();
    }

    /** 뒤 재생 설정 (224 §4-4): 기본은 표본 0, 일꾼은 손으로 (auditTick) */
    AuditProperties audit = TestEcon.audit(0, 0);

    Economy economy(EconProperties props) {
        return new Economy(store, TestEcon.DATA, TestEcon.rng(), () -> now, verifier,
                receipts != null ? receipts : new FakeReceiptVerifier(props.fakeReceipts()),
                r -> {
                    if (rejectExecutor) {
                        throw new java.util.concurrent.RejectedExecutionException("full");
                    }
                    if (manualExecutor) {
                        pending.add(r);
                    } else {
                        r.run();
                    }
                }, props, audit);
    }

    Map<String, Object> send(String account, String json) {
        return send(eco, c, account, json);
    }

    static Map<String, Object> send(Economy eco, FakeClient c, String account, String json) {
        try {
            eco.meta(c, account, VERSION, MetaOp.parse(TestJson.tree(json.replace('\'', '"'))));
        } catch (BadRequest e) {
            throw new AssertionError(e);
        }
        return c.last("meta_result");
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> data(Map<String, Object> m) {
        return (Map<String, Object>) m.get("data");
    }

    static long gold(Map<String, Object> m) {
        return (Long) data(m).get("gold");
    }

    /** 답의 reward에서 골드·경험치 키만 (213 카드 키는 따로 본다) */
    static Map<String, Object> gx(Object reward) {
        Map<String, Object> m = new java.util.LinkedHashMap<>((Map<String, Object>) reward);
        m.remove("items");
        m.remove("first_win");
        m.remove("milestones"); // 335: 돌파 단계는 따로 본다
        return m;
    }

    /** 이 판 답의 하루 첫 승리 상자 골드 (213 §4) */
    @SuppressWarnings("unchecked")
    static long boxGold(Map<String, Object> m) {
        Object items = ((Map<String, Object>) m.get("reward")).get("items");
        long g = 0;
        for (Map<String, Object> it : items == null ? List.<Map<String, Object>>of() : (List<Map<String, Object>>) items) {
            if ("gold".equals(it.get("kind"))) {
                g += (Long) it.get("amount");
            }
        }
        return g;
    }

    @SuppressWarnings("unchecked")
    static long cardsIn(Map<String, Object> m) {
        long n = 0;
        for (Map<String, Object> it : (List<Map<String, Object>>) ((Map<String, Object>) m.get("reward")).get("items")) {
            // 335: 돌파 보상 카드는 판 카드가 아니다
            if ("cards".equals(it.get("kind")) && !it.containsKey(MetaRules.MILESTONE)) {
                n += (Long) it.get("amount");
            }
        }
        return n;
    }

    /** 이 판 답의 돌파 단계 (335) */
    @SuppressWarnings("unchecked")
    static List<Long> milestonesIn(Map<String, Object> m) {
        return (List<Long>) ((Map<String, Object>) m.get("reward")).get("milestones");
    }

    long storedRev(String account) {
        return store.profiles.get(account).rev();
    }

    // ---- 프로필·재화 ----

    @Test
    void firstRequestCreatesStartProfile() {
        Map<String, Object> p = eco.profile("A");
        assertEquals("profile", p.get("t"));
        assertEquals(1L, p.get("rev"));
        assertEquals(500L, data(p).get("gold"));
        assertEquals(1, storedRev("A"));
        assertEquals(1L, eco.profile("A").get("rev"));
    }

    @Test
    void opBumpsRevAndSaves() {
        Map<String, Object> r = send("A", "{'id':7,'op':'box_open','box':'normal','n':1}");
        assertEquals(7L, r.get("id"));
        assertEquals(true, r.get("ok"));
        assertEquals(2L, r.get("rev"));
        assertEquals(40L, data(r).get("diamonds"));
        assertEquals(4, ((List<?>) r.get("items")).size()); // 골드 확정 1 + 뽑기 3
        assertEquals(2, storedRev("A"));
        assertTrue(store.profiles.get("A").data().contains("\"diamonds\":40"));
    }

    @Test
    void refusalKeepsRevAndCarriesData() {
        send("A", "{'id':1,'op':'box_open','box':'normal','n':1}");
        Map<String, Object> r = send("A", "{'id':2,'op':'box_open','box':'normal','n':1}");
        assertEquals(false, r.get("ok"));
        assertEquals("DENIED", r.get("code"));
        assertEquals(2L, r.get("rev"));
        assertEquals(40L, data(r).get("diamonds"));
        assertEquals("DENIED", send("A", "{'id':3,'op':'unit_upgrade','unit':'silicon'}").get("code"));
        assertEquals("DENIED", send("A", "{'id':4,'op':'unit_upgrade','unit':'nope'}").get("code"));
        assertEquals("DENIED", send("A", "{'id':5,'op':'facility_up','facility':'cleanroom_filter'}").get("code"));
        assertEquals("DENIED", send("A", "{'id':6,'op':'pass_claim','tier':1,'premium':false}").get("code"));
        assertEquals("DENIED", send("A", "{'id':7,'op':'box_open','box':'normal','n':10}").get("code"));
        assertEquals(2, storedRev("A"));
    }

    /** 149 §4 (9h: 다이아): 유물 뽑기 — 다이아를 내고 유물 조각. 모자라면 DENIED (아무것도 안 바뀜) */
    @Test
    @SuppressWarnings("unchecked")
    void relicDrawPaysDiamondsAndGrantsShards() {
        Map<String, Object> r = send("A", "{'id':1,'op':'relic_draw','n':10}");
        assertEquals("DENIED", r.get("code"), "시작 다이아 100 < 500");
        assertEquals(100L, (Long) data(r).get("diamonds"));
        assertEquals(1, storedRev("A"));
        setDiamonds("A", 550);
        r = send("A", "{'id':2,'op':'relic_draw','n':10}");
        assertEquals(true, r.get("ok"));
        assertEquals(50L, (Long) data(r).get("diamonds"));
        assertEquals(500L, gold(r), "골드는 안 씀");
        List<Map<String, Object>> items = (List<Map<String, Object>>) r.get("items");
        assertEquals(10, items.size());
        long total = 0;
        for (Map<String, Object> it : items) {
            assertEquals("relic_shards", it.get("kind"));
            assertNotNull(TestEcon.DATA.facility((String) it.get("facility_id")));
            total += (Long) it.get("amount");
        }
        Map<String, Long> shards = (Map<String, Long>) data(r).get("facility_shards");
        assertEquals(total, shards.values().stream().mapToLong(Long::longValue).sum());
        assertEquals("DENIED", send("A", "{'id':3,'op':'relic_draw','n':10}").get("code"));
        assertEquals(true, send("A", "{'id':4,'op':'relic_draw','n':1}").get("ok"));
        assertEquals(0L, (Long) data(c.last("meta_result")).get("diamonds"));
    }

    /** 저장된 프로필의 다이아를 바꾼다 (rev는 그대로) */
    void setDiamonds(String account, long g) {
        eco.profile(account);
        var sp = store.profiles.get(account);
        String data = sp.data().replaceFirst("\"diamonds\":\\d+", "\"diamonds\":" + g);
        store.profiles.put(account, new com.fabdefense.server.game.AccountStore.StoredProfile(sp.rev(), data));
    }

    /** 저장된 프로필의 골드를 바꾼다 (rev는 그대로) */
    void setGold(String account, long g) {
        eco.profile(account);
        var sp = store.profiles.get(account);
        String data = sp.data().replaceFirst("\"gold\":\\d+", "\"gold\":" + g);
        store.profiles.put(account, new com.fabdefense.server.game.AccountStore.StoredProfile(sp.rev(), data));
    }

    /** 저장된 프로필의 유물 레벨을 바꾼다 (rev는 그대로) */
    void setFacilityLevels(String account, String levelsJson) {
        eco.profile(account);
        var sp = store.profiles.get(account);
        String data = sp.data().replace("\"facility_levels\":{}", "\"facility_levels\":" + levelsJson);
        store.profiles.put(account, new com.fabdefense.server.game.AccountStore.StoredProfile(sp.rev(), data));
    }

    @Test
    void adGoldHasDailyLimitByKst() {
        for (int i = 0; i < 3; i++) {
            assertEquals(true, send("A", "{'id':1,'op':'ad_reward','kind':'gold'}").get("ok"));
        }
        Map<String, Object> r = send("A", "{'id':2,'op':'ad_reward','kind':'gold'}");
        assertEquals("DENIED", r.get("code"));
        assertEquals(1100L, gold(r));
        now += 24 * HOUR;
        assertEquals(1300L, gold(send("A", "{'id':3,'op':'ad_reward','kind':'gold'}")));
        assertEquals("DENIED", send("A", "{'id':4,'op':'ad_reward','kind':'nope'}").get("code"));
    }

    @Test
    void dailyBuyOncePerKstDay() {
        // START_MS = 날짜 번호 20717 (KST) → 칸 0 = tungsten
        Map<String, Object> r = send("A", "{'id':1,'op':'daily_buy','slot':0,'day':20717}");
        assertEquals(true, r.get("ok"));
        assertEquals(2L, r.get("rev"));
        assertEquals(List.of(Map.of("kind", "cards", "amount", 5L, "unit_id", "tungsten")), r.get("items"));
        assertEquals(2, storedRev("A"));
        assertTrue(store.profiles.get("A").data().contains("\"daily\""));
        r = send("A", "{'id':2,'op':'daily_buy','slot':0,'day':20717}");
        assertEquals("DENIED", r.get("code"));
        assertEquals(2L, r.get("rev"));
        assertEquals("DENIED", send("A", "{'id':3,'op':'daily_buy','slot':6,'day':20717}").get("code"));
        assertEquals("DENIED", send("A", "{'id':4,'op':'daily_buy','slot':4,'day':20717}").get("code"));
        now += 24 * HOUR;
        // 리뷰 I-1: 화면이 본 날(어제)과 서버의 날이 다르면 값을 받지 않고 거절
        r = send("A", "{'id':5,'op':'daily_buy','slot':1,'day':20717}");
        assertEquals("DENIED", r.get("code"));
        assertEquals(2L, r.get("rev"));
        assertEquals(true, send("A", "{'id':6,'op':'daily_buy','slot':0,'day':20718}").get("ok"));
    }

    /** 221 §3: daily_refresh — 본 날·본 횟수가 서버와 같을 때만 (바뀜 2: 다이아 없이 무료 1 + 광고 2 = 하루 3번, 서버는 둘을 같은 요청으로 받는다). daily_buy도 본 횟수 (없으면 0) */
    @Test
    void dailyRefreshAndBuySeen() {
        Map<String, Object> r = send("A", "{'id':1,'op':'daily_refresh','day':20717,'refresh':0}");
        assertEquals(true, r.get("ok"), String.valueOf(r));
        assertEquals(2L, r.get("rev"));
        assertEquals(1L, ((Map<?, ?>) data(r).get("daily")).get("refresh"));
        assertEquals("DENIED", send("A", "{'id':2,'op':'daily_refresh','day':20717,'refresh':0}").get("code"), "옛 횟수");
        assertEquals("DENIED", send("A", "{'id':3,'op':'daily_refresh','day':20716,'refresh':1}").get("code"), "다른 날");
        assertEquals("DENIED", send("A", "{'id':4,'op':'daily_buy','slot':1,'day':20717}").get("code"), "refresh 없음 = 0 ≠ 1");
        r = send("A", "{'id':5,'op':'daily_buy','slot':1,'day':20717,'refresh':1}");
        assertEquals(true, r.get("ok"));
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> items = (List<Map<String, Object>>) r.get("items");
        String unit = (String) MetaRules.dailyOffers(TestEcon.DATA, 20717, 1).get(1).get("unit_id");
        assertEquals(unit, items.get(0).get("unit_id"), "새 품목");
        setDiamonds("A", 0);
        r = send("A", "{'id':6,'op':'daily_refresh','day':20717,'refresh':1}");
        assertEquals(true, r.get("ok"), "다이아 0이어도 (광고 차례)");
        assertEquals(0L, data(r).get("diamonds"));
        assertEquals(true, send("A", "{'id':7,'op':'daily_refresh','day':20717,'refresh':2}").get("ok"));
        assertEquals("DENIED", send("A", "{'id':8,'op':'daily_refresh','day':20717,'refresh':3}").get("code"), "하루 3번");
        assertEquals("DENIED", send("A", "{'id':9,'op':'ad_reward','kind':'shop_refresh'}").get("code"),
                "ad_reward로는 새로 고치지 않는다");
    }

    @Test
    void biggestDiamondBundle() {
        Map<String, Object> r = send("A", "{'id':1,'op':'purchase','product':'diamonds_xxl','receipt':'fake:diamonds_xxl:1'}");
        assertEquals(true, r.get("ok"));
        assertEquals(7900L, data(r).get("diamonds"));
    }

    @Test
    @SuppressWarnings("unchecked")
    void starterPackPurchaseTellsWhichFacility() {
        // 175 리뷰 I-1: 무작위 설비 부품 — 어느 설비인지 결과에 있다
        Map<String, Object> r = send("A", "{'id':1,'op':'purchase','product':'starter_pack','receipt':'fake:starter_pack:1'}");
        assertEquals(true, r.get("ok"));
        List<Map<String, Object>> items = (List<Map<String, Object>>) r.get("items");
        Map<String, Object> shard = items.stream().filter(it -> "relic_shards".equals(it.get("kind"))).findFirst().orElseThrow();
        assertEquals(10L, shard.get("amount"));
        assertNotNull(shard.get("facility_id"));
        assertEquals(3, items.size(), "다이아·골드·부품");
    }

    @Test
    void purchaseWithFakeReceipt() {
        Map<String, Object> r = send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_s:1'}");
        assertEquals(true, r.get("ok"));
        assertEquals(220L, data(r).get("diamonds"));
        // 175 리뷰 I-1: 받은 것을 돌려준다
        assertEquals(List.of(Map.of("kind", "diamonds", "amount", 120L)), r.get("items"));
        // 같은 영수증 다시 = 지급 없이 ok (받은 것 없음)
        r = send("A", "{'id':2,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_s:1'}");
        assertEquals(true, r.get("ok"));
        assertEquals(220L, data(r).get("diamonds"));
        assertEquals(List.of(), r.get("items"));
        assertEquals(2L, r.get("rev"));
        // 다른 계정 영수증 (215 §6-5: RECEIPT_USED — 기기는 거래를 끝낸다)
        assertEquals("RECEIPT_USED",
                send("B", "{'id':3,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_s:1'}").get("code"));
        // 상품 다름
        assertEquals("RECEIPT_INVALID",
                send("A", "{'id':4,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_m:2'}").get("code"));
        assertEquals("RECEIPT_INVALID",
                send("A", "{'id':5,'op':'purchase','product':'diamonds_s','receipt':'real-receipt'}").get("code"));
    }

    @Test
    void oncePurchaseRefusedWithoutRecording() {
        assertEquals(true, send("A", "{'id':1,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}").get("ok"));
        Map<String, Object> r = send("A", "{'id':2,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:2'}");
        assertEquals("DENIED", r.get("code"));
        assertNull(store.purchaseAccount("fake:ad_free:2"));
    }

    static boolean adFree(Map<String, Object> m) {
        return Boolean.TRUE.equals(data(m).get("ad_free"));
    }

    static long diamonds(Map<String, Object> m) {
        return ((Number) data(m).get("diamonds")).longValue();
    }

    /** 323 §2: 다른 계정에서 광고 건너뛰기 복원 → 지금 계정으로 옮김 (다이아 없음), 앞 계정은 꺼짐 */
    @Test
    void adFreeRestoreMovesToRestoringAccount() {
        List<String> pushed = new ArrayList<>();
        eco.onProfilePush((acc, msg) -> pushed.add(acc));
        String buy = "{'id':1,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}";
        Map<String, Object> a = send("A", buy);
        assertEquals(true, a.get("ok"));
        assertTrue(adFree(a));
        long aDia = diamonds(a);
        long bDia = diamonds(eco.profile("B"));
        Map<String, Object> b = send("B", buy);
        assertEquals(true, b.get("ok"));
        assertEquals(true, b.get("moved"));
        assertNull(b.get("dup"));
        assertEquals(List.of(), b.get("items"));
        assertTrue(adFree(b));
        assertEquals(bDia, diamonds(b), "다이아는 다시 주지 않는다");
        assertEquals("B", store.purchaseAccount("fake:ad_free:1"));
        Map<String, Object> pa = eco.profile("A");
        assertFalse(adFree(pa), "앞 계정은 꺼짐");
        assertEquals(aDia, diamonds(pa), "앞 계정 다이아는 그대로");
        assertEquals(List.of("A"), pushed, "앞 계정 연결에 profile");
        // 다시 보냄 = dup, A가 다시 복원하면 A로 돌아온다
        assertEquals(true, send("B", buy).get("dup"));
        Map<String, Object> back = send("A", buy);
        assertEquals(true, back.get("moved"));
        assertTrue(adFree(back));
        assertEquals(aDia, diamonds(back));
        assertFalse(adFree(eco.profile("B")));
    }

    /** 323 §1: 소모 상품·회수된 줄·이미 가진 계정은 옮기지 않는다 */
    @Test
    void restoreMovesOnlyLiveNonConsumables() {
        send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_s:1'}");
        assertEquals("RECEIPT_USED",
                send("B", "{'id':2,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_s:1'}").get("code"));
        // 회수된 광고 건너뛰기
        send("A", "{'id':3,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}");
        assertEquals(RefundResult.REVOKED, eco.revokePurchase("fake:ad_free:1", "apple_refund"));
        Map<String, Object> r = send("C", "{'id':4,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}");
        assertEquals("RECEIPT_USED", r.get("code"));
        assertFalse(adFree(r));
        assertEquals("A", store.purchaseAccount("fake:ad_free:1"));
        // D가 자기 것으로 이미 가졌다 → 옮기지 않고 dup, E 것은 그대로
        send("E", "{'id':5,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:5'}");
        send("D", "{'id':6,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:6'}");
        r = send("D", "{'id':7,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:5'}");
        assertEquals(true, r.get("dup"));
        assertEquals("E", store.purchaseAccount("fake:ad_free:5"));
        assertTrue(adFree(eco.profile("E")));
    }

    /** 323 §0: 지운 계정의 줄도 옮긴다. 앞 계정에 다른 살아 있는 줄이 있으면 그대로 둔다 */
    @Test
    void restoreMovesFromDeletedAndKeepsOtherOwnPurchase() {
        store.createAccount("A", "h", now);
        send("A", "{'id':1,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}");
        store.deleteAccount("A", now);
        assertEquals(AccountStore.DELETED_ACCOUNT, store.purchaseAccount("fake:ad_free:1"));
        Map<String, Object> r = send("B", "{'id':2,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}");
        assertEquals(true, r.get("moved"));
        assertTrue(adFree(r));
        assertEquals("B", store.purchaseAccount("fake:ad_free:1"));
        // C가 두 번 샀다(다른 스토어 계정): 하나를 옮겨 가도 C는 그대로
        send("C", "{'id':3,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:3'}");
        store.addPurchase("fake:ad_free:4", "C", "ad_free", now);
        assertEquals(true, send("D", "{'id':4,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:3'}")
                .get("moved"));
        assertTrue(adFree(eco.profile("C")));
    }

    /** 323 §1: 영수증만으로 거래 키를 알아도(구글) 다른 계정의 비소모 상품은 스토어에 묻는다. 틀리면 아무것도 안 바뀜 */
    @Test
    void knownReceiptMoveStillAsksStore() {
        String[] verdict = {"OK"};
        int[] asked = {0};
        receipts = new ReceiptVerifier() {
            @Override
            public Verdict verify(String product, String receipt) {
                asked[0]++;
                return verdict[0].equals("OK") ? Verdict.ok("google:" + receipt, "google") : Verdict.INVALID;
            }

            @Override
            public String knownTxKey(String receipt) {
                return "google:" + receipt;
            }
        };
        eco = economy(TestEcon.props());
        assertEquals(true, send("A", "{'id':1,'op':'purchase','product':'ad_free','receipt':'t1'}").get("ok"));
        assertEquals(1, asked[0]);
        assertEquals(true, send("A", "{'id':2,'op':'purchase','product':'ad_free','receipt':'t1'}").get("dup"));
        assertEquals(1, asked[0], "같은 계정 다시는 묻지 않는다");
        verdict[0] = "INVALID";
        Map<String, Object> r = send("B", "{'id':3,'op':'purchase','product':'ad_free','receipt':'t1'}");
        assertEquals("RECEIPT_INVALID", r.get("code"));
        assertEquals(2, asked[0]);
        assertEquals("A", store.purchaseAccount("google:t1"));
        assertTrue(adFree(eco.profile("A")));
        verdict[0] = "OK";
        assertEquals(true, send("B", "{'id':4,'op':'purchase','product':'ad_free','receipt':'t1'}").get("moved"));
        assertEquals(3, asked[0]);
        assertEquals("B", store.purchaseAccount("google:t1"));
    }

    /** 323 §2: 옮기기는 결제 슬랙에 가지 않는다 (새 매출이 아니다) */
    @Test
    void moveIsNotReportedAsSale() {
        List<String> sales = new ArrayList<>();
        eco.onPurchase(e -> sales.add(e.account()));
        send("A", "{'id':1,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}");
        send("B", "{'id':2,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}");
        assertEquals(List.of("A"), sales);
    }

    /** 215 §6-5: 같은 계정 두 번 = dup, 스토어 확인 못 함 = VERIFY_UNAVAILABLE·기록 없음 */
    @Test
    void storeVerdictsMapToCodes() {
        String[] next = {"OK"};
        receipts = (product, receipt) -> switch (next[0]) {
            case "OK" -> ReceiptVerifier.Verdict.ok("apple:" + receipt.length());
            case "UNAVAILABLE" -> ReceiptVerifier.Verdict.UNAVAILABLE;
            default -> ReceiptVerifier.Verdict.INVALID;
        };
        eco = economy(TestEcon.props());
        // 긴 영수증(StoreKit JWS는 수 KB)도 받는다
        String jws = "apple:" + "x".repeat(8000);
        Map<String, Object> r = send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'" + jws + "'}");
        assertEquals(true, r.get("ok"));
        assertNull(r.get("dup"));
        assertEquals("A", store.purchaseAccount("apple:8006"));
        r = send("A", "{'id':2,'op':'purchase','product':'diamonds_s','receipt':'" + jws + "'}");
        assertEquals(true, r.get("ok"));
        assertEquals(true, r.get("dup"), "이미 이 계정에 지급됨: 기기는 거래를 끝낸다");
        assertEquals(List.of(), r.get("items"));
        assertEquals("RECEIPT_USED",
                send("B", "{'id':3,'op':'purchase','product':'diamonds_s','receipt':'" + jws + "'}").get("code"));
        next[0] = "UNAVAILABLE";
        assertEquals("VERIFY_UNAVAILABLE",
                send("A", "{'id':4,'op':'purchase','product':'diamonds_m','receipt':'apple:yy'}").get("code"));
        assertNull(store.purchaseAccount("apple:8"));
        next[0] = "INVALID";
        assertEquals("RECEIPT_INVALID",
                send("A", "{'id':5,'op':'purchase','product':'diamonds_m','receipt':'apple:yy'}").get("code"));
    }

    /** 215 §6-5: 확인과 저장 사이에 다른 계정이 같은 거래를 넣었다 → 지급도 저장도 없이 RECEIPT_USED */
    @Test
    void purchaseRaceSavesNothing() {
        receipts = (product, receipt) -> ReceiptVerifier.Verdict.ok("google:t");
        eco = economy(TestEcon.props());
        long d = ((Number) data(eco.profile("A")).get("diamonds")).longValue();
        store.purchases.put("google:t", "B");
        store.hidePurchases = true;
        Map<String, Object> r = send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'google:t'}");
        assertEquals("RECEIPT_USED", r.get("code"));
        store.hidePurchases = false;
        assertEquals("B", store.purchaseAccount("google:t"));
        assertEquals(d, ((Number) data(eco.profile("A")).get("diamonds")).longValue(), "지급 없음");
        assertEquals(d, ((Number) data(r).get("diamonds")).longValue(), "답의 프로필도 처음 그대로");
    }

    @Test
    void fakeReceiptsOffRefusesAll() {
        EconProperties p = TestEcon.props();
        eco = economy(new EconProperties(p.dataDir(), p.godotBin(), p.clientDir(), p.verifyTimeoutMs(),
                p.verifyThreads(), p.minTurnMs(), p.resultTtlMs(), false, p.adDayOffsetMinutes(), p.verifyQueue(),
                p.maxVerifyPerAccount(), p.maxOpenSolo()));
        assertEquals("RECEIPT_INVALID",
                send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'fake:diamonds_s:1'}").get("code"));
    }

    @Test
    void matchMetaFromServerProfile() {
        eco.profile("A");
        String data = store.profiles.get("A").data().replace("\"facility_levels\":{}",
                "\"facility_levels\":{\"cleanroom_filter\":6}").replace("\"unit_levels\":{}",
                "\"unit_levels\":{\"silicon\":4}");
        store.profiles.put("A", new com.fabdefense.server.game.AccountStore.StoredProfile(1, data));
        Meta a = eco.matchMeta("A");
        assertEquals(new Meta(2, 2, Map.of("silicon", 4), Map.of("cleanroom_filter", 6), a.nickname()), a);
        Meta b = eco.matchMeta("B");
        assertEquals(new Meta(0, 2, Map.of(), Map.of(), b.nickname()), b);
        // 272 §3-2: 판 값에 프로필 닉네임
        Map<String, Object> nick = nickOf(store.profiles.get("A").data());
        assertEquals(List.of(nick.get("a"), nick.get("n"), nick.get("num")), a.nickname());
        assertNotNull(b.nickname());
    }

    // ---- 닉네임 (272) ----

    @SuppressWarnings("unchecked")
    static Map<String, Object> nickOf(String json) {
        JsonNode n = TestJson.tree(json).get("nickname");
        if (n == null) {
            return null;
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("a", n.get("a").longValue());
        m.put("n", n.get("n").longValue());
        m.put("num", n.get("num").longValue());
        return m;
    }

    @Test
    void newProfileHasNickname() {
        Map<String, Object> m = eco.profile("A");
        Map<String, Object> nick = (Map<String, Object>) data(m).get("nickname");
        assertNotNull(nick);
        Nicknames words = TestEcon.DATA.nicknames();
        assertTrue(words.valid((Long) nick.get("a"), (Long) nick.get("n")));
        long num = (Long) nick.get("num");
        assertTrue(num >= 0 && num <= Nicknames.NUM_MAX);
        assertEquals(1L, m.get("rev"));
    }

    @Test
    void oldProfileGetsNicknameOnRead() {
        eco.profile("A");
        String old = store.profiles.get("A").data().replaceAll(",\"nickname\":\\{[^}]*\\}", "");
        assertNull(nickOf(old));
        store.profiles.put("A", new AccountStore.StoredProfile(5, old));
        Map<String, Object> m = eco.profile("A");
        assertEquals(6L, m.get("rev"));
        assertEquals(6L, storedRev("A"));
        Map<String, Object> nick = nickOf(store.profiles.get("A").data());
        assertNotNull(nick);
        assertEquals(nick, data(m).get("nickname"));
        // 다음 읽기는 그대로
        Map<String, Object> again = eco.profile("A");
        assertEquals(6L, again.get("rev"));
        assertEquals(nick, data(again).get("nickname"));
    }

    @Test
    void nicknameChange() {
        eco.profile("A");
        Map<String, Object> before = nickOf(store.profiles.get("A").data());
        long a = ((Long) before.get("a") + 1) % TestEcon.DATA.nicknames().adjCount();
        Map<String, Object> r = send("A", "{'id':1,'op':'nickname','adj':" + a + ",'noun':3}");
        assertEquals(true, r.get("ok"));
        assertEquals(2L, r.get("rev"));
        Map<String, Object> after = (Map<String, Object>) data(r).get("nickname");
        assertEquals(a, after.get("a"));
        assertEquals(3L, after.get("n"));
        assertEquals(before.get("num"), after.get("num")); // 번호는 그대로
        assertEquals(after, nickOf(store.profiles.get("A").data()));
        // 같은 이름 → 저장 없이 ok
        Map<String, Object> same = send("A", "{'id':2,'op':'nickname','adj':" + a + ",'noun':3}");
        assertEquals(true, same.get("ok"));
        assertEquals(2L, same.get("rev"));
    }

    @Test
    void nicknameOutOfRangeDenied() {
        eco.profile("A");
        Map<String, Object> before = nickOf(store.profiles.get("A").data());
        int adjN = TestEcon.DATA.nicknames().adjCount();
        int nounN = TestEcon.DATA.nicknames().nounCount();
        Map<String, Object> r = send("A", "{'id':1,'op':'nickname','adj':" + adjN + ",'noun':0}");
        assertEquals(false, r.get("ok"));
        assertEquals("DENIED", r.get("code"));
        r = send("A", "{'id':2,'op':'nickname','adj':0,'noun':" + nounN + "}");
        assertEquals("DENIED", r.get("code"));
        assertEquals(1L, storedRev("A"));
        assertEquals(before, nickOf(store.profiles.get("A").data()));
    }

    /** 278 §4: 처음 거짓 → 참으로 저장(rev + 1), 두 번째는 ok·rev 그대로 */
    @Test
    void nickIntroSeen() {
        eco.profile("A");
        assertTrue(store.profiles.get("A").data().contains("\"nick_intro_seen\":false"), "새 계정은 거짓");
        Map<String, Object> r = send("A", "{'id':1,'op':'nick_intro_seen'}");
        assertEquals(true, r.get("ok"));
        assertEquals(2L, r.get("rev"));
        assertEquals(true, data(r).get("nick_intro_seen"));
        assertTrue(store.profiles.get("A").data().contains("\"nick_intro_seen\":true"), "저장");
        Map<String, Object> again = send("A", "{'id':2,'op':'nick_intro_seen'}");
        assertEquals(true, again.get("ok"));
        assertEquals(2L, again.get("rev"), "이미 참이면 저장하지 않는다");
        assertEquals(true, data(again).get("nick_intro_seen"));
    }

    @Test
    void nicknameText() {
        assertNull(eco.nicknameText("A")); // 프로필이 없으면 만들지 않고 null
        assertNull(store.profiles.get("A"));
        send("A", "{'id':1,'op':'nickname','adj':0,'noun':0}");
        String t = eco.nicknameText("A");
        assertTrue(t.startsWith("반짝이는 구리 #"), t);
        assertEquals("반짝이는 구리 #".length() + 4, t.length());
    }

    // ---- 혼자 하기·판 결과 ----

    @SuppressWarnings("unchecked")
    Map<String, Object> soloStart(String account) {
        Map<String, Object> r = send(account, "{'id':1,'op':'solo_start','difficulty':1}");
        assertEquals(true, r.get("ok"));
        return r;
    }

    String rec(int finalTurn, String turns) {
        return "{'version':1,'config':{'seed_value':5},'final_turn':" + finalTurn + ",'final_hash':1,'turns':" + turns + "}";
    }

    /** 기기 청구 (224 §3-1) = 가짜 재생 결과와 같은 값: 서버는 청구로 바로 지급하고, 재생은 뒤에서 같은 값을 낸다 */
    String claim() {
        return claimOf(verifier.next);
    }

    static String claimOf(ReplayVerifier.Result r) {
        List<List<String>> u = r.units().isEmpty() ? List.of(List.of(), List.of()) : r.units();
        StringBuilder units = new StringBuilder("[");
        for (int s = 0; s < 2; s++) {
            List<String> seat = s < u.size() ? u.get(s) : List.of();
            units.append(s > 0 ? "," : "").append("[");
            for (int i = 0; i < seat.size(); i++) {
                units.append(i > 0 ? "," : "").append("'").append(seat.get(i)).append("'");
            }
            units.append("]");
        }
        units.append("]");
        return "{'outcome':" + r.outcome() + ",'wave_reached':" + r.wave() + ",'fast_boss_kills':" + r.fastBossKills()
                + ",'units':" + units + "}";
    }

    Map<String, Object> result(String account, String matchId, String recording, boolean forfeit) {
        return send(account, "{'id':9,'op':'match_result','match_id':'" + matchId + "','recording':" + recording
                + ",'forfeit':" + forfeit + ",'result':" + claim() + "}");
    }

    @Test
    @SuppressWarnings("unchecked")
    void soloStartConfigFromServerProfile() {
        Map<String, Object> r = soloStart("A");
        Map<String, Object> config = (Map<String, Object>) r.get("config");
        int seed = (Integer) config.get("seed_value");
        assertTrue(seed >= 1 && seed <= 2147483646);
        assertEquals(1, config.get("difficulty"));
        assertEquals(true, config.get("solo"));
        assertEquals(List.of(0L, 0L), config.get("facility_bonus"));
        assertEquals(List.of(2L, 2L), config.get("max_speed"));
        assertEquals(List.of(Map.of(), Map.of()), config.get("unit_meta_levels"));
        assertEquals(List.of(Map.of(), Map.of()), config.get("relic_levels"), "151 §3");
        assertEquals(false, config.get("tutorial"), "91 §3: 없으면 false");
        assertEquals(2L, r.get("rev"), "웨이퍼를 써서 저장 (119)");
        String id = (String) r.get("match_id");
        assertEquals(1, eco.book().get(id).seats.length);
        assertTrue(eco.book().get(id).solo);
    }

    /** 91 §3: 첫 판 슬롯 — 클라이언트가 보낸 tutorial을 설정·장부에 넣는다 (재생 검증이 장부 설정을 쓴다) */
    @Test
    @SuppressWarnings("unchecked")
    void soloStartTutorialGoesToConfig() {
        Map<String, Object> r = send("A", "{'id':1,'op':'solo_start','difficulty':0,'tutorial':true}");
        assertEquals(true, r.get("ok"));
        assertEquals(true, ((Map<String, Object>) r.get("config")).get("tutorial"));
        assertEquals(true, eco.book().get((String) r.get("match_id")).config.get("tutorial"));
        // 289 §9: 튜토리얼 보상을 받은 뒤에는 깃발을 받지 않는다 (첫 판 슬롯 앞당김을 다시 쓰지 못하게)
        assertEquals(true, send("A", "{'id':2,'op':'tutorial_reward'}").get("ok"));
        r = send("A", "{'id':3,'op':'solo_start','difficulty':0,'tutorial':true}");
        assertEquals(false, ((Map<String, Object>) r.get("config")).get("tutorial"));
        assertEquals(false, eco.book().get((String) r.get("match_id")).config.get("tutorial"));
    }

    /** 93 §4: 튜토리얼 보상은 계정당 한 번 */
    @Test
    @SuppressWarnings("unchecked")
    void tutorialRewardOnce() {
        Map<String, Object> r = send("A", "{'id':1,'op':'tutorial_reward'}");
        assertEquals(true, r.get("ok"));
        List<Map<String, Object>> items = (List<Map<String, Object>>) r.get("items");
        assertEquals(2, items.size());
        Map<String, Object> data = (Map<String, Object>) r.get("data");
        assertEquals(true, data.get("tutorial_rewarded"));
        assertEquals("DENIED", send("A", "{'id':2,'op':'tutorial_reward'}").get("code"));
    }

    @Test
    void finishedMatchGrantsOnce() {
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[[0,0,1,0,2,3,4]]"), false);
        assertEquals(true, r.get("ok"));
        // 어려움(1.5배) 승리 웨이브 50: (13 × 50 + 300) × 1.5 = 1425 (285), 경험치 2 × 50 + 10 + 오늘 첫 판 70 (211 §5)
        assertEquals(Map.of("gold", 1425L, "xp", 180L, "bonus_xp", 70L), gx(r.get("reward")));
        assertEquals(1925L, gold(r) - boxGold(r));
        assertEquals(180L, ((Map<?, ?>) data(r).get("pass")).get("xp"));
        long rev = (Long) r.get("rev");
        Map<String, Object> again = result("A", id, rec(TURNS, "[[0,0,1,0,2,3,4]]"), false);
        assertEquals(true, again.get("ok"));
        assertEquals(Map.of("gold", 1425L, "xp", 180L, "bonus_xp", 70L), gx(again.get("reward")));
        assertEquals(1925L, gold(again) - boxGold(again));
        assertEquals(rev, again.get("rev"));
        assertEquals(0, verifier.seen.size(), "재생은 뒤에서, 표본 0이면 안 한다 (224)");
    }

    /** 219 §2: 단계 칸을 모두 받았고 보너스만 남았을 때 모두 받기는 DENIED가 아니다 */
    @Test
    @SuppressWarnings("unchecked")
    void passClaimAllBonusOnly() {
        eco.profile("A");
        var sp = store.profiles.get("A");
        StringBuilder free = new StringBuilder();
        for (int t = 1; t <= 30; t++) {
            free.append(t == 1 ? "" : ",").append(t);
        }
        long season = MetaRules.seasonIndex(TestEcon.DATA, now / 1000);
        String data = sp.data().replaceFirst("\"pass\":\\{[^}]*\\}", "\"pass\":{\"season\":" + season
                + ",\"xp\":3500,\"premium\":false,\"claimed_free\":[" + free + "],\"claimed_premium\":[],\"bonus_claimed\":0}");
        store.profiles.put("A", new com.fabdefense.server.game.AccountStore.StoredProfile(sp.rev(), data));
        Map<String, Object> c = send("A", "{'id':1,'op':'pass_claim_all'}");
        assertEquals(true, c.get("ok"), String.valueOf(c));
        assertEquals(2, ((List<Map<String, Object>>) c.get("items")).size());
        assertEquals(1L, ((Map<?, ?>) data(c).get("pass")).get("bonus_claimed"));
        assertEquals("DENIED", send("A", "{'id':2,'op':'pass_claim_all'}").get("code"));
    }

    /** 189 §2-1·§4-2: 같은 날 두 번째 판은 보너스 없음, 모두 받기는 한 요청 */
    @Test
    @SuppressWarnings("unchecked")
    void firstMatchBonusOnceAndPassClaimAll() {
        assertEquals("DENIED", send("A", "{'id':1,'op':'pass_claim_all'}").get("code"), "받을 것이 없다");
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(70L, ((Map<?, ?>) result("A", id, rec(TURNS, "[[0,0,1,0,2,3,4]]"), false).get("reward")).get("bonus_xp"));
        String id2 = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r2 = result("A", id2, rec(TURNS, "[[0,0,1,0,2,3,4]]"), false);
        assertEquals(Map.of("gold", 1425L, "xp", 110L, "bonus_xp", 0L), gx(r2.get("reward")), "같은 날 두 번째");
        assertEquals(290L, ((Map<?, ?>) data(r2).get("pass")).get("xp"));
        Map<String, Object> c = send("A", "{'id':2,'op':'pass_claim_all'}");
        assertEquals(true, c.get("ok"));
        List<Map<String, Object>> items = (List<Map<String, Object>>) c.get("items");
        assertEquals(Map.of("kind", "gold", "amount", 200L), items.get(0), "1단계 무료부터");
        assertEquals(List.of(1L, 2L), ((Map<?, ?>) data(c).get("pass")).get("claimed_free"));
        assertEquals("DENIED", send("A", "{'id':3,'op':'pass_claim_all'}").get("code"));
        now += 24 * HOUR; // 다음 날 (광고 하루 기준)
        String id3 = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(70L, ((Map<?, ?>) result("A", id3, rec(TURNS, "[[0,0,1,0,2,3,4]]"), false).get("reward")).get("bonus_xp"),
                "날이 바뀌면 다시");
    }

    /** 217 §4 */
    @Test
    @SuppressWarnings("unchecked")
    void attendanceClaimOncePerDay() {
        Map<String, Object> c = send("A", "{'id':1,'op':'attendance_claim'}");
        assertEquals(true, c.get("ok"));
        assertEquals(List.of(Map.of("kind", "gold", "amount", 500L)), c.get("items"));
        assertEquals(1L, data(c).get("attendance_count"));
        assertEquals("DENIED", send("A", "{'id':2,'op':'attendance_claim'}").get("code"), "같은 날 두 번째");
        now += 24 * HOUR;
        Map<String, Object> c2 = send("A", "{'id':3,'op':'attendance_claim'}");
        assertEquals(List.of(Map.of("kind", "diamonds", "amount", 10L)), c2.get("items"), "다음 날 다음 칸");
        assertEquals(2L, data(c2).get("attendance_count"));
    }

    @Test
    void serverConfigIsReplayedNotDevices() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        Map<String, Object> s = soloStart("A");
        now += HOUR;
        result("A", (String) s.get("match_id"), rec(TURNS, "[]"), false);
        assertEquals(0, verifier.seen.size(), "지급은 재생 없이");
        assertEquals(1, eco.auditTick());
        String sent = verifier.seen.get(0);
        assertTrue(sent.contains("\"seed_value\":" + ((Map<?, ?>) s.get("config")).get("seed_value")), sent);
        assertFalse(sent.contains("\"seed_value\":5"), sent);
    }

    @Test
    void forfeitRewardsClearedWaves() {
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_NONE, 5, 0, HASH);
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(Map.of("gold", 0L, "xp", 0L, "bonus_xp", 0L), gx(result("A", id, rec(TURNS, "[]"), true).get("reward")),
                "보상 없는 판은 첫 판 보너스를 쓰지 않는다");
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_NONE, 12, 1, HASH);
        String id2 = (String) soloStart("A").get("match_id");
        now += HOUR;
        // 깬 웨이브 11 (보스 10 빠른 처치 1): (143 + 100) × 1.5 = 364 (285), 경험치 22 + 오늘 첫 판 70 (211 §5)
        assertEquals(Map.of("gold", 364L, "xp", 92L, "bonus_xp", 70L), gx(result("A", id2, rec(TURNS, "[]"), true).get("reward")));
    }

    @Test
    void unfinishedMatchCanBeSentAgain() {
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_NONE, 8, 0, HASH);
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[]"), false);
        assertEquals("NOT_FINISHED", r.get("code"));
        verifier.next = FakeReplayVerifier.result(2, 9, 0, HASH);
        assertEquals(Map.of("gold", 175L, "xp", 88L, "bonus_xp", 70L), gx(result("A", id, rec(TURNS, "[]"), false).get("reward")));
    }

    @Test
    void unknownOrOthersMatch() {
        assertEquals("UNKNOWN_MATCH", result("A", "nope", rec(TURNS, "[]"), false).get("code"));
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals("UNKNOWN_MATCH", result("B", id, rec(TURNS, "[]"), false).get("code"));
        assertEquals(0, verifier.seen.size());
    }

    @Test
    void bookExpires() {
        String id = (String) soloStart("A").get("match_id");
        now += 3 * HOUR;
        assertEquals("UNKNOWN_MATCH", result("A", id, rec(TURNS, "[]"), false).get("code"));
    }

    /** 321 §2-2: 재생 수는 0이면 지우고, 주기 치우기가 만료 판의 받을 연결·혼자 하기 큐를 지운다 */
    @Test
    void memoryListsAreSwept() {
        audit = TestEcon.audit(1, 0);
        manualExecutor = true;
        eco = economy(TestEcon.props());
        String id = soloMatch();
        result("A", id, rec(TURNS, "[]"), false);
        assertEquals(List.of(0, 1, 1), sizes(), "재생 기다림: 받을 연결 하나, 큐 하나");
        assertEquals(1, eco.auditTick());
        assertEquals(List.of(1, 1, 1), sizes());
        pending.remove().run();
        assertEquals(List.of(0, 0, 1), sizes(), "재생이 끝나면 재생 수 0 → 지움");
        String id2 = soloMatch();
        result("A", id2, rec(TURNS, "[]"), false);
        now += 3 * HOUR;
        eco.auditTick();
        assertEquals(0, sizes().get(1), "만료 판의 받을 연결");
        assertEquals(0, sizes().get(2), "만료 판만 있던 혼자 하기 큐");
        while (!pending.isEmpty()) {
            pending.remove().run();
        }
        assertEquals(List.of(0, 0, 0), sizes());
    }

    List<Integer> sizes() {
        return java.util.Arrays.stream(eco.memorySizes()).boxed().toList();
    }

    @Test
    void replayProblemsRetryThenGiveUp() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(true, result("A", id, rec(TURNS, "[]"), false).get("ok"), "재생 문제와 상관없이 바로 지급");
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, 999);
        assertEquals(1, eco.auditTick());
        assertEquals("queued", store.audit(id, 0).status(), "data_hash 다름 = 서버 설정 문제: 다시");
        assertEquals(0, eco.auditTick(), "retry-ms 전에는 안 집는다");
        now += 30_000;
        verifier.next = null;
        verifier.fail = new java.io.IOException("boom");
        assertEquals(1, eco.auditTick());
        assertEquals(2, store.audit(id, 0).attempts());
        now += 30_000;
        eco.auditTick();
        assertEquals("error", store.audit(id, 0).status(), "3번째에 그만");
        assertEquals("", store.audit(id, 0).recording());
        assertEquals(0, store.flagCount("A"), "재생 문제는 표시하지 않는다");
        assertEquals(1, store.unverified("A"), "289 §1: 지급한 줄이 error로 끝나면 확인 못 함 표시");
    }

    @Test
    void resendFromOtherConnectionGetsSameAnswer() {
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        FakeClient other = new FakeClient();
        send(eco, c, "A", "{'id':20,'op':'match_result','match_id':'" + id + "','recording':" + rec(TURNS, "[]")
                + ",'forfeit':false,'result':" + claim() + "}");
        send(eco, other, "A", "{'id':21,'op':'match_result','match_id':'" + id + "','recording':" + rec(TURNS, "[]")
                + ",'forfeit':false,'result':" + claim() + "}");
        Map<String, Object> a = c.last("meta_result");
        Map<String, Object> b = other.last("meta_result");
        assertEquals(20L, a.get("id"));
        assertEquals(21L, b.get("id"));
        assertEquals(a.get("reward"), b.get("reward"));
        assertEquals(a.get("rev"), b.get("rev"), "두 번째는 지급 없음");
        assertEquals(1925L, gold(b) - boxGold(b));
        assertEquals(1, store.audits.size());
    }

    Map<String, Object> resultOn(FakeClient cl, String id, long reqId) {
        return send(eco, cl, "A", "{'id':" + reqId + ",'op':'match_result','match_id':'" + id + "','recording':"
                + rec(TURNS, "[]") + ",'forfeit':false,'result':" + claim() + "}");
    }

    /** 최종 리뷰 I3: 한 계정이 검증 대기열을 채우지 못한다 */
    @Test
    void auditPerAccountIsCapped() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        manualExecutor = true;
        String a = (String) soloStart("A").get("match_id");
        String b = (String) soloStart("A").get("match_id");
        String d = (String) soloStart("A").get("match_id");
        now += HOUR;
        resultOn(new FakeClient(), a, 1);
        resultOn(new FakeClient(), b, 2);
        resultOn(new FakeClient(), d, 3);
        assertEquals(3, store.pendingAudits());
        assertEquals(2, eco.auditTick(), "계정 한도 2");
        assertEquals(0, eco.auditTick(), "도는 줄은 다시 안 집는다");
        pending.poll().run();
        assertEquals(1, eco.auditTick(), "하나 끝나면 다시");
        assertEquals(2, pending.size());
    }

    /** 248 §11-1: 같은 DB를 쓰는 두 노드 — 재생 줄은 한 노드만 잡고, 잡은 노드가 죽으면 lease 뒤 다른 노드가 */
    @Test
    void auditRowIsReplayedByOneNodeOnly() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        Economy other = economy(TestEcon.props());
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(true, resultOn(c, id, 1).get("ok"));
        manualExecutor = true;
        assertEquals(1, eco.auditTick());
        assertEquals(0, other.auditTick(), "다른 노드는 선점된 줄을 안 잡는다");
        now += TestEcon.props().verifyTimeoutMs() + 60_001; // 잡은 노드가 끝내지 못함
        assertEquals(1, other.auditTick(), "lease가 지나면 다른 노드가 잡는다");
        pending.poll().run(); // 늦게 끝난 첫 노드
        pending.poll().run();
        assertEquals("ok", store.audit(id, 0).status());
    }

    @Test
    void fullVerifyQueueKeepsRowsForLater() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(true, resultOn(c, id, 1).get("ok"));
        rejectExecutor = true;
        assertEquals(0, eco.auditTick());
        assertEquals("queued", store.audit(id, 0).status(), "잃지 않는다");
        rejectExecutor = false;
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit(id, 0).status());
    }

    @Test
    void openSoloMatchesAreCapped() {
        String first = (String) soloStart("A").get("match_id");
        String second = (String) soloStart("A").get("match_id");
        soloStart("A");
        soloStart("A");
        now += HOUR;
        assertEquals("UNKNOWN_MATCH", resultOn(c, first, 1).get("code"), "오래된 판부터 뺀다");
        assertEquals(true, resultOn(c, second, 2).get("ok"));
        soloStart("B");
        assertNotNull(eco.book().get(second), "다른 계정은 상관없다");
    }

    @Test
    void soloRecordingChecks() {
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        String[] bad = {
            "{'version':1}",
            rec(-1, "[]"),
            rec(216001, "[]"),
            rec(10, "{}"),
            rec(10, "[[0,1,1,1,0,0,0]]"), // 다른 플레이어 줄
            rec(10, "[[0,0,1,1,0,0,0]]"), // 보낸 사람 다름
            rec(10, "[[0,-1,100,-1,0,0,0]]"), // 혼자 하기 시스템 줄
            rec(10, "[[10,0,1,0,0,0,0]]"), // final_turn 밖
            rec(10, "[[0,0,1,0,0,0]]"), // 5의 배수 아님
            rec(10, "[[0,0]]"), // 빈 줄
            rec(10, "[[0,0,1,0,0,0,0],[0,0,1,0,0,0,0]]"), // 같은 줄 두 번
            rec(10, "[[0,0,1,0,0,0,0.5]]"),
        };
        for (String b : bad) {
            assertEquals("VERIFY_FAILED", result("A", id, b, false).get("code"), b);
        }
        assertEquals(0, verifier.seen.size());
    }

    @Test
    void tooManyTurnsForElapsedTime() {
        String id = (String) soloStart("A").get("match_id");
        now += 45_000; // 1000턴 + 여유 100
        verifier.next = FakeReplayVerifier.result(2, 1, 0, HASH); // 1100턴에 끝날 수 있는 판
        assertEquals("VERIFY_FAILED", result("A", id, rec(1101, "[]"), false).get("code"));
        assertEquals(true, result("A", id, rec(1100, "[]"), false).get("ok"));
    }

    // ---- 협동 ----

    MatchLog coop(String id) {
        MatchLog log = new MatchLog();
        eco.coopStarted(id, VERSION, Map.of("seed_value", 77, "difficulty", 0, "solo", false), 0, log,
                List.of("A", "B"), false);
        now += HOUR;
        return log;
    }

    /** 262 §4-5: 청구 JSON의 판 종류 */
    @Test
    void auditModeNamesMatchKind() {
        assertEquals("solo", Economy.mode(new MatchBook.Entry("a", VERSION, Map.of(), true, 0, 0, null, List.of(), false)));
        assertEquals("random", Economy.mode(new MatchBook.Entry("b", VERSION, Map.of(), false, 0, 0, null, List.of(), false)));
        assertEquals("friend", Economy.mode(new MatchBook.Entry("c", VERSION, Map.of(), false, 0, 0, null, List.of(), true)));
        assertEquals("tutorial", Economy.mode(new MatchBook.Entry("d", VERSION, Map.of("tutorial", true), true, 0, 0, null,
                List.of(), false)));
        assertEquals("daily", Economy.mode(new MatchBook.Entry("e", VERSION, Map.of(), true, 0, 0, null, List.of(), false,
                20406)), "342 §2-6");
    }

    /** 342 §2-3: 수정자가 있는 판(오늘의 도전)은 too_fast를 보지 않는다 — fast_waves는 웨이브가 짧다. 그 판은 늘 재생 */
    @Test
    void modifiersSkipTooFast() {
        Claim win = Claim.fromJson(TestJson.tree("{\"outcome\":1,\"wave_reached\":50,\"fast_boss_kills\":0,"
                + "\"units\":[[],[]],\"final_turn\":100,\"final_hash\":1}"));
        Map<String, Object> plain = Map.of("max_speed", List.of(2L, 2L));
        assertEquals("too_fast", Plausibility.check(win, TestEcon.DATA, plain));
        Map<String, Object> daily = Map.of("max_speed", List.of(2L, 2L), "modifiers", List.of("rich_start", "fast_waves"));
        assertNull(Plausibility.check(win, TestEcon.DATA, daily));
        assertEquals("too_fast", Plausibility.check(win, TestEcon.DATA, Map.of("max_speed", List.of(2L), "modifiers",
                List.of())), "빈 목록은 보통 판");
    }

    @Test
    void coopRecordingMustMatchRelay() {
        MatchLog log = coop("M");
        log.add(0, 3, List.of(1, 0, 2, 3, 4));
        log.add(1, 5, List.of(1, 1, 2, 3, 4));
        assertEquals("VERIFY_FAILED", result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,4]]"), false).get("code"), "빠짐");
        assertEquals("VERIFY_FAILED",
                result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,9],[5,1,1,1,2,3,4]]"), false).get("code"), "다름");
        assertEquals("VERIFY_FAILED", result("A", "M",
                rec(TURNS, "[[3,0,1,0,2,3,4],[5,1,1,1,2,3,4],[6,1,1,1,2,3,4]]"), false).get("code"), "더함");
        assertEquals("VERIFY_FAILED", result("A", "M",
                rec(TURNS, "[[1,-1,100,-1,1,0,0],[3,0,1,0,2,3,4],[5,1,1,1,2,3,4]]"), false).get("code"), "안 끊긴 대상");
        assertEquals(0, store.audits.size());
        Map<String, Object> ok = result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,4],[5,1,1,1,2,3,4]]"), false);
        assertEquals(true, ok.get("ok"));
        assertTrue(store.audit("M", 0).recording().contains("\"seed_value\":77"), "짝 기다림 줄에 서버 녹화");
        assertTrue(store.audit("M", 0).claim().contains("\"mode\":\"random\""), "지표용 판 종류 (262 §4-5)");
        // 판이 끝난 뒤 기록된 입력(final_turn 밖)은 빠져도 된다
        MatchLog log2 = coop("M2");
        log2.add(0, 3, List.of(1, 0, 2, 3, 4));
        log2.add(0, 12, List.of(1, 0, 2, 3, 4));
        verifier.next = FakeReplayVerifier.result(2, 1, 0, HASH); // 10턴에 끝난 판: 1웨이브 패배
        assertEquals(true, result("B", "M2", rec(10, "[[3,0,1,0,2,3,4]]"), false).get("ok"));
    }

    @Test
    void droppedSeatMayMissInputsAndBeSystemTarget() {
        MatchLog log = coop("M");
        log.add(0, 3, List.of(1, 0, 2, 3, 4));
        log.add(1, 5, List.of(1, 1, 2, 3, 4));
        log.dropped(1);
        assertEquals("VERIFY_FAILED",
                result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,4],[4,-1,105,-1,1,0,0]]"), false).get("code"), "모르는 시스템");
        assertEquals("VERIFY_FAILED",
                result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,4],[4,-1,100,-1,1,5,0]]"), false).get("code"), "형식");
        assertEquals("VERIFY_FAILED",
                result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,4],[4,-1,100,0,1,0,0]]"), false).get("code"), "보낸 사람");
        assertEquals(true, result("A", "M", rec(TURNS, "[[3,0,1,0,2,3,4],[4,-1,100,-1,1,0,0]]"), false).get("ok"));
    }

    /** 최종 리뷰 I2: 끊김 구간 밖에서는 입력을 빼거나 시스템 명령을 넣을 수 없다 */
    @Test
    void dropOnlyCoversTurnsAroundTheDrop() {
        MatchLog log = coop("M");
        log.add(1, 5, List.of(1, 1, 2, 3, 4));
        log.add(1, 500, List.of(1, 1, 2, 3, 4));
        log.dropped(1);
        assertEquals("VERIFY_FAILED", result("A", "M",
                rec(TURNS, "[[0,-1,100,-1,1,0,0],[5,1,1,1,2,3,4],[500,1,1,1,2,3,4]]"), false).get("code"),
                "끊기기 한참 전 시스템 명령");
        assertEquals("VERIFY_FAILED", result("A", "M",
                rec(TURNS, "[[500,1,1,1,2,3,4],[501,-1,100,-1,1,0,0]]"), false).get("code"), "끊기기 전 입력을 뺌");
        assertEquals(true, result("A", "M",
                rec(TURNS, "[[5,1,1,1,2,3,4],[480,-1,100,-1,1,0,0]]"), false).get("ok"), "끊김 근처 입력은 빠져도 된다");
    }

    @Test
    void overflowFails() {
        MatchLog log = coop("M");
        for (int t = 0; t <= MatchLog.MAX_ROWS; t++) {
            log.add(0, t, List.of(1, 0, 0, 0, 0));
        }
        assertEquals("VERIFY_FAILED", result("A", "M", rec(TURNS, "[]"), false).get("code"));
    }

    @Test
    void coopLeaverGetsNothing() {
        MatchLog log = coop("M");
        log.left(0);
        assertEquals("DENIED", result("A", "M", rec(TURNS, "[]"), false).get("code"));
        assertEquals(true, result("B", "M", rec(TURNS, "[]"), false).get("ok"));
    }

    // ---- 바로 지급·뒤 재생 (224) ----

    static final String WIN = "{'outcome':1,'wave_reached':50,'fast_boss_kills':0,'units':[[],[]]}";

    Map<String, Object> claimed(FakeClient cl, String account, String id, String recording, String claim) {
        return send(eco, cl, account, "{'id':9,'op':'match_result','match_id':'" + id + "','recording':" + recording
                + ",'forfeit':false" + (claim == null ? "" : ",'result':" + claim) + "}");
    }

    Map<String, Object> claimed(String account, String id, String claim) {
        return claimed(c, account, id, rec(TURNS, "[]"), claim);
    }

    String soloMatch() {
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        return id;
    }

    /** 224 §3-3 틀림: 기기가 잘못 만든 청구 */
    @Test
    void malformedClaimFails() {
        String[] bad = {
            "[]",
            "{'outcome':9,'wave_reached':50,'fast_boss_kills':0,'units':[[],[]]}",
            "{'outcome':1,'wave_reached':0,'fast_boss_kills':0,'units':[[],[]]}",
            "{'outcome':1,'wave_reached':51,'fast_boss_kills':0,'units':[[],[]]}",
            "{'outcome':1,'wave_reached':50,'fast_boss_kills':-1,'units':[[],[]]}",
            "{'outcome':1,'wave_reached':50,'fast_boss_kills':0,'units':[[]]}",
            "{'outcome':1,'wave_reached':50,'fast_boss_kills':0,'units':[[3],[]]}",
            "{'outcome':'1','wave_reached':50,'fast_boss_kills':0,'units':[[],[]]}",
        };
        String id = soloMatch();
        for (String b : bad) {
            assertEquals("VERIFY_FAILED", claimed("A", id, b).get("code"), b);
        }
        assertEquals(0, store.audits.size());
        assertEquals(true, claimed("A", id, WIN).get("ok"), "틀린 청구는 판을 쓰지 않는다");
    }

    /** 224 §3-3 의심: 보류, 다시 물어도 HELD, 2배 없음, 지급 없음, 늘 재생 줄 */
    @Test
    void suspiciousClaimsAreHeld() {
        String[][] cases = {
            {"{'outcome':1,'wave_reached':30,'fast_boss_kills':0,'units':[[],[]]}", "win_wave"},
            {"{'outcome':2,'wave_reached':20,'fast_boss_kills':2,'units':[[],[]]}", "fast_boss_kills"},
            {"{'outcome':1,'wave_reached':50,'fast_boss_kills':0,'units':[['no_such_unit'],[]]}", "unit"},
        };
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        for (String[] k : cases) {
            String id = soloMatch();
            Map<String, Object> r = claimed("A", id, k[0]);
            assertEquals("HELD", r.get("code"), k[1]);
            assertEquals(false, r.get("ok"));
            assertEquals("held", store.audit(id, 0).status());
            assertEquals(k[1], store.audit(id, 0).reason());
            assertEquals("HELD", claimed("A", id, WIN).get("code"), "다시 물어도 같은 답");
            assertEquals("DENIED",
                    send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}").get("code"));
        }
        assertEquals(g0, gold(send("A", "{'id':4,'op':'mail_list'}")), "지급 없음");
        // 289 §2: 청구 없는 결과는 보류(재생)하지 않고 거절 — 줄도 없다
        String noClaim = soloMatch();
        assertEquals("VERIFY_FAILED", claimed("A", noClaim, null).get("code"));
        assertNull(store.audit(noClaim, 0));
        // 1웨이브 패배는 한 턴에도 된다, 3웨이브는 최소 틱이 있다
        String quick = soloMatch();
        assertEquals(true, claimed(c, "A", quick, rec(10, "[]"),
                "{'outcome':2,'wave_reached':1,'fast_boss_kills':0,'units':[[],[]]}").get("ok"));
        String fast = soloMatch();
        assertEquals("HELD", claimed(c, "A", fast, rec(100, "[]"), WIN).get("code"));
        assertEquals("too_fast", store.audit(fast, 0).reason());
        String noHash = soloMatch();
        assertEquals("HELD", claimed(c, "A", noHash,
                "{'version':1,'config':{},'final_turn':" + TURNS + ",'turns':[]}", WIN).get("code"));
        assertEquals("final_hash", store.audit(noHash, 0).reason());
    }

    /** 224 §3-3: 하루 보상 판 수, 표시된 계정 */
    @Test
    void dailyLimitAndFlaggedAccountAreHeld() {
        audit = new AuditProperties(0, 0, 120000, 2, 0, 3, 500, 30000);
        eco = economy(TestEcon.props());
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"));
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"));
        String third = soloMatch();
        assertEquals("HELD", claimed("A", third, WIN).get("code"));
        assertEquals("daily_limit", store.audit(third, 0).reason());
        now += 24 * HOUR;
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"), "다음 날 다시");
        store.addFlag("B", "mismatch", now);
        String b = (String) soloStart("B").get("match_id");
        now += HOUR;
        assertEquals("HELD", claimed("B", b, WIN).get("code"));
        assertEquals("flagged", store.audit(b, 0).reason());
    }

    /** 224 §4-3: 보류 판이 재생에서 맞으면 지급 + 우편 + profile, 다시 물으면 그 보상 */
    @Test
    @SuppressWarnings("unchecked")
    void heldThenReplayMatchesGrants() {
        store.addFlag("A", "test", now);
        String id = soloMatch();
        long before = gold(send("A", "{'id':2,'op':'mail_list'}"));
        assertEquals("HELD", claimed("A", id, WIN).get("code"));
        assertEquals(1, eco.auditTick());
        assertEquals("granted", store.audit(id, 0).status());
        Map<String, Object> prof = c.last("profile");
        assertNotNull(prof, "요청 연결에 profile");
        assertEquals(before + 1425, (Long) ((Map<String, Object>) prof.get("data")).get("gold") - boxGoldOf(store.audit(id, 0)));
        Map<String, Object> again = claimed("A", id, WIN);
        assertEquals(true, again.get("ok"), "보류가 풀리면 다시 물어 받은 보상");
        assertEquals(1425L, ((Map<?, ?>) again.get("reward")).get("gold"));
        String mails = String.valueOf(send("A", "{'id':3,'op':'mail_list'}").get("mails"));
        assertTrue(mails.contains("골드 1425"), mails);
        assertEquals(0, eco.auditTick(), "끝난 줄은 다시 안 돈다");
    }

    static long boxGoldOf(com.fabdefense.server.game.AccountStore.Audit a) {
        long g = 0;
        for (JsonNode it : TestJson.tree(a.reward()).path("items")) {
            if ("gold".equals(it.path("kind").asString())) {
                g += it.path("amount").asLong();
            }
        }
        return g;
    }

    /** 224 §4-3: 보류 판이 재생과 다르면 거절 + 표시 + 우편 */
    @Test
    void heldThenReplayDiffersRejects() {
        String id = soloMatch();
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        assertEquals("HELD", claimed("A", id, "{'outcome':1,'wave_reached':30,'fast_boss_kills':0,'units':[[],[]]}").get("code"));
        eco.auditTick();
        assertEquals("rejected", store.audit(id, 0).status());
        assertEquals(1, store.flagCount("A"));
        assertEquals(g0, gold(send("A", "{'id':3,'op':'mail_list'}")));
        assertEquals(1, store.mails.size());
        // 317: 보류 자리는 줄을 다시 본다 — rejected 줄은 어느 노드에서나 DENIED (전에는 메모리의 보류 표시로 HELD)
        assertEquals("DENIED", claimed("A", id, WIN).get("code"));
    }

    /** 224 §4-3: 지급한 판이 재생과 다르면 되돌림 (2배 포함, 0 아래로 안 감), 표시, 우편 */
    @Test
    @SuppressWarnings("unchecked")
    void grantedThenReplayDiffersRevokes() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        verifier.next = new ReplayVerifier.Result(2, 10, 0, HASH, 0, 0); // 실제로는 10웨이브 패배
        Map<String, Object> r = claimed("A", id, "{'outcome':1,'wave_reached':50,'fast_boss_kills':0,'units':[['transistor'],[]]}");
        assertEquals(true, r.get("ok"));
        long cards = cardsIn(r);
        assertTrue(cards > 0);
        Map<String, Object> d = send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(true, d.get("ok"));
        long gAfter = gold(d);
        long xpAfter = (Long) ((Map<?, ?>) data(d).get("pass")).get("xp");
        assertEquals(1425L, TestJson.tree(store.audit(id, 0).reward()).path("doubled").asLong(), "2배를 적는다");
        assertTrue(TestJson.tree(store.audit(id, 0).reward()).path("doubled_items").size() > 0, "2배 카드도 적는다 (266 §4)");
        eco.auditTick();
        assertEquals("revoked", store.audit(id, 0).status());
        assertEquals(1, store.flagCount("A"));
        Map<String, Object> p = send("A", "{'id':4,'op':'mail_list'}");
        assertEquals(Math.max(0, gAfter - 1425 - 1425 - boxGoldOf(store.audit(id, 0))), gold(p));
        assertEquals(xpAfter - 180, ((Map<?, ?>) data(p).get("pass")).get("xp"), "같은 시즌 경험치도");
        Map<String, Object> owned = (Map<String, Object>) data(p).get("cards");
        for (Object v : owned.values()) {
            assertEquals(0L, v, "카드도 되돌림");
        }
        assertTrue(String.valueOf(p.get("mails")).contains("판 보상 회수"));
        assertNotNull(c.last("profile"), "연결에 새 프로필");
        // 표시된 계정의 다음 판은 보류
        assertEquals("HELD", claimed("A", soloMatch(), WIN).get("code"));
    }

    /** 최종 리뷰 C1: 되돌린 자리는 2배·다시 보냄 모두 DENIED (되돌린 뒤 2배 골드가 남지 않게) */
    @Test
    void revokedSeatDeniesDoubleAndResend() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        verifier.next = new ReplayVerifier.Result(2, 10, 0, HASH, 0, 0);
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        eco.auditTick();
        assertEquals("revoked", store.audit(id, 0).status());
        long g = gold(send("A", "{'id':3,'op':'mail_list'}"));
        Map<String, Object> d = send("A", "{'id':4,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals("DENIED", d.get("code"));
        assertEquals("DENIED", claimed("A", id, WIN).get("code"));
        assertEquals(g, gold(send("A", "{'id':5,'op':'mail_list'}")), "더 주지 않는다");
    }

    /** 248 §11-1: 다른 노드가 되돌린 줄은 이 노드 장부 자리가 몰라도 2배 DENIED (DB 줄을 본다) */
    @Test
    void doubleChecksAuditRowRevokedElsewhere() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        AccountStore.Audit a = store.audit(id, 0);
        assertTrue(store.updateAudit(id, 0, a.status(), "revoked", "mismatch", null, 1, a.notBefore(), true, now));
        assertEquals("DENIED",
                send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}").get("code"));
    }

    /** 248 §11-1: 다른 노드가 지급한 보류 보상도 이 노드에서 2배를 볼 수 있다 (줄의 골드로) */
    @Test
    void doubleUsesRowGrantedElsewhere() {
        audit = new AuditProperties(0, 0, 120000, 1, 0, 3, 500, 30000);
        eco = economy(TestEcon.props());
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"));
        String id = soloMatch();
        assertEquals("HELD", claimed("A", id, WIN).get("code"));
        assertEquals("DENIED",
                send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}").get("code"),
                "보류 중에는 2배 없음");
        long g0 = gold(send("A", "{'id':4,'op':'mail_list'}"));
        AccountStore.Audit a = store.audit(id, 0);
        assertTrue(store.updateAudit(id, 0, "held", "granted", a.reason(),
                "{\"gold\":700,\"xp\":10,\"season\":0,\"items\":[],\"doubled\":0,"
                        + "\"double_cards\":[{\"kind\":\"cards\",\"amount\":2,\"unit_id\":\"silicon\"}]}",
                1, a.notBefore(), true, now));
        Object s0v = ((Map<?, ?>) data(send("A", "{'id':6,'op':'mail_list'}")).get("cards")).get("silicon");
        long s0 = s0v == null ? 0 : (Long) s0v;
        Map<String, Object> d = send("A", "{'id':5,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(true, d.get("ok"));
        assertEquals(g0 + 700, gold(d));
        assertEquals(List.of(Map.of("kind", "cards", "amount", 2L, "unit_id", "silicon")), d.get("items"), "줄의 double_cards (266 §4)");
        assertEquals(s0 + 2, ((Map<?, ?>) data(d).get("cards")).get("silicon"));
    }

    /** 248 §11-1: 재생 줄은 판을 연 노드가 먼저, 주인이 AUDIT_ORPHAN_MS 넘게 안 집으면 다른 노드도 */
    @Test
    void auditsGoToOwningNodeFirst() {
        audit = TestEcon.audit(1, 0);
        manualExecutor = true;
        eco = economy(TestEcon.props());
        eco.setNode("n1");
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        Economy other = economy(TestEcon.props());
        other.setNode("n2");
        assertEquals(0, other.auditTick(), "주인이 살아 있으면 안 집는다");
        now += Economy.AUDIT_ORPHAN_MS + 1;
        assertEquals(1, other.auditTick(), "주인이 오래 안 집으면 집는다");
        assertEquals(0, eco.auditTick(), "선점한 줄은 주인도 다시 안 집는다");
    }

    /** 최종 리뷰 M2: 포기인데 끝난 결과를 청구하면 보류 */
    @Test
    void forfeitClaimingOutcomeIsHeld() {
        String id = soloMatch();
        Map<String, Object> r = send("A", "{'id':2,'op':'match_result','match_id':'" + id + "','forfeit':true,'recording':"
                + rec(TURNS, "[]") + ",'result':" + WIN + "}");
        assertEquals("HELD", r.get("code"));
        assertEquals("forfeit_outcome", store.audit(id, 0).reason());
    }

    /** 224 §4-3: 되돌림은 0 아래로 안 내리고, 다른 시즌 경험치는 그대로 */
    @Test
    void revokeClampsAndSkipsOtherSeason() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        verifier.next = new ReplayVerifier.Result(2, 10, 0, HASH, 0, 0);
        Map<String, Object> r = claimed("A", id, WIN);
        assertEquals(true, r.get("ok"));
        long given = ((Number) ((Map<?, ?>) r.get("reward")).get("gold")).longValue() + boxGold(r);
        setGold("A", 100);
        now += 60L * 24 * HOUR; // 다음 시즌
        eco.auditTick();
        Map<String, Object> p = send("A", "{'id':4,'op':'mail_list'}");
        assertEquals(100 - given, gold(p), "289 §3: 0 아래로도 뺀다 (환불 회수와 같게)");
        assertTrue(gold(p) < 0);
        assertEquals("revoked", store.audit(id, 0).status());
    }


    /** 224 §4-3: 표본 판이 맞으면 ok, 서버를 다시 켜도(새 Economy, 같은 DB) 이어서 */
    @Test
    void sampledRowsSurviveRestart() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        eco = economy(TestEcon.props()); // 다시 켬
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit(id, 0).status());
        assertEquals(0, store.flagCount("A"));
    }

    // 협동 (224 §3-4)

    MatchLog coopMatch(String id, boolean friend) {
        MatchLog log = new MatchLog();
        eco.coopStarted(id, VERSION, Map.of("seed_value", 77, "difficulty", 0, "solo", false), 0, log,
                List.of("A", "B"), friend);
        now += HOUR;
        return log;
    }

    @Test
    void coopSamePairSkipsReplay() {
        coopMatch("M", false);
        assertEquals(true, claimed("A", "M", WIN).get("ok"));
        assertEquals("pair_wait", store.audit("M", 0).status());
        assertEquals(0, eco.auditTick(), "짝 기다림 중");
        assertEquals(true, claimed("B", "M", WIN).get("ok"));
        assertEquals("paired", store.audit("M", 0).status());
        assertEquals("done", store.audit("M", 1).status());
        now += 3 * 60_000;
        assertEquals(0, eco.auditTick());
        assertEquals(0, verifier.seen.size());
    }

    @Test
    void coopDifferentPairHoldsAndReplaysFirst() {
        coopMatch("M", false);
        assertEquals(true, claimed("A", "M", WIN).get("ok"));
        assertEquals("HELD", claimed("B", "M", "{'outcome':2,'wave_reached':40,'fast_boss_kills':0,'units':[[],[]]}").get("code"));
        assertEquals("pair_mismatch", store.audit("M", 1).reason());
        assertEquals("queued", store.audit("M", 0).status(), "먼저 받은 쪽을 바로 재생");
        assertEquals(2, eco.auditTick());
        assertEquals("ok", store.audit("M", 0).status(), "재생 = WIN 50 → A 맞음");
        assertEquals("rejected", store.audit("M", 1).status());
        assertEquals(1, store.flagCount("B"));
    }

    @Test
    void coopUnpairedIsReplayedAfterWait() {
        coopMatch("M", false);
        assertEquals(true, claimed("A", "M", WIN).get("ok"));
        now += 119_000;
        assertEquals(0, eco.auditTick());
        now += 2_000;
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit("M", 0).status());
    }

    @Test
    void coopDesyncOrRelayedHashDifferenceHolds() {
        MatchLog log = coopMatch("M", false);
        log.hash(0, 19, 5);
        log.hash(1, 19, 6);
        assertEquals("HELD", claimed("A", "M", WIN).get("code"));
        assertEquals("desync", store.audit("M", 0).reason());
        MatchLog log2 = coopMatch("M2", false);
        log2.hash(1, TURNS - 1, 99); // 끝 턴에 B가 보낸 해시 ≠ 녹화 final_hash(1)
        assertEquals("HELD", claimed("B", "M2", WIN).get("code"));
        assertEquals("final_hash_relay", store.audit("M2", 1).reason());
        log2.hash(0, TURNS - 1, 1);
        assertEquals("HELD", claimed("A", "M2", WIN).get("code"), "끝 턴 해시가 두 자리에서 다르다");
        assertEquals("desync", store.audit("M2", 0).reason());
    }

    @Test
    void friendRoomAlwaysReplays() {
        coopMatch("F", true);
        assertEquals(true, claimed("A", "F", WIN).get("ok"));
        assertEquals(true, claimed("B", "F", WIN).get("ok"));
        assertEquals("queued", store.audit("F", 0).status());
        assertEquals("queued", store.audit("F", 1).status());
        assertEquals("friend", store.audit("F", 1).reason());
        assertEquals(2, eco.auditTick());
    }

    // ---- 2배 ----

    @Test
    void doubleRewardOnce() {
        String id = (String) soloStart("A").get("match_id");
        String dbl = "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}";
        assertEquals("DENIED", send("A", dbl).get("code"), "보상 전");
        assertEquals("UNKNOWN_MATCH",
                send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'x'}").get("code"));
        now += HOUR;
        long boxGold0 = boxGold(result("A", id, rec(TURNS, "[]"), false));
        Map<String, Object> r = send("A", dbl);
        assertEquals(true, r.get("ok"));
        assertEquals(Map.of("gold", 1425L, "xp", 0L, "bonus_xp", 0L), gx(r.get("reward")));
        assertEquals(3350L, gold(r) - boxGold0);
        Map<String, Object> again = send("A", dbl);
        assertEquals(true, again.get("ok"));
        assertEquals(Map.of("gold", 1425L, "xp", 0L, "bonus_xp", 0L), gx(again.get("reward")));
        assertEquals(3350L, gold(again) - boxGold0);
        assertEquals(r.get("rev"), again.get("rev"));
    }

    /**
     * 321 §2-1: 2배 트랜잭션이 rev 충돌로 되돌려지면 (DB는 프로필·재생 줄을 함께 되돌린다) 메모리 자리도 "준 것"으로 남지 않아
     * 한 번 다시 하기에서 골드가 실제로 들어간다
     */
    @Test
    void doubleRewardRetriedAfterRevConflictGrants() {
        boolean[] conflict = {false};
        store = new MemoryAccountStore() {
            @Override
            public <T> T withProfileLock(String id, java.util.function.Supplier<T> body) {
                Map<String, StoredProfile> p0;
                Map<String, Audit> a0;
                synchronized (this) {
                    p0 = new java.util.HashMap<>(profiles);
                    a0 = new java.util.LinkedHashMap<>(audits);
                }
                try {
                    return super.withProfileLock(id, body);
                } catch (RuntimeException ex) {
                    synchronized (this) {  // 트랜잭션 되돌리기 흉내
                        profiles.clear();
                        profiles.putAll(p0);
                        audits.clear();
                        audits.putAll(a0);
                    }
                    throw ex;
                }
            }

            @Override
            public synchronized boolean putProfile(String id, long rev, String data, long now) {
                if (conflict[0]) {
                    conflict[0] = false;
                    return false;
                }
                return super.putProfile(id, rev, data, now);
            }
        };
        eco = economy(TestEcon.props());
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        long boxGold0 = boxGold(result("A", id, rec(TURNS, "[]"), false));
        conflict[0] = true;
        Map<String, Object> r = send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(true, r.get("ok"));
        assertEquals(Map.of("gold", 1425L, "xp", 0L, "bonus_xp", 0L), gx(r.get("reward")));
        assertEquals(3350L, gold(r) - boxGold0, "다시 하기에서 2배 골드가 들어간다");
        assertEquals(1425L, TestJson.JSON.readTree(store.audit(id, 0).reward()).path("doubled").asLong(), "줄에도 한 번");
        Map<String, Object> again = send("A", "{'id':4,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(3350L, gold(again) - boxGold0, "두 번째는 같은 값, 지급 없음");
    }

    /** 149 §3: 유물 보너스를 지급 전에 붙이고, 답·다시 묻기·광고 2배가 모두 붙인 값을 쓴다 */
    @Test
    void relicBonusBoostsMatchRewardAndDouble() {
        setFacilityLevels("A", "{\"gold_wire\":3,\"probe_card\":5}");
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[]"), false);
        // 151: 금 도금 와이어 3레벨 = +1.2% → 1425 × 1.012 = 1442, 경험치는 그대로 110 (+ 오늘 첫 판 70, 211 §5)
        assertEquals(Map.of("gold", 1442L, "xp", 180L, "bonus_xp", 70L), gx(r.get("reward")));
        assertEquals(1942L, gold(r) - boxGold(r));
        assertEquals(180L, ((Map<?, ?>) data(r).get("pass")).get("xp"));
        assertEquals(Map.of("gold", 1442L, "xp", 180L, "bonus_xp", 70L), gx(result("A", id, rec(TURNS, "[]"), false).get("reward")));
        Map<String, Object> d = send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(Map.of("gold", 1442L, "xp", 0L, "bonus_xp", 0L), gx(d.get("reward")));
        assertEquals(3384L, gold(d) - boxGold(r));
    }

    /** 213 §2~§5: 판 카드·하루 첫 승리 상자를 지급하고 답에 items·first_win, 다시 물으면 같은 답 */
    @Test
    @SuppressWarnings("unchecked")
    void matchRewardGrantsCardsAndFirstWinBox() {
        verifier.next = new ReplayVerifier.Result(MetaRules.OUTCOME_WIN, 50, 0, HASH, 0, 0,
                List.of(List.of("transistor", "gaming_pc"), List.of()));
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[]"), false);
        Map<String, Object> reward = (Map<String, Object>) r.get("reward");
        assertEquals(true, reward.get("first_win"));
        assertEquals(data(r).get("first_match_day"), data(r).get("first_win_day"), "오늘 (첫 판과 같은 날 기준)");
        long cards = cardsIn(r);
        assertTrue(cards >= 25, "혼자 승리 50웨이브: 20 + 5 = 25장 + 상자 카드 (211)");
        long owned = 0;
        for (Object v : ((Map<String, Object>) data(r).get("cards")).values()) {
            owned += (Long) v;
        }
        long milestoneCards = 0;
        for (Map<String, Object> it : (List<Map<String, Object>>) reward.get("items")) {
            if ("cards".equals(it.get("kind")) && it.containsKey(MetaRules.MILESTONE)) {
                milestoneCards += (Long) it.get("amount");
            }
        }
        assertEquals(31, milestoneCards, "돌파 보상 카드: 등급 카드 21 + 전설 10 (335)");
        assertEquals(cards + milestoneCards, owned, "받은 카드가 프로필에");
        for (Map<String, Object> it : (List<Map<String, Object>>) reward.get("items")) {
            if ("cards".equals(it.get("kind")) && !it.containsKey(MetaRules.MILESTONE)) {
                assertTrue(TestEcon.DATA.unit((String) it.get("unit_id")).grade() < MetaRules.LEGENDARY, "전설 없음");
            }
        }
        Map<String, Object> again = result("A", id, rec(TURNS, "[]"), false);
        assertEquals(reward, again.get("reward"), "다시 물으면 같은 답");
        assertEquals(r.get("rev"), again.get("rev"));
        String id2 = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r2 = result("A", id2, rec(TURNS, "[]"), false);
        assertEquals(false, ((Map<String, Object>) r2.get("reward")).get("first_win"), "같은 날 두 번째 승리");
        assertEquals(25L, cardsIn(r2));
    }

    /** 335 §1·§2: 처음 깬 단계마다 한 번, 답에 milestones, 2배에는 안 듦, 튜토리얼·보상 없는 포기는 없음 */
    @Test
    @SuppressWarnings("unchecked")
    void milestonesGrantedOncePerStep() {
        long d0 = (Long) data(send("A", "{'id':1,'op':'mail_list'}")).get("diamonds");
        // 포기 깬 웨이브 4: 판 보상도 돌파도 없다
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_NONE, 5, 0, HASH);
        String f = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(List.of(), milestonesIn(result("A", f, rec(TURNS, "[]"), true)));
        // 튜토리얼 판은 뺀다
        verifier.next = FakeReplayVerifier.result(2, 12, 0, HASH);
        Map<String, Object> t = send("A", "{'id':1,'op':'solo_start','difficulty':0,'tutorial':true}");
        now += HOUR;
        Map<String, Object> tr = result("A", (String) t.get("match_id"), rec(TURNS, "[]"), false);
        assertEquals(List.of(), milestonesIn(tr));
        assertEquals(0L, data(tr).get("milestone_wave"));
        // 12웨이브에서 짐 = 깬 웨이브 11 → 5·10
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[]"), false);
        assertEquals(List.of(5L, 10L), milestonesIn(r));
        assertEquals(10L, data(r).get("milestone_wave"));
        assertEquals(d0 + 60, data(r).get("diamonds"));
        long legend = 0;
        for (Map<String, Object> it : (List<Map<String, Object>>) ((Map<String, Object>) r.get("reward")).get("items")) {
            if (Long.valueOf(10).equals(it.get(MetaRules.MILESTONE)) && "cards".equals(it.get("kind"))) {
                assertEquals(MetaRules.LEGENDARY, TestEcon.DATA.unit((String) it.get("unit_id")).grade());
                legend += (Long) it.get("amount");
            }
        }
        assertEquals(1, legend, "10웨이브 = 전설 카드 1");
        assertEquals(r.get("reward"), result("A", id, rec(TURNS, "[]"), false).get("reward"), "다시 물으면 같은 답");
        // 2배: 판 카드만 (돌파 항목은 꼬리표째 빠진다)
        JsonNode row = TestJson.tree(store.audit(id, 0).reward());
        assertTrue(row.path("double_cards").size() > 0);
        for (JsonNode it : row.path("double_cards")) {
            assertFalse(it.has(MetaRules.MILESTONE));
        }
        Map<String, Object> dbl = send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(true, dbl.get("ok"));
        assertEquals(d0 + 60, data(dbl).get("diamonds"), "2배는 다이아를 더 주지 않는다");
        // 같은 곳까지 다시: 없음. 이기면 나머지 모두
        String id2 = (String) soloStart("A").get("match_id");
        now += HOUR;
        assertEquals(List.of(), milestonesIn(result("A", id2, rec(TURNS, "[]"), false)));
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, HASH);
        String id3 = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> w = result("A", id3, rec(TURNS, "[]"), false);
        assertEquals(List.of(15L, 20L, 25L, 30L, 35L, 40L, 45L, 50L), milestonesIn(w));
        assertEquals(50L, data(w).get("milestone_wave"));
        assertEquals(d0 + 600, data(w).get("diamonds"));
    }

    /** 335 §2: 돌파 보상이 걸린 혼자 판은 표본에 안 뽑혀도 늘 재생한다. 받을 단계가 없는 판은 표본대로 */
    @Test
    void milestoneMatchIsAlwaysReplayed() {
        audit = TestEcon.audit(0.000001, 0);
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 0.05, 0.000001, 1, 100, 100, 5, List.of()));
        String lose12 = "{'outcome':2,'wave_reached':12,'fast_boss_kills':0,'units':[[],[]]}";
        verifier.next = new ReplayVerifier.Result(2, 12, 0, HASH, 0, 0);
        String id = soloMatch();
        assertEquals(List.of(5L, 10L), milestonesIn(claimed("A", id, lose12)));
        assertEquals("queued", store.audit(id, 0).status());
        assertEquals("milestone", store.audit(id, 0).reason());
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit(id, 0).status());
        String id2 = soloMatch();
        assertEquals(List.of(), milestonesIn(claimed("A", id2, lose12)));
        assertEquals("done", store.audit(id2, 0).status(), "받을 단계가 없으면 표본대로");
    }

    /** 335 §2: 되돌림은 돌파 항목과 단계도 되돌린다 — 뒤 판이 더 올렸으면 단계는 그대로 */
    @Test
    void revokeRollsBackMilestones() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        long d0 = (Long) data(send("A", "{'id':1,'op':'mail_list'}")).get("diamonds");
        String id = soloMatch();
        verifier.next = new ReplayVerifier.Result(2, 3, 0, HASH, 0, 0); // 실제로는 3웨이브 패배
        Map<String, Object> r = claimed("A", id, "{'outcome':2,'wave_reached':12,'fast_boss_kills':0,'units':[[],[]]}");
        assertEquals(List.of(5L, 10L), milestonesIn(r));
        eco.auditTick();
        assertEquals("revoked", store.audit(id, 0).status());
        Map<String, Object> p = send("A", "{'id':4,'op':'mail_list'}");
        assertEquals(0L, data(p).get("milestone_wave"), "단계도 되돌림");
        assertEquals(d0, data(p).get("diamonds"));
    }

    @Test
    void revokeKeepsMilestoneRaisedByLaterMatch() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        long d0 = (Long) data(send("A", "{'id':1,'op':'mail_list'}")).get("diamonds");
        String id = soloMatch();
        assertEquals(List.of(5L, 10L),
                milestonesIn(claimed("A", id, "{'outcome':2,'wave_reached':12,'fast_boss_kills':0,'units':[[],[]]}")));
        String id2 = soloMatch();
        assertEquals(50L, data(claimed("A", id2, WIN)).get("milestone_wave"));
        verifier.next = new ReplayVerifier.Result(MetaRules.OUTCOME_WIN, 50, 0, HASH, 0, 0); // 둘째 판만 맞다
        eco.auditTick();
        assertEquals("revoked", store.audit(id, 0).status());
        Map<String, Object> p = send("A", "{'id':4,'op':'mail_list'}");
        assertEquals(50L, data(p).get("milestone_wave"), "뒤 판이 올린 단계는 그대로 (다시 받지 못한다)");
        assertEquals(d0 + 600 - 60, data(p).get("diamonds"), "첫 판의 돌파 다이아만 빠진다");
    }

    /** 213 §2·§3: 협동 +20%, 요청한 계정 자리의 쓴 유닛 */
    @Test
    void coopCardsUseRequestersSeat() {
        verifier.next = new ReplayVerifier.Result(2, 20, 0, HASH, 0, 0,
                List.of(List.of("silicon"), List.of("transistor")));
        coop("M");
        Map<String, Object> b = result("B", "M", rec(TURNS, "[]"), false);
        assertEquals(9L, cardsIn(b), "패배 20웨이브 8장 × 1.2 = 9");
        assertEquals(false, ((Map<?, ?>) b.get("reward")).get("first_win"), "진 판");
        long mine = cardOf(b, "transistor");
        assertTrue(mine >= 4, "자리 1(B)의 쓴 유닛 우선: " + mine);
    }

    /** 213 §2: 옛 검증 결과(units 없음)·튜토리얼은 협동 보너스 없이 */
    @Test
    void oldResultWithoutUnitsAndTutorial() {
        verifier.next = FakeReplayVerifier.result(2, 20, 0, HASH);
        Map<String, Object> t = send("A", "{'id':1,'op':'solo_start','difficulty':0,'tutorial':true}");
        now += HOUR;
        assertEquals(8L, cardsIn(result("A", (String) t.get("match_id"), rec(TURNS, "[]"), false)));
    }

    @SuppressWarnings("unchecked")
    static long cardOf(Map<String, Object> m, String unit) {
        for (Map<String, Object> it : (List<Map<String, Object>>) ((Map<String, Object>) m.get("reward")).get("items")) {
            if (unit.equals(it.get("unit_id"))) {
                return (Long) it.get("amount");
            }
        }
        return 0;
    }

    /** 266 §1·§4: 보상 2배 = 골드 + 판 카드 전부(유니크 포함)를 같은 카드로 한 번 더, 다시 요청은 같은 답 */
    @Test
    @SuppressWarnings("unchecked")
    void doubleRewardAddsAllMatchCards() {
        verifier.next = new ReplayVerifier.Result(2, 40, 0, HASH, 0, 0, List.of(List.of("silicon", "cpu"), List.of()));
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[]"), false);  // 진 판: 첫 승리 상자 없음 → items = 판 카드
        List<Map<String, Object>> matchCards = new ArrayList<>(
                (List<Map<String, Object>>) ((Map<String, Object>) r.get("reward")).get("items"));
        matchCards.removeIf(it -> it.containsKey(MetaRules.MILESTONE)); // 335: 돌파 항목은 2배에 없다
        assertEquals(16L, cardsIn(r), "패배 40웨이브 16장");
        List<Map<String, Object>> want = matchCards;
        assertTrue(cardOf(r, "cpu") > 0, "쓴 유니크 카드가 판 카드에 있다");
        Map<String, Object> before = new LinkedHashMap<>((Map<String, Object>) data(r).get("cards"));
        String dbl = "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}";
        Map<String, Object> d = send("A", dbl);
        assertEquals(true, d.get("ok"));
        assertEquals(want, d.get("items"));
        assertEquals(want, ((Map<String, Object>) d.get("reward")).get("items"));
        Map<String, Object> after = (Map<String, Object>) data(d).get("cards");
        for (Map<String, Object> it : matchCards) {
            String u = (String) it.get("unit_id");
            assertEquals((Long) before.get(u) + (Long) it.get("amount"), after.get(u), u);
        }
        Map<String, Object> again = send("A", dbl);
        assertEquals(want, again.get("items"), "다시 요청은 같은 답");
        assertEquals(d.get("rev"), again.get("rev"), "지급 없음");
    }

    /** 266 §1: 하루 첫 승리 상자의 카드는 2배에 들지 않는다 — 판 카드(앞 25장)만 본다 */
    @Test
    @SuppressWarnings("unchecked")
    void doubleRewardSkipsFirstWinBox() {
        verifier.next = new ReplayVerifier.Result(MetaRules.OUTCOME_WIN, 50, 0, HASH, 0, 0, List.of(List.of("silicon"), List.of()));
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        Map<String, Object> r = result("A", id, rec(TURNS, "[]"), false);
        assertEquals(true, ((Map<String, Object>) r.get("reward")).get("first_win"));
        List<Map<String, Object>> prefix = new ArrayList<>();
        long n = 0;
        for (Map<String, Object> it : (List<Map<String, Object>>) ((Map<String, Object>) r.get("reward")).get("items")) {
            if (n >= 25) {
                break;
            }
            prefix.add(it);
            n += (Long) it.get("amount");
        }
        assertEquals(25L, n, "판 카드 25장이 앞에 (213 §5)");
        Map<String, Object> d = send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(MetaRules.doubleCards(TestEcon.DATA, prefix), d.get("items"));
    }

    /** 266 §1: 보상 2배는 하루 3번(285), 네 번째 판은 DENIED */
    @Test
    void doubleRewardThreePerDay() {
        now = START_MS + 2 * HOUR;  // KST 00:46 — 네 판(판마다 한 시간)이 같은 날
        for (int i = 0; i < 4; i++) {
            verifier.next = FakeReplayVerifier.result(2, 10, 0, HASH);
            String id = (String) soloStart("A").get("match_id");
            now += HOUR;
            assertEquals(true, result("A", id, rec(TURNS, "[]"), false).get("ok"), "판 " + i);
            Map<String, Object> d = send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
            if (i < 3) {
                assertEquals(true, d.get("ok"), "2배 " + i);
            } else {
                assertEquals("DENIED", d.get("code"), "네 번째");
            }
        }
    }

    @Test
    void doubleRewardNeedsGold() {
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_NONE, 2, 0, HASH);
        String id = (String) soloStart("A").get("match_id");
        now += HOUR;
        result("A", id, rec(TURNS, "[]"), true);
        assertEquals("DENIED",
                send("A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}").get("code"));
    }

    // ---- 요청 형식 ----

    @Test
    void malformedRequestsAreBadRequest() {
        String[] bad = {
            "{'op':'box_open','box':'normal','n':1}",
            "{'id':'x','op':'box_open','box':'normal','n':1}",
            "{'id':1,'op':'nope'}",
            "{'id':1,'op':'box_open','box':'normal','n':2}",
            "{'id':1,'op':'box_open','n':1}",
            "{'id':1,'op':'relic_draw'}",
            "{'id':1,'op':'relic_draw','n':5}",
            "{'id':1,'op':'unit_upgrade','unit':''}",
            "{'id':1,'op':'unit_upgrade','unit':'gaming_pc','cores':1}",
            "{'id':1,'op':'unit_upgrade','unit':'gaming_pc','cores':true,'cost':'2'}",
            "{'id':1,'op':'unit_upgrade','unit':'gaming_pc','cores':true,'cost':-1}",
            "{'id':1,'op':'unit_upgrade','unit':'" + "x".repeat(65) + "'}",
            "{'id':1,'op':'pass_claim','tier':1}",
            "{'id':1,'op':'pass_claim','tier':1,'premium':1}",
            "{'id':1,'op':'solo_start','difficulty':2}",
            "{'id':1,'op':'daily_buy','day':1}",
            "{'id':1,'op':'daily_buy','slot':'0','day':1}",
            "{'id':1,'op':'daily_buy','slot':1.5,'day':1}",
            "{'id':1,'op':'daily_buy','slot':0}",
            "{'id':1,'op':'daily_buy','slot':0,'day':'1'}",
            "{'id':1,'op':'daily_buy','slot':0,'day':1,'refresh':'0'}",
            "{'id':1,'op':'daily_refresh','day':1}",
            "{'id':1,'op':'daily_refresh','refresh':0}",
            "{'id':1,'op':'daily_refresh','day':1,'refresh':1.5}",
            "{'id':1,'op':'ad_reward','kind':'double_reward'}",
            "{'id':1,'op':'purchase','product':'diamonds_s'}",
            "{'id':1,'op':'match_result','match_id':'m','recording':[],'forfeit':false}",
            "{'id':1,'op':'match_result','match_id':'m','recording':{}}",
            "{'id':1,'op':'solo_start','difficulty':0,'tutorial':'yes'}",
        };
        for (String b : bad) {
            boolean thrown = false;
            try {
                MetaOp.parse(TestJson.tree(b.replace('\'', '"')));
            } catch (BadRequest e) {
                thrown = true;
            }
            assertTrue(thrown, b);
        }
    }

    // ---- 웨이퍼 (119) ----

    long nowSec() {
        return now / 1000;
    }

    void setWafers(String account, long wafers, long waferAt) {
        eco.profile(account);
        String data = store.profiles.get(account).data().replace("\"wafers\":-1,\"wafer_at\":0",
                "\"wafers\":" + wafers + ",\"wafer_at\":" + waferAt);
        store.profiles.put(account, new com.fabdefense.server.game.AccountStore.StoredProfile(1, data));
    }

    @Test
    void soloStartSpendsWafers() {
        Map<String, Object> r = soloStart("A");
        assertEquals(25L, data(r).get("wafers"));
        assertEquals(nowSec(), data(r).get("wafer_at"));
        assertEquals(2L, r.get("rev"), "웨이퍼가 바뀌었으므로 저장한다");
        assertEquals(2, storedRev("A"));
    }

    @Test
    void soloStartWithoutWafersIsRefused() {
        setWafers("A", 4, nowSec());
        Map<String, Object> r = send("A", "{'id':1,'op':'solo_start','difficulty':0}");
        assertEquals(false, r.get("ok"));
        assertEquals("NO_WAFERS", r.get("code"));
        assertNull(r.get("match_id"));
        assertEquals(0, eco.book().size(), "장부에 넣지 않는다");
        assertEquals(4L, data(r).get("wafers"));
    }

    @Test
    void wafersRegenerateByServerClock() {
        setWafers("A", 20, nowSec() - 360 * 3 - 10);
        Map<String, Object> r = soloStart("A");
        assertEquals(18L, data(r).get("wafers"), "20 + 3 − 5");
        assertEquals(nowSec() - 10, data(r).get("wafer_at"), "나머지 10초는 남는다");
        setWafers("B", 4, nowSec() - 360);
        assertEquals(true, send("B", "{'id':1,'op':'solo_start','difficulty':0}").get("ok"), "4 + 1 = 5");
    }

    @Test
    void waferRefillCostsDiamonds() {
        Map<String, Object> r = send("A", "{'id':1,'op':'wafer_refill'}");
        assertEquals(true, r.get("ok"));
        assertEquals(60L, data(r).get("wafers"), "가득 30 + 30 (상한 넘김)");
        assertEquals(70L, data(r).get("diamonds"), "100 − 30");
        send("A", "{'id':2,'op':'wafer_refill'}");
        send("A", "{'id':3,'op':'wafer_refill'}");
        Map<String, Object> no = send("A", "{'id':4,'op':'wafer_refill'}");
        assertEquals("DENIED", no.get("code"), "다이아 10 < 30");
        assertEquals(120L, data(no).get("wafers"));
    }

    @Test
    void wafersAdTwiceADay() {
        assertEquals(35L, data(send("A", "{'id':1,'op':'ad_reward','kind':'wafers'}")).get("wafers"));
        Map<String, Object> r = send("A", "{'id':2,'op':'ad_reward','kind':'wafers'}");
        assertEquals(40L, data(r).get("wafers"));
        assertEquals(List.of(Map.of("kind", "wafers", "amount", 5L)), r.get("items"));
        assertEquals("DENIED", send("A", "{'id':3,'op':'ad_reward','kind':'wafers'}").get("code"));
    }

    @Test
    void canStartCoopChecksWafers() {
        assertTrue(eco.canStartCoop("A"));
        setWafers("B", 4, nowSec());
        assertFalse(eco.canStartCoop("B"));
    }

    @Test
    void coopSpendSpendsEachSeatAndPushesProfile() {
        setWafers("B", 3, nowSec());
        FakeClient cb = new FakeClient();
        eco.coopSpend("m1", List.of("A", "B"), List.of(c, cb));
        assertEquals(25L, data(c.last("profile")).get("wafers"));
        assertEquals(2L, c.last("profile").get("rev"));
        assertEquals(3L, data(cb.last("profile")).get("wafers"), "289 §10: 모자라면 쓰지 않는다 (그 자리 보상 없음)");
        assertEquals(1, storedRev("B"), "저장하지 않는다");
    }

    /** 8q 리뷰 I2: 검증 대기열이 가득해도 협동 웨이퍼는 쓴다 (실행기를 쓰지 않는다) */
    @Test
    void coopSpendDoesNotDependOnVerifyQueue() {
        rejectExecutor = true;
        eco.coopSpend("m1", List.of("A"), List.of(c));
        assertEquals(25L, data(c.last("profile")).get("wafers"));
    }

    // ---- 메시지 함 (179 §3) ----

    @SuppressWarnings("unchecked")
    static List<String> mailIds(Map<String, Object> r) {
        return ((List<Object>) r.get("mails")).stream().map(m -> ((JsonNode) TestJson.JSON.valueToTree(m)).get("id").asString())
                .toList();
    }

    @Test
    void mailListStoredMailsForAccount() {
        long sec = now / 1000;
        store.addMail(null, "{\"ko\":\"모두\"}", "{\"ko\":\"b\"}", "[]", sec - 10, 0);
        long mine = store.addMail("A", "{\"ko\":\"나\"}", "{\"ko\":\"b\"}", "[]", sec - 5, sec + 86400);
        store.addMail("B", "{\"ko\":\"남\"}", "{\"ko\":\"b\"}", "[]", sec, 0);
        store.addMail(null, "{\"ko\":\"지남\"}", "{\"ko\":\"b\"}", "[]", sec - 100, sec - 1);
        send("A", "{'id':1,'op':'tutorial_reward'}");
        long rev = storedRev("A");
        Map<String, Object> r = send("A", "{'id':2,'op':'mail_list'}");
        assertEquals(true, r.get("ok"));
        assertEquals(List.of("m" + mine, "m1"), mailIds(r), "새것부터, 남의 것·기한 지난 것 빼고 (게임 안 우편은 없다)");
        assertEquals(rev, storedRev("A"), "목록은 프로필을 바꾸지 않는다");
    }

    @Test
    @SuppressWarnings("unchecked")
    void mailClaimGrantsOnceAndRecords() {
        long id = store.addMail(null, "{\"ko\":\"환영\"}", "{\"ko\":\"b\"}",
                "[{\"kind\":\"gold\",\"min\":1000,\"max\":1000}]", now / 1000, 0);
        Map<String, Object> r = send("A", "{'id':1,'op':'mail_claim','mail':'m" + id + "'}");
        assertEquals(true, r.get("ok"));
        assertEquals(List.of(Map.of("kind", "gold", "amount", 1000L)), r.get("items"));
        assertEquals(1500L, gold(r));
        assertEquals(List.of("m" + id), data(r).get("mail_claimed"));
        assertEquals("DENIED", send("A", "{'id':2,'op':'mail_claim','mail':'m" + id + "'}").get("code"), "두 번은 안 된다");
        assertEquals(List.of(), mailIds(send("A", "{'id':3,'op':'mail_list'}")));
        assertEquals("DENIED", send("A", "{'id':4,'op':'mail_claim','mail':'*'}").get("code"), "받을 것이 없다");
    }

    @Test
    @SuppressWarnings("unchecked")
    void mailClaimAllAndStoredItems() {
        long sec = now / 1000;
        long id = store.addMail("A", "{\"ko\":\"t\"}", "{\"ko\":\"b\"}",
                "[{\"kind\":\"diamonds\",\"min\":50,\"max\":50}]", sec, 0);
        store.addMail(null, "{\"ko\":\"t\"}", "{\"ko\":\"b\"}", "[]", sec, sec + 10);
        now += 20_000;
        Map<String, Object> r = send("A", "{'id':1,'op':'mail_claim','mail':'*'}");
        assertEquals(true, r.get("ok"));
        assertEquals(150L, data(r).get("diamonds"));
        assertEquals(List.of("m" + id), data(r).get("mail_claimed"), "기한 지난 우편은 받지 않는다");
        assertEquals("DENIED", send("B", "{'id':1,'op':'mail_claim','mail':'m" + id + "'}").get("code"),
                "남의 우편");
    }

    // ---- 264 §7-4: 광고 확인 문 ----

    /** 가짜 문: check는 next를 답하고, claim은 claimOk. 부른 것을 적는다 */
    static final class FakeGate implements AdGate {
        String next;
        boolean claimOk = true;
        final List<String> calls = new ArrayList<>();

        @Override
        public String check(String account, String kind, String nonce) {
            calls.add("check " + account + " " + kind + " " + nonce);
            return next;
        }

        @Override
        public boolean claim(String account, String kind, String nonce) {
            calls.add("claim " + account + " " + kind + " " + nonce);
            return claimOk;
        }
    }

    static final String NONCE = "0123456789abcdef0123456789abcdef";

    @Test
    void adRewardPassesGateThenClaims() {
        FakeGate g = new FakeGate();
        eco.setAdGate(g);
        long g0 = gold(send("A", "{'id':1,'op':'mail_list'}"));
        g.next = "AD_PENDING";
        Map<String, Object> r = send("A", "{'id':2,'op':'ad_reward','kind':'gold','nonce':'" + NONCE + "'}");
        assertEquals("AD_PENDING", r.get("code"));
        assertEquals(g0, gold(r), "지급 없음");
        assertEquals(List.of("check A gold " + NONCE), g.calls);
        g.next = null;
        g.calls.clear();
        r = send("A", "{'id':3,'op':'ad_reward','kind':'gold','nonce':'" + NONCE + "'}");
        assertEquals(true, r.get("ok"));
        assertEquals(g0 + 200, gold(r));
        assertEquals(List.of("check A gold " + NONCE, "claim A gold " + NONCE), g.calls);
        // 그사이 다른 요청이 같은 nonce를 썼다: 지급 취소
        g.claimOk = false;
        long rev = storedRev("A");
        r = send("A", "{'id':4,'op':'ad_reward','kind':'gold','nonce':'" + NONCE + "'}");
        assertEquals("AD_USED", r.get("code"));
        assertEquals(g0 + 200, gold(r));
        assertEquals(rev, storedRev("A"), "저장하지 않는다");
        // 옛 앱: nonce 없음 → 문에 null
        g.claimOk = true;
        g.calls.clear();
        assertEquals(true, send("A", "{'id':5,'op':'ad_reward','kind':'gold'}").get("ok"));
        assertEquals(List.of("check A gold null", "claim A gold null"), g.calls);
        // 하루 횟수(3번)가 끝났으면 문을 보지 않고 DENIED (nonce를 쓰지 않는다)
        assertEquals(true, send("A", "{'id':6,'op':'ad_reward','kind':'gold'}").get("ok"));
        g.calls.clear();
        assertEquals("DENIED", send("A", "{'id':6,'op':'ad_reward','kind':'gold','nonce':'" + NONCE + "'}").get("code"));
        assertEquals(List.of(), g.calls);
    }

    @Test
    void adFreeSkipsGate() {
        FakeGate g = new FakeGate();
        g.next = "AD_UNVERIFIED";
        eco.setAdGate(g);
        assertEquals(true, send("A", "{'id':1,'op':'purchase','product':'ad_free','receipt':'fake:ad_free:1'}").get("ok"));
        assertEquals(true, send("A", "{'id':2,'op':'ad_reward','kind':'wafers'}").get("ok"));
        assertEquals(true, send("A", "{'id':3,'op':'daily_refresh','day':20717,'refresh':0}").get("ok"));
        assertEquals(true, send("A", "{'id':4,'op':'daily_refresh','day':20717,'refresh':1}").get("ok"));
        assertEquals(List.of(), g.calls, "광고 건너뛰기는 문을 보지 않는다");
    }

    @Test
    void dailyRefreshGateOnlyOnAdTurn() {
        FakeGate g = new FakeGate();
        eco.setAdGate(g);
        assertEquals(true, send("A", "{'id':1,'op':'daily_refresh','day':20717,'refresh':0}").get("ok"));
        assertEquals(List.of(), g.calls, "무료 차례");
        g.next = "AD_UNVERIFIED";
        Map<String, Object> r = send("A", "{'id':2,'op':'daily_refresh','day':20717,'refresh':1,'nonce':'" + NONCE + "'}");
        assertEquals("AD_UNVERIFIED", r.get("code"));
        assertEquals(1L, ((Map<?, ?>) data(r).get("daily")).get("refresh"), "안 바뀜");
        g.next = null;
        g.calls.clear();
        r = send("A", "{'id':3,'op':'daily_refresh','day':20717,'refresh':1,'nonce':'" + NONCE + "'}");
        assertEquals(true, r.get("ok"));
        assertEquals(List.of("check A shop_refresh " + NONCE, "claim A shop_refresh " + NONCE), g.calls);
        g.calls.clear();
        assertEquals("DENIED", send("A", "{'id':4,'op':'daily_refresh','day':20717,'refresh':1}").get("code"));
        assertEquals(List.of(), g.calls, "본 횟수가 틀리면 문 앞에서 거절");
    }

    @Test
    void doubleRewardGate() {
        FakeGate g = new FakeGate();
        eco.setAdGate(g);
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        String dbl = "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "','nonce':'" + NONCE + "'}";
        g.next = "AD_PENDING";
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        Map<String, Object> d = send("A", dbl);
        assertEquals("AD_PENDING", d.get("code"));
        assertEquals(g0, gold(d));
        g.next = null;
        g.calls.clear();
        d = send("A", dbl);
        assertEquals(true, d.get("ok"));
        assertTrue(gold(d) > g0);
        assertEquals(List.of("check A double_reward " + NONCE, "claim A double_reward " + NONCE), g.calls);
        g.calls.clear();
        assertEquals(true, send("A", dbl).get("ok"), "이미 2배: 같은 답");
        assertEquals(List.of(), g.calls);
    }

    @Test
    void metaOpNonce() throws BadRequest {
        MetaOp op = MetaOp.parse(TestJson.tree("{\"id\":1,\"op\":\"ad_reward\",\"kind\":\"gold\",\"nonce\":\"" + NONCE + "\"}"));
        assertEquals(NONCE, op.nonce());
        assertNull(MetaOp.parse(TestJson.tree("{\"id\":1,\"op\":\"ad_reward\",\"kind\":\"gold\"}")).nonce());
        assertEquals("0123456789abcdef", MetaOp.parse(TestJson.tree(
                "{\"id\":1,\"op\":\"daily_refresh\",\"day\":1,\"refresh\":1,\"nonce\":\"0123456789abcdef\"}")).nonce());
        assertNull(MetaOp.parse(TestJson.tree("{\"id\":1,\"op\":\"unit_upgrade\",\"unit\":\"x\",\"nonce\":\"" + NONCE + "\"}"))
                .nonce(), "다른 op는 읽지 않는다");
        for (String bad : new String[] {"\"ABCDEF0123456789\"", "\"0123\"", "12", "\"" + NONCE + "0\""}) {
            assertThrows(BadRequest.class, () -> MetaOp.parse(TestJson.tree(
                    "{\"id\":1,\"op\":\"ad_reward\",\"kind\":\"gold\",\"nonce\":" + bad + "}")), bad);
        }
    }

    // ---- 보상 무결성 보강 (289) ----

    static IntegrityProperties integrity(int maxHeld, double minSample, double untrusted, int trustedAfter,
            int perMinute, int invalidPerHour, int sandbox, List<String> allow) {
        return new IntegrityProperties(7 * 24 * HOUR, HOUR, maxHeld, minSample, untrusted, trustedAfter, perMinute,
                invalidPerHour, sandbox, allow, List.of(), true);
    }

    /**
     * 317 §4-2 (289 §4를 바꿈): 지급과 재생 줄은 한 트랜잭션 — 줄 쪽이 예외를 내면 지급도 없다 (VERIFY_UNAVAILABLE), 다시 보내면
     * 그때 한 번 지급
     */
    @Test
    void auditFailureGrantsNothing() {
        boolean[] boom = {false};
        store = new MemoryAccountStore() {
            @Override
            public synchronized int pendingAudits() {
                if (boom[0]) {
                    throw new IllegalStateException("db down");
                }
                return super.pendingAudits();
            }
        };
        audit = TestEcon.audit(0.5, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        boom[0] = true;
        Map<String, Object> r = claimed("A", id, WIN);
        assertEquals("VERIFY_UNAVAILABLE", r.get("code"), "줄을 못 쓰면 지급도 없다");
        assertEquals(g0, gold(send("A", "{'id':3,'op':'mail_list'}")), "재화 그대로");
        assertNull(store.audit(id, 0), "줄 쓰기는 실패");
        boom[0] = false;
        Map<String, Object> again = claimed("A", id, WIN);
        assertEquals(true, again.get("ok"), "다시 보내면 지급");
        long g1 = gold(again);
        assertTrue(g1 > g0);
        assertNotNull(store.audit(id, 0));
        Map<String, Object> third = claimed("A", id, WIN);
        assertEquals(again.get("reward"), third.get("reward"), "같은 보상");
        assertEquals(g1, gold(third), "또 지급하지 않는다");
    }

    /** 289 §1-2: 서버가 모르는 판 버전은 판을 시작하지 않는다 (웨이퍼를 쓰지 않음, UPDATE_REQUIRED) */
    @Test
    void unknownVersionCannotStart() {
        eco.setServerVersion("p7-999");
        Object w0 = data(send("A", "{'id':1,'op':'mail_list'}")).get("wafers");
        Map<String, Object> r = send("A", "{'id':2,'op':'solo_start','difficulty':1}");
        assertEquals("UPDATE_REQUIRED", r.get("code"));
        assertEquals(w0, data(r).get("wafers"), "웨이퍼를 쓰지 않는다");
        assertEquals(false, eco.acceptsVersion(VERSION));
        assertEquals(true, eco.acceptsVersion("p7-999"));
        // 시작한 뒤 서버가 바뀌어 모르는 버전이 된 판: 보류 줄 없이 거절
        eco.setServerVersion(null);
        String id = soloMatch();
        eco.setServerVersion("p7-999");
        assertEquals("UPDATE_REQUIRED", claimed("A", id, WIN).get("code"));
        assertNull(store.audit(id, 0));
    }

    /**
     * 289 §1-2: 받는 이전 버전(accepted-versions) 판은 바로 지급, 재생 줄은 done(version) — 기다리는 줄·보류 수에 안 든다.
     * 재생으로 풀 수 없으니 싼 검사가 걸리거나 의심 계정이면 줄 없이 DENIED
     */
    @Test
    void acceptedOldVersionPaysWithoutReplay() {
        audit = TestEcon.audit(1, 1);
        eco = economy(TestEcon.props());
        eco.setServerVersion("p7-999");
        eco.setIntegrity(IntegrityProperties.defaults().withAcceptedVersions(List.of(VERSION)));
        assertEquals(true, eco.acceptsVersion(VERSION));
        String id = soloMatch();
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        Map<String, Object> r = claimed("A", id, WIN);
        assertEquals(true, r.get("ok"));
        assertTrue(gold(r) > g0, "바로 지급");
        assertEquals("done", store.audit(id, 0).status(), "표본 1이어도 재생하지 않는다");
        assertEquals("version", store.audit(id, 0).reason());
        assertEquals(0, store.pendingAudits());
        assertEquals(0, eco.auditTick());
        assertEquals(0, verifier.seen.size());
        // 확인 못 함 표시가 있어도 (풀 길이가 없으니) 보류하지 않는다
        store.addUnverified("A", now);
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"));
        // 싼 검사에 걸림: 줄 없이 DENIED
        String odd = "{'outcome':1,'wave_reached':30,'fast_boss_kills':0,'units':[[],[]]}";
        String bad = soloMatch();
        assertEquals("DENIED", claimed("A", bad, odd).get("code"));
        assertNull(store.audit(bad, 0));
        // 의심 계정: DENIED
        store.addFlag("A", "mismatch", now);
        String flagged = soloMatch();
        assertEquals("DENIED", claimed("A", flagged, WIN).get("code"));
        assertNull(store.audit(flagged, 0));
        assertEquals(0, store.heldSince("A", 0));
    }

    /**
     * 289 §1-2: 배포 전에 만든 줄(이전 버전)은 재생하지 않고 미룬다 (까닭 version, 기다리는 줄·보류 수에서 빠짐).
     * 7일 뒤: 지급한 줄은 done (unverified 표시 없음), 보류 줄은 error + 우편
     */
    @Test
    void rowsFromPreviousVersionArePostponedThenDropped() {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String paid = soloMatch();
        assertEquals(true, claimed("A", paid, WIN).get("ok"));
        assertEquals("queued", store.audit(paid, 0).status());
        store.addFlag("B", "mismatch", now);
        String held = (String) soloStart("B").get("match_id");
        now += HOUR;
        assertEquals("HELD", claimed("B", held, WIN).get("code"));
        assertEquals(2, store.pendingAudits());
        assertEquals(1, store.heldSince("B", 0));
        // 새 데이터로 배포: 이전 버전은 받는 목록에
        eco.setServerVersion("p7-999");
        eco.setIntegrity(IntegrityProperties.defaults().withAcceptedVersions(List.of(VERSION)));
        assertEquals(2, eco.auditTick());
        for (String id : List.of(paid, held)) {
            assertEquals("version", store.audit(id, 0).reason());
            assertEquals(0, store.audit(id, 0).attempts(), "시도 수를 쓰지 않는다");
            assertEquals(now + HOUR, store.audit(id, 0).notBefore(), "1시간 뒤 (그 버전 노드가 집게)");
        }
        assertEquals(0, verifier.seen.size(), "재생하지 않는다");
        assertEquals(0, store.pendingAudits(), "기다리는 줄에 안 든다");
        assertEquals(0, store.heldSince("B", 0), "보류 수에 안 든다");
        int mails = store.recentMails(100).size();
        now += 7 * 24 * HOUR;
        assertEquals(2, eco.auditTick());
        assertEquals("done", store.audit(paid, 0).status());
        assertEquals(0, store.unverified("A"), "정직한 이전 앱 판: 표시 없음");
        assertEquals("error", store.audit(held, 0).status());
        assertEquals(mails + 1, store.recentMails(100).size(), "보류 줄은 확인 못 함 우편");
        assertEquals(0, store.heldSince("B", 0));
    }

    /** 329 §3-2·§3-3: 장부에 있는 같은 앞머리 버전은 현재 — 바로 지급하고, 표본 재생은 그 버전 데이터를 푼 폴더로 */
    @Test
    void registryVersionIsReplayedWithItsData(@TempDir Path tmp) throws Exception {
        Path real = Path.of("../client/data");
        DataSets.Bundle b = DataSets.fromDir(real);
        audit = TestEcon.audit(1, 0);
        verifier = new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, DataHash.of(real)));
        eco = economy(TestEcon.props());
        eco.setServerVersion("p7-999");
        assertEquals(false, eco.acceptsVersion(b.version()), "장부가 없으면 모르는 버전");
        Map<String, String> rows = new LinkedHashMap<>(Map.of(b.version(), b.z(), "p8-5", b.z()));
        DataSets.Store mem = new DataSets.Store() {
            @Override
            public boolean put(String version, String bundle, long nowMs) {
                rows.putIfAbsent(version, bundle);
                return true;
            }

            @Override
            public Map<String, String> readAll() {
                return rows;
            }
        };
        eco.setDataSets(new DataSets(mem, DataSets.fromDir(real), tmp, () -> now));
        assertEquals(true, eco.acceptsVersion(b.version()));
        assertEquals(false, eco.acceptsVersion("p8-5"), "앞머리가 다른 장부 줄은 이 코드로 재생할 수 없다");
        eco.meta(c, "A", b.version(), MetaOp.parse(TestJson.tree("{\"id\":1,\"op\":\"solo_start\",\"difficulty\":1}")));
        String id = (String) c.last("meta_result").get("match_id");
        now += HOUR;
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        Map<String, Object> r = claimed("A", id, WIN);
        assertEquals(true, r.get("ok"));
        assertTrue(gold(r) > g0, "바로 지급");
        assertEquals("queued", store.audit(id, 0).status(), "표본 1: 재생 줄");
        assertEquals(1, eco.auditTick());
        assertEquals(java.util.Arrays.asList(tmp.resolve(b.version())), verifier.dirs, "그 버전 폴더로 재생");
        assertEquals(DataHash.of(real), DataHash.of(tmp.resolve(b.version())));
        assertEquals("ok", store.audit(id, 0).status());
    }

    /** 329 §3-3 (리뷰 고침): 장부의 다른 버전 판은 청구 웨이브 한도·Plausibility를 그 버전 규칙으로 본다 (웨이브 수가 바뀐 조정) */
    @Test
    void registryVersionResultIsCheckedWithItsRules(@TempDir Path tmp) throws Exception {
        Path real = Path.of("../client/data");
        Path old = tmp.resolve("old");
        Files.createDirectories(old);
        for (String f : DataHash.FILES) {
            Files.copy(real.resolve(f), old.resolve(f));
        }
        int waves = MetaData.load(real).waveCount();
        String rules = Files.readString(old.resolve("rules.json"));
        String changed = rules.replaceFirst("\"wave_count\": *[0-9]+", "\"wave_count\": " + (waves + 5));
        assertNotEquals(rules, changed, "wave_count를 찾았다");
        Files.writeString(old.resolve("rules.json"), changed);
        DataSets.Bundle b = DataSets.fromDir(old);
        DataSets.Bundle own = DataSets.fromDir(real);
        eco = economy(TestEcon.props());
        eco.setServerVersion(own.version());
        Map<String, String> rows = new LinkedHashMap<>(Map.of(b.version(), b.z(), own.version(), own.z()));
        eco.setDataSets(new DataSets(new DataSets.Store() {
            @Override
            public boolean put(String version, String bundle, long nowMs) {
                return true;
            }

            @Override
            public Map<String, String> readAll() {
                return rows;
            }
        }, own, tmp.resolve("unpack"), () -> now));
        assertEquals(waves + 5, eco.checkData(b.version()).waveCount(), "그 버전 규칙");
        assertEquals(waves, eco.checkData(own.version()).waveCount(), "이 노드 버전은 노드 데이터");
        assertEquals(waves, eco.checkData("p7-1").waveCount(), "장부에 없으면 노드 데이터");
        String win55 = "{'outcome':1,'wave_reached':" + (waves + 5) + ",'fast_boss_kills':0,'units':[[],[]]}";
        eco.meta(c, "A", b.version(), MetaOp.parse(TestJson.tree("{\"id\":1,\"op\":\"solo_start\",\"difficulty\":1}")));
        String id = (String) c.last("meta_result").get("match_id");
        now += HOUR;
        long g0 = gold(send("A", "{'id':2,'op':'mail_list'}"));
        Map<String, Object> r = claimed("A", id, win55);
        assertEquals(true, r.get("ok"), "옛 버전의 끝 웨이브 승리: " + r);
        assertTrue(gold(r) > g0);
        // 같은 청구라도 이 노드 버전 판이면 이 노드 웨이브 한도를 넘는다
        eco.meta(c, "B", own.version(), MetaOp.parse(TestJson.tree("{\"id\":3,\"op\":\"solo_start\",\"difficulty\":1}")));
        String id2 = (String) c.last("meta_result").get("match_id");
        now += HOUR;
        assertEquals("VERIFY_FAILED", claimed("B", id2, win55).get("code"));
    }

    // ---- 345 §6·§7-3: 옛 앞머리(p6) 장부 판 — 1.0.10 데이터 그대로 ----

    /** 1.0.10(PROTOCOL 6) 데이터 9파일 — 클라이언트 test_old_protocol_replay가 그 녹화를 이 코드로 같은 해시로 재생한다 */
    static final Path P6_DIR = Path.of("../client/tests/fixtures/p6_721301699");
    static final long P6_HASH = 721301699L;
    static final String P6_VERSION = "p6-" + P6_HASH;

    /** 이 노드는 지금 데이터(p7), 장부에는 p6 줄(과 재생할 수 없는 p5 줄) */
    DataSets.Bundle useP6Ledger(Path tmp) {
        assertEquals(P6_HASH, DataHash.of(P6_DIR), "고정 자료 = 1.0.10 데이터");
        DataSets.Bundle own = DataSets.fromDir(Path.of("../client/data"));
        String z6 = DataSets.fromDir(P6_DIR).z();
        Map<String, String> rows = new LinkedHashMap<>(Map.of(own.version(), own.z(), P6_VERSION, z6, "p5-" + P6_HASH, z6));
        eco.setServerVersion(own.version());
        eco.setDataSets(new DataSets(new DataSets.Store() {
            @Override
            public boolean put(String version, String bundle, long nowMs) {
                rows.putIfAbsent(version, bundle);
                return true;
            }

            @Override
            public Map<String, String> readAll() {
                return rows;
            }
        }, own, tmp, () -> now));
        return own;
    }

    Map<String, Object> asApp(String version, String account, String json) {
        try {
            eco.meta(c, account, version, MetaOp.parse(TestJson.tree(json.replace('\'', '"'))));
        } catch (BadRequest e) {
            throw new AssertionError(e);
        }
        return c.last("meta_result");
    }

    Map<String, Object> asP6(String account, String json) {
        return asApp(P6_VERSION, account, json);
    }

    /**
     * 345 §6 (리뷰 고침): p6 장부 줄은 현재 — 오늘의 도전을 열고, 재생은 p6 데이터 폴더로, 해시 검사는 그 줄 앞머리(p6-)로.
     * 그래서 서버를 먼저 올려도 1.0.10이 "업데이트 필요"를 보지 않고, 그 판은 재생·순위에 든다. 다른 앞머리(p5) 장부 줄은 모른다
     */
    @Test
    @SuppressWarnings("unchecked")
    void p6LedgerVersionIsCurrentForDailyAndAudit(@TempDir Path tmp) {
        audit = TestEcon.audit(1, 0);
        verifier = new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, P6_HASH));
        eco = economy(TestEcon.props());
        useP6Ledger(tmp);
        assertEquals(true, eco.acceptsVersion(P6_VERSION));
        assertEquals(false, eco.acceptsVersion("p5-" + P6_HASH), "재생할 수 없는 앞머리");
        assertEquals(false, eco.acceptsVersion("p6-1"), "장부에 없는 p6");
        kstNoon();
        assertEquals(true, asP6("A", "{'id':1,'op':'tutorial_reward'}").get("ok"));
        // 오늘의 도전: 시작 → 청구 → 재생(p6 폴더, p6 해시) → 순위
        Map<String, Object> d = asP6("A", "{'id':2,'op':'daily_start'}");
        assertEquals(true, d.get("ok"), String.valueOf(d.get("code")));
        Map<String, Long> levels = (Map<String, Long>) ((List<Object>) ((Map<String, Object>) d.get("config"))
                .get("unit_meta_levels")).get(0);
        assertFalse(levels.containsKey("electric_car"), "그 앱이 모르는 유닛은 설정에도 없다");
        String daily = (String) d.get("match_id");
        now += HOUR;
        verifier.next = new ReplayVerifier.Result(2, 23, 0, P6_HASH, 0, 0);
        assertEquals(true, asP6("A", "{'id':3,'op':'match_result','match_id':'" + daily + "','recording':"
                + rec(TURNS, "[]") + ",'forfeit':false,'result':" + claim() + "}").get("ok"));
        assertEquals(1, eco.auditTick());
        assertEquals(List.of(tmp.resolve(P6_VERSION)), verifier.dirs, "p6 데이터 폴더로 재생");
        assertEquals(P6_HASH, DataHash.of(tmp.resolve(P6_VERSION)));
        assertEquals("ok", store.audit(daily, 0).status(), "그 줄 앞머리로 해시 검사");
        assertEquals(Map.of("won", false, "wave", 23, "rank", 1), asP6("A", "{'id':8,'op':'daily_info'}").get("me"));
        // 보통 혼자 판도 같은 줄로
        Map<String, Object> s = asP6("A", "{'id':4,'op':'solo_start','difficulty':1}");
        String solo = (String) s.get("match_id");
        now += HOUR;
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, P6_HASH);
        assertEquals(true, asP6("A", "{'id':5,'op':'match_result','match_id':'" + solo + "','recording':"
                + rec(TURNS, "[]") + ",'forfeit':false,'result':" + WIN + "}").get("ok"));
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit(solo, 0).status());
        // 재생이 다른 데이터 해시를 내면(서버 사본이 다름) 그 앞머리로도 맞지 않아 다시
        String bad = (String) asP6("A", "{'id':6,'op':'solo_start','difficulty':1}").get("match_id");
        now += HOUR;
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, P6_HASH + 1);
        asP6("A", "{'id':7,'op':'match_result','match_id':'" + bad + "','recording':" + rec(TURNS, "[]")
                + ",'forfeit':false,'result':" + WIN + "}");
        eco.auditTick();
        assertEquals("queued", store.audit(bad, 0).status(), "그 앞머리로도 맞지 않으면 다시 (data_hash)");
        assertEquals(1, store.audit(bad, 0).attempts());
    }

    /** 345 §7-3: 앱이 아는 유닛 = 장부의 그 버전 데이터 유닛, 장부에 없으면 since_protocol ≤ 앞머리, 앞머리를 모르면 거르지 않음 */
    @Test
    void knownUnitsFollowLedgerData(@TempDir Path tmp) {
        DataSets.Bundle own = useP6Ledger(tmp);
        Set<String> p6 = eco.knownUnits(P6_VERSION);
        assertEquals(MetaData.forChecks(P6_DIR).unitIds(), p6);
        assertEquals(34, p6.size());
        assertFalse(p6.contains("electric_car"));
        assertEquals(TestEcon.DATA.unitIds(), eco.knownUnits(own.version()));
        assertTrue(eco.knownUnits(own.version()).contains("electric_car"));
        assertEquals(p6, eco.knownUnits("p6-1"), "장부에 없는 p6 — 앞머리로");
        assertNull(eco.knownUnits("1.0.10"));
    }

    /**
     * 345 §7-3 (리뷰 고침): 보류 판 지급은 재생 스레드에서 한다 — 그래도 그 판 앱 버전이 아는 유닛만. p6 판 돌파 전설 카드에
     * 전기차가 없다 (같은 수의 p7 판에는 나온다)
     */
    @Test
    void heldGrantUsesTheRunAppUnits(@TempDir Path tmp) {
        audit = TestEcon.audit(0, 0);
        verifier = new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, P6_HASH));
        eco = economy(TestEcon.props());
        DataSets.Bundle own = useP6Ledger(tmp);
        assertEquals(0, heldElectricCards("P", P6_VERSION), "p6 판");
        verifier.next = FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, DataHash.of(Path.of("../client/data")));
        assertEquals("p7-" + DataHash.of(Path.of("../client/data")), own.version());
        assertTrue(heldElectricCards("Q", own.version()) > 0, "p7 판 (같은 시험이 걸러 냄을 보인다)");
    }

    /** 계정 12개가 그 버전으로 보류 판(50웨이브 승리)을 하고 재생으로 받은 전기차 카드 수 */
    long heldElectricCards(String prefix, String version) {
        long n = 0;
        for (int i = 0; i < 12; i++) {
            String acct = prefix + i;
            store.addFlag(acct, "test", now);
            String id = (String) asApp(version, acct, "{'id':1,'op':'solo_start','difficulty':1}").get("match_id");
            now += HOUR;
            assertEquals("HELD", asApp(version, acct, "{'id':2,'op':'match_result','match_id':'" + id + "','recording':"
                    + rec(TURNS, "[]") + ",'forfeit':false,'result':" + WIN + "}").get("code"));
            assertEquals(1, eco.auditTick());
            assertEquals("granted", store.audit(id, 0).status());
            for (JsonNode it : TestJson.tree(store.audit(id, 0).reward()).path("items")) {
                if ("cards".equals(it.path("kind").asString()) && "electric_car".equals(it.path("unit_id").asString())) {
                    n += it.path("amount").asLong();
                }
            }
        }
        return n;
    }

    /** 329 §3-3: 장부 묶음을 풀어 보니 해시가 버전과 다르면 그 버전은 재생하지 않고 289처럼 미룬다 */
    @Test
    void registryBundleWithWrongHashIsPostponed(@TempDir Path tmp) throws Exception {
        audit = TestEcon.audit(1, 0);
        eco = economy(TestEcon.props());
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        eco.setServerVersion("p7-999");
        DataSets.Bundle real = DataSets.fromDir(Path.of("../client/data"));
        // VERSION(p7-123) 줄에 다른 데이터 묶음
        eco.setDataSets(new DataSets(new DataSets.Store() {
            @Override
            public boolean put(String version, String bundle, long nowMs) {
                return true;
            }

            @Override
            public Map<String, String> readAll() {
                return Map.of(VERSION, real.z());
            }
        }, real, tmp, () -> now));
        assertEquals(1, eco.auditTick());
        assertEquals("version", store.audit(id, 0).reason());
        assertEquals(0, verifier.seen.size(), "재생하지 않는다");
    }

    /** 329 §3-5: data_get은 장부 묶음을 bundle로 (프로필 없음), 없으면 NOT_FOUND, 모양이 틀리면 BAD_REQUEST */
    @Test
    void dataGetServesBundles(@TempDir Path tmp) throws Exception {
        assertNull(eco.dataVersion());
        assertEquals("NOT_FOUND", send("A", "{'id':1,'op':'data_get','version':'p7-1'}").get("code"), "장부 없음");
        DataSets.Bundle b = DataSets.fromDir(Path.of("../client/data"));
        eco.setDataSets(new DataSets(null, b, tmp, () -> now));
        assertEquals(b.version(), eco.dataVersion());
        Map<String, Object> r = send("A", "{'id':2,'op':'data_get','version':'" + b.version() + "'}");
        assertEquals(true, r.get("ok"));
        assertEquals(2L, ((Number) r.get("id")).longValue());
        assertEquals(Map.of("v", b.version(), "z", b.z()), r.get("bundle"));
        assertNull(r.get("data"), "프로필을 싣지 않는다 (앱이 프로필로 받지 않게)");
        assertEquals("NOT_FOUND", send("A", "{'id':3,'op':'data_get','version':'p7-1'}").get("code"));
        for (String bad : List.of("'../x'", "'p7-'", "'P7-1'", "5", "''")) {
            assertThrows(BadRequest.class,
                    () -> MetaOp.parse(TestJson.tree(("{'id':4,'op':'data_get','version':" + bad + "}").replace('\'', '"'))), bad);
        }
        assertThrows(BadRequest.class, () -> MetaOp.parse(TestJson.tree("{\"id\":4,\"op\":\"data_get\"}")));
    }

    /** 289 리뷰: 줄 깊이 확인이 첫 auditTick부터 돈다 (Long.MIN_VALUE 넘침으로 영영 안 돌던 것) */
    @Test
    void queueDepthIsCheckedEveryMinute() {
        int[] calls = {0};
        store = new MemoryAccountStore() {
            @Override
            public synchronized int pendingAudits() {
                calls[0]++;
                return super.pendingAudits();
            }
        };
        eco = economy(TestEcon.props());
        eco.auditTick();
        assertEquals(1, calls[0], "첫 번에 본다");
        now += 30_000;
        eco.auditTick();
        assertEquals(1, calls[0], "1분 안에는 다시 보지 않는다");
        now += 30_000;
        eco.auditTick();
        assertEquals(2, calls[0]);
    }

    /** 289 §1: 확인 못 한 지급(unverified)이 있으면 다음 보상은 보류 → 재생이 맞으면 지급하고 표시를 푼다 */
    @Test
    void unverifiedAccountIsHeldUntilReplayMatches() {
        eco.profile("A");
        store.addUnverified("A", now);
        String id = soloMatch();
        assertEquals("HELD", claimed("A", id, WIN).get("code"));
        assertEquals("unverified", store.audit(id, 0).reason());
        assertEquals(1, eco.auditTick());
        assertEquals("granted", store.audit(id, 0).status());
        assertEquals(0, store.unverified("A"));
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"));
    }

    /** 289 §2: 하루 보류 줄 상한을 넘으면 줄 없이 DENIED */
    @Test
    void heldRowsPerDayAreCapped() {
        eco.setIntegrity(integrity(2, 0.05, 0.5, 5, 100, 100, 5, List.of()));
        String odd = "{'outcome':1,'wave_reached':30,'fast_boss_kills':0,'units':[[],[]]}";
        String a = soloMatch();
        assertEquals("HELD", claimed("A", a, odd).get("code"));
        assertEquals("HELD", claimed("A", soloMatch(), odd).get("code"));
        String third = soloMatch();
        assertEquals("DENIED", claimed("A", third, odd).get("code"));
        assertNull(store.audit(third, 0), "재생 줄을 만들지 않는다");
        // 보류였다가 지급된 줄도 센다
        assertEquals(true, store.updateAudit(a, 0, "held", "granted", "win_wave", null, 0, now, true, now));
        assertEquals("DENIED", claimed("A", soloMatch(), odd).get("code"));
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"), "보류가 아니면 그대로");
    }

    /** 289 §2: 기다리는 줄이 넘쳐도 표본은 0이 아니라 바닥 (min-sample) */
    @Test
    void fullQueueKeepsSampleFloor() {
        audit = new AuditProperties(1, 0, 120000, 40, 0, 3, 0, 30000); // 늘 넘침
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 1.0, 0.5, 5, 100, 100, 5, List.of()));
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        assertEquals("queued", store.audit(id, 0).status(), "바닥 1.0 → 늘 표본");
        eco.setIntegrity(integrity(10, 0.0, 0.5, 5, 100, 100, 5, List.of()));
        String id2 = soloMatch();
        assertEquals(true, claimed("A", id2, WIN).get("ok"));
        assertEquals("done", store.audit(id2, 0).status());
    }

    /** 289 §3: 확인된 줄이 적은 계정은 혼자 하기 표본을 올린다 (표본 0 = 끔은 그대로) */
    @Test
    void untrustedAccountsAreSampledMore() {
        audit = TestEcon.audit(0.000001, 0);
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 0.05, 1.0, 1, 100, 100, 5, List.of()));
        String id = soloMatch();
        assertEquals(true, claimed("A", id, WIN).get("ok"));
        assertEquals("queued", store.audit(id, 0).status(), "새 계정: 1.0");
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit(id, 0).status());
        String id2 = soloMatch();
        assertEquals(true, claimed("A", id2, WIN).get("ok"));
        assertEquals("done", store.audit(id2, 0).status(), "확인된 줄 1개 = 믿을 만함: 원래 표본");
        audit = TestEcon.audit(0, 0);
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 0.05, 1.0, 1, 100, 100, 5, List.of()));
        String id3 = (String) soloStart("B").get("match_id");
        now += HOUR;
        assertEquals(true, claimed("B", id3, WIN).get("ok"));
        assertEquals("done", store.audit(id3, 0).status(), "표본 0은 끔");
    }

    /** 289 §5: 샌드박스 결제는 계정 하루 상한, 허용 계정은 없음. 환경을 줄에 적는다 */
    @Test
    void sandboxPurchasesAreCappedPerDay() {
        receipts = (product, receipt) -> ReceiptVerifier.Verdict.ok("apple:" + receipt,
                receipt.startsWith("p") ? "production" : "sandbox");
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 0.05, 0.5, 5, 100, 100, 2, List.of("B")));
        for (int i = 1; i <= 2; i++) {
            assertEquals(true, send("A", "{'id':" + i + ",'op':'purchase','product':'diamonds_s','receipt':'s" + i + "'}")
                    .get("ok"));
        }
        assertEquals("sandbox", store.purchase("apple:s1").env());
        assertEquals("DENIED", send("A", "{'id':3,'op':'purchase','product':'diamonds_s','receipt':'s3'}").get("code"));
        assertNull(store.purchase("apple:s3"));
        assertEquals(true, send("A", "{'id':4,'op':'purchase','product':'diamonds_s','receipt':'p4'}").get("ok"),
                "운영 결제는 상한 없음");
        assertEquals("production", store.purchase("apple:p4").env());
        for (int i = 5; i <= 7; i++) {
            assertEquals(true, send("B", "{'id':" + i + ",'op':'purchase','product':'diamonds_s','receipt':'s" + i + "'}")
                    .get("ok"), "허용 계정");
        }
        now += 24 * HOUR;
        assertEquals(true, send("A", "{'id':8,'op':'purchase','product':'diamonds_s','receipt':'s8'}").get("ok"),
                "다음 날");
    }

    /**
     * 289 §8: 처음 보는 거래 1분 5번, 틀린 영수증 1시간 10번 — 넘으면 스토어에 묻지 않고 RATE_LIMITED.
     * 이미 적힌 거래 다시(dup·RECEIPT_USED)는 세지 않는다
     */
    @Test
    void purchaseAttemptsAreRateLimited() {
        int[] asked = {0};
        receipts = (product, receipt) -> {
            asked[0]++;
            return receipt.startsWith("bad") ? ReceiptVerifier.Verdict.INVALID
                    : ReceiptVerifier.Verdict.ok("apple:" + receipt, "production");
        };
        eco = economy(TestEcon.props());
        assertEquals(true, send("A", "{'id':20,'op':'purchase','product':'diamonds_s','receipt':'r1'}").get("ok"));
        for (int i = 0; i < 8; i++) {
            Map<String, Object> d = send("A", "{'id':" + (21 + i) + ",'op':'purchase','product':'diamonds_s','receipt':'r1'}");
            assertEquals(true, d.get("ok"), "앱 시작 때 다시 보냄");
            assertEquals(true, d.get("dup"));
            assertEquals("RECEIPT_USED",
                    send("D", "{'id':" + (31 + i) + ",'op':'purchase','product':'diamonds_s','receipt':'r1'}").get("code"));
        }
        for (int i = 2; i <= 5; i++) {
            assertEquals(true, send("A", "{'id':" + i + ",'op':'purchase','product':'diamonds_s','receipt':'r" + i + "'}")
                    .get("ok"));
        }
        assertEquals("RATE_LIMITED", send("A", "{'id':6,'op':'purchase','product':'diamonds_s','receipt':'r6'}")
                .get("code"));
        assertEquals(1 + 16 + 4, asked[0], "넘은 뒤에는 스토어에 묻지 않는다");
        assertEquals(true, send("B", "{'id':7,'op':'purchase','product':'diamonds_s','receipt':'r7'}").get("ok"),
                "계정마다");
        now += 61_000;
        assertEquals(true, send("A", "{'id':8,'op':'purchase','product':'diamonds_s','receipt':'r8'}").get("ok"));
        for (int i = 0; i < 10; i++) {
            if (i % 4 == 0) {
                now += 61_000;
            }
            assertEquals("RECEIPT_INVALID", send("C", "{'id':9,'op':'purchase','product':'diamonds_s','receipt':'bad" + i
                    + "'}").get("code"));
        }
        now += 61_000;
        assertEquals("RATE_LIMITED", send("C", "{'id':10,'op':'purchase','product':'diamonds_s','receipt':'ok1'}")
                .get("code"), "틀린 영수증 10번: 1시간");
        now += HOUR;
        assertEquals(true, send("C", "{'id':11,'op':'purchase','product':'diamonds_s','receipt':'ok2'}").get("ok"));
    }

    /** 289 §8: 영수증만으로 거래 키를 알면(구글·가짜) 이미 적힌 거래는 스토어에 묻지도 세지도 않는다 */
    @Test
    void knownReceiptsSkipStoreAndLimit() {
        int[] asked = {0};
        receipts = new ReceiptVerifier() {
            @Override
            public Verdict verify(String product, String receipt) {
                asked[0]++;
                return Verdict.ok("google:" + receipt, "google");
            }

            @Override
            public String knownTxKey(String receipt) {
                return "google:" + receipt;
            }
        };
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 0.05, 0.5, 5, 1, 10, 5, List.of()));
        assertEquals(true, send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'t1'}").get("ok"));
        assertEquals(1, asked[0]);
        for (int i = 0; i < 5; i++) {
            assertEquals(true, send("A", "{'id':2,'op':'purchase','product':'diamonds_s','receipt':'t1'}").get("dup"));
            assertEquals("RECEIPT_USED", send("B", "{'id':3,'op':'purchase','product':'diamonds_s','receipt':'t1'}")
                    .get("code"));
        }
        assertEquals(1, asked[0], "스토어에 묻지 않는다");
        assertEquals("RATE_LIMITED", send("A", "{'id':4,'op':'purchase','product':'diamonds_s','receipt':'t2'}")
                .get("code"), "처음 보는 거래는 1분 1번");
        assertEquals(true, send("B", "{'id':5,'op':'purchase','product':'diamonds_s','receipt':'t3'}").get("ok"),
                "B의 RECEIPT_USED는 세지 않았다");
    }

    /** 289 §7: 구글 결제는 지급 뒤 서버 확인 (이미 확인된 것·실패는 건너뜀). 확인 실패가 지급을 막지 않는다 */
    @Test
    void googlePurchaseIsAcknowledgedAfterGrant() {
        boolean[] acked = {false};
        receipts = (product, receipt) -> receipt.equals("bad") ? ReceiptVerifier.Verdict.INVALID
                : new ReceiptVerifier.Verdict(ReceiptVerifier.Status.OK, "google:" + receipt, "google", "sid_" + product,
                        receipt, acked[0]);
        eco = economy(TestEcon.props());
        List<String> calls = new ArrayList<>();
        eco.setGoogleAck((storeId, token) -> {
            calls.add(storeId + " " + token);
            throw new IllegalStateException("queue full");
        });
        assertEquals(true, send("A", "{'id':1,'op':'purchase','product':'diamonds_s','receipt':'t1'}").get("ok"));
        assertEquals(List.of("sid_diamonds_s t1"), calls);
        assertEquals(true, send("A", "{'id':2,'op':'purchase','product':'diamonds_s','receipt':'t1'}").get("dup"));
        assertEquals(2, calls.size(), "같은 거래 다시 (dup)도 확인한다");
        assertEquals("RECEIPT_INVALID", send("A", "{'id':3,'op':'purchase','product':'diamonds_s','receipt':'bad'}")
                .get("code"));
        acked[0] = true;
        assertEquals(true, send("A", "{'id':4,'op':'purchase','product':'diamonds_s','receipt':'t2'}").get("ok"));
        assertEquals(2, calls.size(), "이미 확인됨");
    }

    /** 289 §10: 협동 시작 때 웨이퍼가 모자란 자리는 쓰지 않고, 판 결과·2배는 DENIED. 짝은 그대로 */
    @Test
    void coopSeatWithoutWafersGetsNoReward() {
        coopMatch("M", false);
        setWafers("B", 3, nowSec());
        FakeClient cb = new FakeClient();
        eco.coopSpend("M", List.of("A", "B"), List.of(c, cb));
        assertEquals(25L, data(c.last("profile")).get("wafers"));
        assertEquals(3L, data(cb.last("profile")).get("wafers"));
        assertEquals(true, claimed("A", "M", WIN).get("ok"));
        assertEquals("DENIED", claimed("B", "M", WIN).get("code"));
        assertNull(store.audit("M", 1));
        assertEquals("DENIED", claimed("B", "M", WIN).get("code"), "다시 물어도");
        assertEquals("DENIED",
                send("B", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'M'}").get("code"));
    }

    // ---- 오늘의 도전 (340, 342 §2) ----

    /** KST 오프셋 (TestEcon.props 540분) */
    static final long KST_SEC = 540 * 60;

    long today() {
        return MetaRules.dailyIndex(nowSec(), KST_SEC);
    }

    /** START_MS는 KST 23시 넘어 — 다음 날 정오로 (몇 시간 지나도 같은 날) */
    void kstNoon() {
        long day = MetaRules.dailyIndex(Math.floorDiv(START_MS, 1000), KST_SEC) + 1;
        now = (day * 86400 - KST_SEC) * 1000 + 12 * HOUR;
    }

    Map<String, Object> dailyStart(String account) {
        return send(account, "{'id':5,'op':'daily_start'}");
    }

    @SuppressWarnings("unchecked")
    Map<String, Object> dailyInfo(String account) {
        Map<String, Object> r = send(account, "{'id':6,'op':'daily_info'}");
        assertEquals(true, r.get("ok"), String.valueOf(r.get("code")));
        return r;
    }

    /** 340 §1·§5: 튜토리얼을 끝낸 계정만, 하루 첫 판은 무료 → 웨이퍼 5 → NO_WAFERS, 다음 날 다시 무료. 설정은 그날 값 */
    @Test
    @SuppressWarnings("unchecked")
    void dailyStartFreeOncePerDayThenWafers() {
        kstNoon();
        assertEquals("DENIED", dailyStart("A").get("code"), "튜토리얼 전");
        assertEquals(true, send("A", "{'id':2,'op':'tutorial_reward'}").get("ok"));
        long day = today();
        Map<String, Object> r = dailyStart("A");
        assertEquals(true, r.get("ok"));
        assertEquals(true, r.get("free"));
        assertEquals(day, ((Number) r.get("day")).longValue());
        assertEquals(DailyChallenge.modifiers(day), r.get("modifiers"));
        assertEquals(day, data(r).get("daily_free_day"));
        assertEquals(-1L, data(r).get("wafers"), "무료 판은 웨이퍼를 쓰지 않는다");
        Map<String, Object> config = (Map<String, Object>) r.get("config");
        assertEquals(DailyChallenge.seed(day), ((Number) config.get("seed_value")).longValue());
        assertEquals(0, ((Number) config.get("difficulty")).intValue());
        assertEquals(true, config.get("solo"));
        assertEquals(false, config.get("tutorial"));
        assertEquals(List.of(0L, 0L), config.get("facility_bonus"), "설비 없음");
        assertEquals(List.of(Map.of(), Map.of()), config.get("relic_levels"));
        assertEquals(List.of(2L, 2L), config.get("max_speed"));
        assertEquals(DailyChallenge.modifiers(day), config.get("modifiers"));
        Map<String, Long> levels = (Map<String, Long>) ((List<Object>) config.get("unit_meta_levels")).get(0);
        for (int g = 0; g < 5; g++) {
            for (MetaData.Unit u : TestEcon.DATA.unitsOfGrade(g)) {
                assertEquals(DailyChallenge.LEVELS_BY_GRADE.get(g), levels.get(u.id()), u.id());
            }
        }
        MatchBook.Entry e = eco.book().get((String) r.get("match_id"));
        assertEquals(day, e.dailyDay);
        assertEquals("daily", Economy.mode(e));
        assertTrue(e.solo);
        long w = 30;
        for (int i = 0; i < 6; i++) {
            Map<String, Object> paid = dailyStart("A");
            assertEquals(true, paid.get("ok"));
            assertEquals(false, paid.get("free"));
            w -= 5;
            assertEquals(w, data(paid).get("wafers"));
        }
        assertEquals("NO_WAFERS", dailyStart("A").get("code"));
        now += 24 * HOUR;
        Map<String, Object> next = dailyStart("A");
        assertEquals(true, next.get("free"), "다음 날 다시 무료");
        assertEquals(day + 1, ((Number) next.get("day")).longValue());
    }

    /** 340 §1: 튜토리얼을 건너뛴 계정(보상 없음)도 보상 판을 한 번 했으면 열린다 */
    @Test
    void dailyOpensAfterFirstRewardedMatchWithoutTutorialReward() {
        kstNoon();
        assertEquals(false, dailyInfo("A").get("unlocked"));
        assertEquals(true, claimed("A", soloMatch(), WIN).get("ok"));
        assertEquals(true, dailyInfo("A").get("unlocked"));
        assertEquals(true, dailyStart("A").get("ok"));
    }

    /** 342 §2-2: 받는 이전 버전으로는 시작하지 않는다 (재생하지 않아 순위에 못 든다) — 웨이퍼·무료 판을 쓰기 전에 */
    @Test
    void dailyStartNeedsReplayableVersion() {
        kstNoon();
        send("A", "{'id':2,'op':'tutorial_reward'}");
        eco.setServerVersion("p7-999");
        eco.setIntegrity(IntegrityProperties.defaults().withAcceptedVersions(List.of(VERSION)));
        Map<String, Object> r = dailyStart("A");
        assertEquals("UPDATE_REQUIRED", r.get("code"));
        assertEquals(-1L, data(r).get("daily_free_day"));
        assertEquals(true, soloStart("A").get("ok"), "혼자 하기는 받는다");
    }

    /**
     * 340 §5: 오늘의 도전 판은 표본과 상관없이 늘 재생하고, 재생이 맞은 판만 순위에. 돌파 보상(335)은 세지 않는다. 확인 전에는
     * pending
     */
    @Test
    @SuppressWarnings("unchecked")
    void dailyResultReplayedThenRanked() {
        audit = TestEcon.audit(0.000001, 0);
        eco = economy(TestEcon.props());
        eco.setIntegrity(integrity(10, 0.000001, 0.000001, 1, 100, 100, 5, List.of()));
        kstNoon();
        send("A", "{'id':2,'op':'tutorial_reward'}");
        long day = today();
        Map<String, Object> info0 = dailyInfo("A");
        assertEquals(day, ((Number) info0.get("day")).longValue());
        assertEquals(DailyChallenge.endsAtMs(day, KST_SEC), ((Number) info0.get("ends_at_ms")).longValue());
        assertEquals(DailyChallenge.modifiers(day), info0.get("modifiers"));
        assertEquals(DailyChallenge.LEVELS_BY_GRADE, info0.get("levels_by_grade"));
        assertEquals(1, info0.get("free_left"));
        assertNull(info0.get("me"));
        assertEquals(false, info0.get("pending"));
        assertEquals(0, info0.get("players"));
        assertEquals(List.of(), info0.get("top"));
        String id = (String) dailyStart("A").get("match_id");
        now += HOUR;
        verifier.next = new ReplayVerifier.Result(2, 23, 0, HASH, 0, 0);
        Map<String, Object> r = claimed("A", id, claim());
        assertEquals(true, r.get("ok"), "보상은 혼자 하기처럼 바로");
        assertEquals(List.of(), milestonesIn(r), "돌파 보상 없음 (깬 웨이브 22여도)");
        assertEquals(0L, data(r).get("milestone_wave"));
        assertEquals("queued", store.audit(id, 0).status(), "표본과 상관없이 재생");
        assertEquals("daily", store.audit(id, 0).reason());
        Map<String, Object> waiting = dailyInfo("A");
        assertEquals(true, waiting.get("pending"));
        assertNull(waiting.get("me"), "확인 전에는 순위에 없다");
        assertEquals(0, waiting.get("free_left"));
        assertEquals(1, eco.auditTick());
        assertEquals("ok", store.audit(id, 0).status());
        Map<String, Object> info = dailyInfo("A");
        assertEquals(false, info.get("pending"));
        assertEquals(Map.of("won", false, "wave", 23, "rank", 1), info.get("me"));
        assertEquals(1, info.get("players"));
        List<Map<String, Object>> top = (List<Map<String, Object>>) info.get("top");
        assertEquals(1, top.size());
        assertEquals(1, top.get(0).get("rank"));
        assertEquals(23, top.get(0).get("wave"));
        assertEquals(true, top.get(0).get("me"));
        assertEquals(Set.of("a", "n", "num"), ((Map<String, Object>) top.get(0).get("nick")).keySet(),
                "프로필 닉네임 모양");
        // 더 낮은 판은 기록을 바꾸지 않는다. 보통 혼자 판은 순위와 상관없다
        String low = (String) dailyStart("A").get("match_id");
        now += HOUR;
        verifier.next = new ReplayVerifier.Result(2, 9, 0, HASH, 0, 0);
        claimed("A", low, claim());
        eco.auditTick();
        claimed("A", soloMatch(), WIN);
        eco.auditTick();
        assertEquals(Map.of("won", false, "wave", 23, "rank", 1), dailyInfo("A").get("me"));
        assertEquals(1, dailyInfo("A").get("players"));
    }

    /** 340 §1: 판은 시작한 날의 도전 — 자정을 넘겨 끝나도 그날 순위 (다음 날 무료 판은 그대로) */
    @Test
    @SuppressWarnings("unchecked")
    void dailyMatchCountsForStartDay() {
        audit = TestEcon.audit(0.000001, 0);
        eco = economy(TestEcon.props());
        kstNoon();
        now += 11 * HOUR + 30 * 60_000L; // KST 23:30
        send("A", "{'id':2,'op':'tutorial_reward'}");
        long day = today();
        String id = (String) dailyStart("A").get("match_id");
        now += HOUR; // 다음 날 00:30에 결과
        assertEquals(day + 1, today());
        verifier.next = new ReplayVerifier.Result(2, 14, 0, HASH, 0, 0);
        claimed("A", id, claim());
        assertEquals(false, dailyInfo("A").get("pending"), "오늘(다음 날) 판이 아니다");
        eco.auditTick();
        assertEquals(14, store.dailyScore(day, "A").wave());
        assertNull(store.dailyScore(day + 1, "A"));
        Map<String, Object> info = dailyInfo("A");
        assertNull(info.get("me"), "다음 날 순위는 비었다");
        assertEquals(1, info.get("free_left"), "다음 날 무료 판");
    }

    /** 340 §5: 재생이 청구와 다르면 순위에 넣지 않는다 (지급은 되돌린다 — 보통 판과 같은 길) */
    @Test
    void dailyMismatchNotRanked() {
        audit = TestEcon.audit(0.000001, 0);
        eco = economy(TestEcon.props());
        kstNoon();
        send("A", "{'id':2,'op':'tutorial_reward'}");
        String id = (String) dailyStart("A").get("match_id");
        now += HOUR;
        assertEquals(true, claimed("A", id, "{'outcome':2,'wave_reached':40,'fast_boss_kills':0,'units':[[],[]]}")
                .get("ok"));
        verifier.next = new ReplayVerifier.Result(2, 12, 0, HASH, 0, 0);
        eco.auditTick();
        assertEquals("revoked", store.audit(id, 0).status());
        assertNull(dailyInfo("A").get("me"));
        assertEquals(0, dailyInfo("A").get("players"));
    }

    /** 340 §5: 보류(held) 판도 재생이 맞아 지급되면 순위에 든다 */
    @Test
    void dailyHeldThenGrantedIsRanked() {
        audit = TestEcon.audit(0.000001, 0);
        eco = economy(TestEcon.props());
        kstNoon();
        send("A", "{'id':2,'op':'tutorial_reward'}");
        store.addFlag("A", "test", now); // 의심 계정 → 보류
        String id = (String) dailyStart("A").get("match_id");
        now += HOUR;
        verifier.next = new ReplayVerifier.Result(2, 17, 0, HASH, 0, 0);
        assertEquals("HELD", claimed("A", id, claim()).get("code"));
        assertEquals(true, dailyInfo("A").get("pending"));
        eco.auditTick();
        assertEquals("granted", store.audit(id, 0).status());
        assertEquals(Map.of("won", false, "wave", 17, "rank", 1), dailyInfo("A").get("me"));
        assertEquals(0L, data(c.last("profile")).get("milestone_wave"), "보류 지급도 돌파 보상 없음");
    }

    /** 340 §5 순위: 이김 → 웨이브 → 먼저 세운 기록. 같은 기록은 같은 순위. 이름은 기록 때 값, 바꾸면 오늘 줄도 */
    @Test
    @SuppressWarnings("unchecked")
    void dailyBoardOrder() {
        kstNoon();
        long day = today();
        store.putDailyScore(new AccountStore.DailyScore(day, "B", false, 30, now - 5000, "m1", 1, 2, 3));
        store.putDailyScore(new AccountStore.DailyScore(day, "C", true, 50, now - 1000, "m2", 1, 2, 4));
        store.putDailyScore(new AccountStore.DailyScore(day, "D", false, 30, now - 9000, "m3", 1, 2, 5));
        store.putDailyScore(new AccountStore.DailyScore(day, "E", false, 30, now - 9000, "m4", -1, 0, 0));
        store.putDailyScore(new AccountStore.DailyScore(day - 1, "F", true, 50, now, "m5", 1, 2, 6));
        Map<String, Object> info = dailyInfo("B");
        List<Map<String, Object>> top = (List<Map<String, Object>>) info.get("top");
        assertEquals(List.of(1, 2, 2, 4), top.stream().map(t -> t.get("rank")).toList());
        assertEquals(List.of(Map.of("a", 1L, "n", 2L, "num", 4L), Map.of("a", 1L, "n", 2L, "num", 5L)),
                top.subList(0, 2).stream().map(t -> t.get("nick")).toList());
        assertNull(top.get(2).get("nick"), "닉네임 없음");
        assertEquals(true, top.get(3).get("me"));
        assertEquals(Map.of("won", false, "wave", 30, "rank", 4), info.get("me"));
        assertEquals(4, info.get("players"));
        send("B", "{'id':7,'op':'nickname','adj':0,'noun':0}");
        AccountStore.DailyScore b = store.dailyScore(day, "B");
        assertEquals(0, b.nickA());
        assertEquals(0, b.nickN());
    }
}
