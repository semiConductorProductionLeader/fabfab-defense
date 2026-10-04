package com.fabdefense.server.admin;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.econ.ProgressPresets;
import com.fabdefense.server.econ.TestEcon;
import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.FakeTimers;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.MemoryAccountStore;
import com.fabdefense.server.game.TestProps;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

/** 구현사항 295: 운영자 계정 진행 보기·초기화·프리셋 — 보호, 확인 id, 연결에 profile, 결제 줄 그대로 */
class AdminProgressControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;
    static final MetaData DATA = MetaData.load(Path.of("../client/data"));

    MemoryAccountStore store;
    Lobby lobby;
    AdminProgressController ctl;
    FakeClient c;
    String id;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        Accounts accounts = new Accounts(store, new Random(3), () -> 1000L, TestProps.props());
        var eco = TestEcon.economy(store, () -> 1_790_000_000_000L);
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts, eco);
        ctl = new AdminProgressController(eco, store, ProgressPresets.load(DATA), new AdminProperties(TOKEN));
        c = new FakeClient();
        lobby.handle(c, hello("p3-1"));
        lobby.handle(c, register());
        id = (String) c.last("registered").get("account_id");
        lobby.handle(c, profileGet());
    }

    static MockHttpServletRequest req(String token, String body) {
        return AdminMailControllerTest.req("127.0.0.1", token, body);
    }

    @Test
    void guarded() {
        var off = new AdminProgressController(null, store, ProgressPresets.empty(), new AdminProperties(""));
        assertEquals(404, off.view(AdminMailControllerTest.req("127.0.0.1", TOKEN), id).getStatusCode().value());
        assertEquals(404, off.presets(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getStatusCode().value());
        String body = "{\"confirm\":\"" + id + "\"}";
        assertEquals(403, ctl.reset(AdminMailControllerTest.req("10.0.0.5", TOKEN, body), id).getStatusCode().value());
        assertEquals(403, ctl.reset(req("nope", body), id).getStatusCode().value());
        assertEquals(403, ctl.preset(req(null, body), id).getStatusCode().value());
        assertEquals(403, ctl.view(AdminMailControllerTest.req("172.17.0.1", TOKEN), id).getStatusCode().value());
        assertEquals(403, ctl.presets(AdminMailControllerTest.req("127.0.0.1", "x")).getStatusCode().value());
    }

    @Test
    void viewsAccount() {
        var r = ctl.view(AdminMailControllerTest.req("127.0.0.1", TOKEN), id);
        assertEquals(200, r.getStatusCode().value());
        assertEquals(id, r.getBody().get("account"));
        @SuppressWarnings("unchecked")
        Map<String, Object> p = (Map<String, Object>) r.getBody().get("profile");
        assertEquals(500L, p.get("gold"));
        assertNotNull(p.get("grade_avg"));
        assertNotNull(r.getBody().get("flags"));
        assertEquals(400, ctl.view(AdminMailControllerTest.req("127.0.0.1", TOKEN), "abc").getStatusCode().value());
        assertEquals(404, ctl.view(AdminMailControllerTest.req("127.0.0.1", TOKEN), "ABCDEFGHJK").getStatusCode().value());
    }

    @Test
    void presetsListed() {
        var r = ctl.presets(AdminMailControllerTest.req("127.0.0.1", TOKEN));
        assertEquals(200, r.getStatusCode().value());
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> list = (List<Map<String, Object>>) r.getBody().get("presets");
        assertEquals(6, list.size());
        assertEquals("f2p_d7", list.get(0).get("name"));
        assertNotNull(list.get(0).get("summary"));
    }

    @Test
    void resetNeedsConfirmAndPushesProfile() {
        store.addPurchase("fake:ad_free:9", id, "ad_free", 5);
        assertEquals(400, ctl.reset(req(TOKEN, "{}"), id).getStatusCode().value());
        assertEquals(400, ctl.reset(req(TOKEN, "{\"confirm\":\"ABCDEFGHJK\"}"), id).getStatusCode().value());
        assertEquals(400, ctl.reset(req(TOKEN, "not json"), id).getStatusCode().value());
        long rev = store.loadProfile(id).rev();
        int before = c.of("profile").size();

        var r = ctl.reset(req(TOKEN, "{\"confirm\":\"" + id + "\"}"), id);
        assertEquals(200, r.getStatusCode().value());
        assertEquals("reset", r.getBody().get("action"));
        assertEquals(rev + 1, r.getBody().get("rev"));
        assertEquals(before + 1, c.of("profile").size(), "연결된 앱이 새 프로필을 받는다");
        assertEquals(rev + 1, c.last("profile").get("rev"));
        assertEquals(1, store.purchasesOf(id, 100).size(), "결제 줄 그대로");
        assertNotNull(store.secretHash(id), "계정·기기 키 그대로");
        assertEquals(404, ctl.reset(req(TOKEN, "{\"confirm\":\"ABCDEFGHJK\"}"), "ABCDEFGHJK").getStatusCode().value());
    }

    @Test
    void presetApplies() {
        assertEquals(400, ctl.preset(req(TOKEN, "{\"confirm\":\"" + id + "\",\"preset\":\"nope\"}"), id)
                .getStatusCode().value());
        assertEquals(400, ctl.preset(req(TOKEN, "{\"confirm\":\"" + id + "\"}"), id).getStatusCode().value());
        var r = ctl.preset(req(TOKEN, "{\"confirm\":\"" + id + "\",\"preset\":\"f2p_d120\"}"), id);
        assertEquals(200, r.getStatusCode().value());
        assertEquals("f2p_d120", r.getBody().get("preset"));
        @SuppressWarnings("unchecked")
        Map<String, Object> data = (Map<String, Object>) c.last("profile").get("data");
        @SuppressWarnings("unchecked")
        Map<String, Object> levels = (Map<String, Object>) data.get("unit_levels");
        assertEquals(ProgressPresets.load(DATA).get("f2p_d120").unitLevels().size(), levels.size());
        assertEquals(true, data.get("tutorial_rewarded"));
    }
}
