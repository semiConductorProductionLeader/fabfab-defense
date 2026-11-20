package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.BadRequest;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.MemoryAccountStore;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/** 345 §6·§7-3: 판 버전 7, 옛 앱(앞머리 6)에는 그 앱이 모르는 새 유닛(since_protocol 7) 카드를 주지 않는다 */
class CardPoolProtocolTest {
    static final MetaData D = TestEcon.DATA;

    static List<String> legends() {
        return D.unitsOfGrade(MetaRules.LEGENDARY).stream().map(MetaData.Unit::id).toList();
    }

    static List<String> legendsFor(int protocol) {
        return ScopedValue.where(MetaData.CLIENT_PROTOCOL, protocol).call(CardPoolProtocolTest::legends);
    }

    @Test
    void protocolIsSeven() {
        assertEquals(7, Economy.PROTOCOL);
        assertEquals("p7-", Economy.VERSION_PREFIX);
    }

    @Test
    void protocolOfVersion() {
        assertEquals(7, Economy.protocolOf("p7-123"));
        assertEquals(6, Economy.protocolOf("p6-1"));
        assertEquals(-1, Economy.protocolOf(null));
        assertEquals(-1, Economy.protocolOf("x7-1"));
        assertEquals(-1, Economy.protocolOf("p-1"));
    }

    @Test
    void electricCarIsNewInSeven() {
        MetaData.Unit ev = D.unit("electric_car");
        assertEquals(MetaRules.LEGENDARY, ev.grade());
        assertEquals(7, ev.sinceProtocol());
        assertEquals(0, D.unit("satellite").sinceProtocol(), "since_protocol이 없으면 0 (늘)");
    }

    @Test
    void cardPoolDependsOnClientProtocol() {
        assertEquals(9, legends().size(), "묶지 않으면 모두 (운영자 우편 고르기 등)");
        assertTrue(legends().contains("electric_car"));
        assertEquals(8, legendsFor(6).size());
        assertFalse(legendsFor(6).contains("electric_car"));
        assertEquals(legends(), legendsFor(7));
        assertEquals(legends(), legendsFor(8));
        assertEquals(D.unitsOfGrade(3), ScopedValue.where(MetaData.CLIENT_PROTOCOL, 6).call(() -> D.unitsOfGrade(3)), "다른 등급은 그대로");
    }

    /** meta 요청의 판 버전으로 묶인다: p6 앱이 연 전설 상자에는 전기차가 없고, p7 앱에는 나온다 */
    @Test
    void legendaryBoxesFollowRequestVersion() {
        assertEquals(0, electricCards("p6-1"), "옛 앱");
        assertTrue(electricCards(EconomyTest.VERSION) > 0, "새 앱");
    }

    @SuppressWarnings("unchecked")
    static long electricCards(String version) {
        MemoryAccountStore store = new MemoryAccountStore();
        Economy eco = TestEcon.economy(store, () -> 1_790_000_000_000L);
        FakeClient c = new FakeClient();
        long n = 0;
        for (int i = 0; i < 40; i++) {
            eco.profile("A");
            var sp = store.profiles.get("A");
            String data = sp.data().replaceFirst("\"diamonds\":\\d+", "\"diamonds\":1000");
            store.profiles.put("A", new com.fabdefense.server.game.AccountStore.StoredProfile(sp.rev(), data));
            try {
                eco.meta(c, "A", version, MetaOp.parse(TestJson.tree(
                        ("{'id':" + (i + 1) + ",'op':'box_open','box':'legendary','n':1}").replace('\'', '"'))));
            } catch (BadRequest e) {
                throw new AssertionError(e);
            }
            Map<String, Object> r = c.last("meta_result");
            assertEquals(true, r.get("ok"), String.valueOf(r));
            for (Map<String, Object> it : (List<Map<String, Object>>) r.get("items")) {
                if ("cards".equals(it.get("kind")) && "electric_car".equals(it.get("unit_id"))) {
                    n += (Long) it.get("amount");
                }
            }
        }
        return n;
    }

    @Test
    void acceptedOldPrefixIsNotWarned() {
        assertTrue(IntegrityConfig.acceptedVersionLooksRight("p6-3328021294"), "PROTOCOL을 올린 출시의 옛 앱");
        assertTrue(IntegrityConfig.acceptedVersionLooksRight("p7-1"));
        assertFalse(IntegrityConfig.acceptedVersionLooksRight("p8-1"), "더 높은 앞머리는 이 코드가 모른다");
        assertFalse(IntegrityConfig.acceptedVersionLooksRight("p6-"));
        assertFalse(IntegrityConfig.acceptedVersionLooksRight("1.0.10"));
    }
}
