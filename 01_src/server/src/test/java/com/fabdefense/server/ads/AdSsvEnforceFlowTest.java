package com.fabdefense.server.ads;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.MetaOp;
import com.fabdefense.server.econ.TestEcon;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.store.JdbcAccountStore;
import java.util.Map;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;

/**
 * 289 §11: enforce 방식을 끝에서 끝까지 — 서명된 구글 콜백이 오기 전에는 AD_PENDING,
 * 콜백(받는 곳 → ad_views) 뒤에는 지급, 같은 nonce 다시는 AD_USED.
 */
class AdSsvEnforceFlowTest {
    static final String NONCE = "00112233445566778899aabbccddeeff";
    long now = 1_790_000_000_000L;

    @Test
    void enforceWaitsForSignedCallbackThenPaysOnce() throws Exception {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:ads_enforce_flow;DB_CLOSE_DELAY=-1");
        JdbcAccountStore accounts = new JdbcAccountStore(h2);
        AdViewStore views = new AdViewStore(h2);
        AdsProperties props = new AdsProperties("enforce", "ca-app-pub-1/2", "u", 30);
        props.check();
        Economy eco = TestEcon.economy(accounts, () -> now);
        eco.setAdGate(new AdViewGate(props.mode(), views, () -> now));
        AdMobSsvController ssv = new AdMobSsvController(
                new AdMobSsv(id -> id.equals("42") ? AdMobSsvTest.KEY.getPublic() : null), views, props, () -> now);
        FakeClient c = new FakeClient();
        String op = "{\"id\":1,\"op\":\"ad_reward\",\"kind\":\"gold\",\"nonce\":\"" + NONCE + "\"}";

        assertEquals("AD_PENDING", send(eco, c, op).get("code"), "콜백 전");
        // 허용하지 않는 광고 단위의 콜백은 적지 않는다
        assertEquals("ignored", ssv.handle(AdMobSsvTest.signedQuery(AdMobSsvTest.KEY, "42",
                AdMobSsvTest.content("ca-app-pub-9%2F9", "gold." + NONCE, "A"))).getBody());
        assertEquals("AD_PENDING", send(eco, c, op).get("code"));
        // 서명 틀림
        assertEquals(403, ssv.handle(AdMobSsvTest.signedQuery(AdMobSsvTest.OTHER, "42",
                AdMobSsvTest.content("ca-app-pub-1%2F2", "gold." + NONCE, "A"))).getStatusCode().value());
        assertEquals("AD_PENDING", send(eco, c, op).get("code"));
        // 구글 콜백
        assertEquals("ok", ssv.handle(AdMobSsvTest.signedQuery(AdMobSsvTest.KEY, "42",
                AdMobSsvTest.content("ca-app-pub-1%2F2", "gold." + NONCE, "A"))).getBody());
        Map<String, Object> r = send(eco, c, op);
        assertEquals(true, r.get("ok"), r.toString());
        assertEquals("AD_USED", send(eco, c, op).get("code"), "같은 nonce 두 번");
    }

    static Map<String, Object> send(Economy eco, FakeClient c, String json) throws Exception {
        eco.meta(c, "A", "p6-0", MetaOp.parse(JsonMapper.builder().build().readTree(json)));
        return c.last("meta_result");
    }
}
