package com.fabdefense.server.admin;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.GoogleVoidedPoller;
import com.fabdefense.server.econ.TestEcon;
import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.FakeTimers;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.MemoryAccountStore;
import com.fabdefense.server.game.TestProps;
import java.util.List;
import java.util.Map;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 246 §10: 운영자 결제 회수·되돌림, 로그인한 연결에 프로필 밀어 주기 (§7) */
class AdminPurchaseControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;

    MemoryAccountStore store;
    Economy eco;
    Lobby lobby;
    AdminPurchaseController ctl;
    FakeClient c;
    String id;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        Accounts accounts = new Accounts(store, new Random(3), () -> 1000L, TestProps.props());
        eco = TestEcon.economy(store, () -> 1000L);
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts, eco);
        ctl = new AdminPurchaseController(eco, store, null, new AdminProperties(TOKEN));
        c = new FakeClient();
        lobby.handle(c, hello("p3-1"));
        lobby.handle(c, register());
        id = (String) c.last("registered").get("account_id");
        eco.profile(id);
        var sp = store.profiles.get(id);
        assertTrue(store.putProfileWithPurchase(id, sp.rev() + 1, sp.data(), 900, "fake:diamonds_s:1", "diamonds_s",
                "[{\"kind\":\"diamonds\",\"amount\":120}]"));
    }

    static String j(String s) {
        return s.replace('\'', '"');
    }

    @Test
    @SuppressWarnings("unchecked")
    void revokeRestoreAndListWithPush() {
        int before = c.of("profile").size();
        var r = ctl.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN, j("{'tx':'fake:diamonds_s:1','reason':'chargeback'}")));
        assertEquals(200, r.getStatusCode().value());
        assertEquals("REVOKED", r.getBody().get("result"));
        assertEquals(before + 1, c.of("profile").size(), "로그인한 연결에 새 프로필");
        Map<String, Object> pushed = c.last("profile");
        assertEquals(store.profiles.get(id).rev(), ((Number) pushed.get("rev")).longValue());

        assertEquals("ALREADY", ctl.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN, j("{'tx':'fake:diamonds_s:1'}")))
                .getBody().get("result"));
        var l = ctl.list(AdminMailControllerTest.req("127.0.0.1", TOKEN), id);
        assertEquals(1, l.getBody().get("refunds"));
        List<Map<String, Object>> rows = (List<Map<String, Object>>) l.getBody().get("purchases");
        assertEquals(1, rows.size());
        assertEquals("chargeback", rows.get(0).get("revoke_reason"));

        r = ctl.restore(AdminMailControllerTest.req("127.0.0.1", TOKEN, j("{'tx':'fake:diamonds_s:1'}")));
        assertEquals("RESTORED", r.getBody().get("result"));
        assertEquals("NOT_REVOKED", ctl.restore(AdminMailControllerTest.req("127.0.0.1", TOKEN, j("{'tx':'fake:diamonds_s:1'}")))
                .getBody().get("result"));
        assertEquals("UNKNOWN", ctl.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN, j("{'tx':'fake:x'}")))
                .getBody().get("result"));
    }

    @Test
    void guardedAndValidated() {
        String body = j("{'tx':'fake:diamonds_s:1'}");
        assertEquals(403, ctl.revoke(AdminMailControllerTest.req("10.0.0.5", TOKEN, body)).getStatusCode().value());
        assertEquals(403, ctl.restore(AdminMailControllerTest.req("127.0.0.1", "nope", body)).getStatusCode().value());
        assertEquals(403, ctl.list(AdminMailControllerTest.req("127.0.0.1", null), id).getStatusCode().value());
        var off = new AdminPurchaseController(eco, store, null, new AdminProperties(""));
        assertEquals(404, off.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN, body)).getStatusCode().value());
        assertEquals(400, ctl.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN, "{}")).getStatusCode().value());
        assertEquals(400, ctl.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN, "nope")).getStatusCode().value());
        assertEquals(400, ctl.revoke(AdminMailControllerTest.req("127.0.0.1", TOKEN,
                j("{'tx':'fake:diamonds_s:1','reason':'" + "x".repeat(65) + "'}"))).getStatusCode().value());
        assertEquals(400, ctl.list(AdminMailControllerTest.req("127.0.0.1", TOKEN), "abc").getStatusCode().value());
        assertNull(store.purchase("fake:diamonds_s:1").revokedAt(), "거부된 요청은 회수하지 않는다");
        assertEquals(409, ctl.googlePoll(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getStatusCode().value());
        var p = new GoogleVoidedPoller((s, e, t) -> { throw new java.io.IOException("down"); }, eco, store, () -> 1000L, 0);
        var withPoller = new AdminPurchaseController(eco, store, p, new AdminProperties(TOKEN));
        assertEquals(502, withPoller.googlePoll(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getStatusCode().value());
        var ok = new GoogleVoidedPoller((s, e, t) -> tools.jackson.databind.json.JsonMapper.builder().build().readTree("{}"),
                eco, store, () -> 1000L, 0);
        assertEquals(0, new AdminPurchaseController(eco, store, ok, new AdminProperties(TOKEN))
                .googlePoll(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getBody().get("revoked"));
    }
}
