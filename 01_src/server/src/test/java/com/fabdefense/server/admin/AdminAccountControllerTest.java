package com.fabdefense.server.admin;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.TestEcon;
import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.FakeTimers;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.MemoryAccountStore;
import com.fabdefense.server.game.TestProps;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 240 §2-3: 운영자 계정 삭제 — 보호는 우편 관리자와 같다 */
class AdminAccountControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;

    MemoryAccountStore store;
    Lobby lobby;
    AdminAccountController ctl;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        Accounts accounts = new Accounts(store, new Random(3), () -> 1000L, TestProps.props());
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> 1000L));
        ctl = new AdminAccountController(lobby, new AdminProperties(TOKEN));
    }

    @Test
    void deletesAccountAndLogsOutConnection() {
        FakeClient c = new FakeClient();
        lobby.handle(c, hello("p3-1"));
        lobby.handle(c, register());
        String id = (String) c.last("registered").get("account_id");
        var r = ctl.delete(AdminMailControllerTest.req("127.0.0.1", TOKEN), id);
        assertEquals(200, r.getStatusCode().value());
        assertEquals(id, r.getBody().get("deleted"));
        assertNull(store.secretHash(id));
        lobby.handle(c, profileGet());
        assertEquals("AUTH_REQUIRED", c.last("error").get("code"));
        assertEquals(404, ctl.delete(AdminMailControllerTest.req("127.0.0.1", TOKEN), id).getStatusCode().value());
    }

    @Test
    void guardedAndChecksIdShape() {
        String id = "ABCDEFGHJK";
        store.createAccount(id, "h", 1);
        assertEquals(403, ctl.delete(AdminMailControllerTest.req("10.0.0.5", TOKEN), id).getStatusCode().value());
        assertEquals(403, ctl.delete(AdminMailControllerTest.req("127.0.0.1", "nope"), id).getStatusCode().value());
        assertEquals(403, ctl.delete(AdminMailControllerTest.req("127.0.0.1", null), id).getStatusCode().value());
        var off = new AdminAccountController(lobby, new AdminProperties(""));
        assertEquals(404, off.delete(AdminMailControllerTest.req("127.0.0.1", TOKEN), id).getStatusCode().value());
        assertEquals(400, ctl.delete(AdminMailControllerTest.req("127.0.0.1", TOKEN), "abc").getStatusCode().value());
        assertEquals(400, ctl.delete(AdminMailControllerTest.req("127.0.0.1", TOKEN), "ABCDEFGHJ0").getStatusCode().value());
        assertNotNull(store.secretHash(id), "거부된 요청은 지우지 않는다");
    }
}
