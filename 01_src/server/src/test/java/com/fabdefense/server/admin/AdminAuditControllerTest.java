package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.GoogleVoidedPoller;
import com.fabdefense.server.econ.TestEcon;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.MemoryAccountStore;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/** 289 §13: 운영자 재생 확인 보기 — 기다리는 줄, error 줄(지급했는지), 구글 무효 구매 조회 상태 */
class AdminAuditControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;

    @Test
    @SuppressWarnings("unchecked")
    void listsPendingErrorsAndPollStatus() {
        MemoryAccountStore store = new MemoryAccountStore();
        Economy eco = TestEcon.economy(store, () -> 1000L);
        eco.setServerVersion("p6-123");
        store.addAudit(new AccountStore.Audit("m1", 0, "A", "queued", "sample", "{}", "{\"gold\":10}", "r", 0, 0, 1));
        store.addAudit(new AccountStore.Audit("m2", 0, "A", "error", "sample", "{}", "{\"gold\":10}", "r", 3, 0, 2));
        store.addAudit(new AccountStore.Audit("m3", 1, "B", "error", "version", "{}", "{}", "r", 0, 0, 3));
        store.addUnverified("A", 5);
        var poller = new GoogleVoidedPoller((s, e, t) -> { throw new java.io.IOException("down"); }, eco, store,
                () -> 1000L, 0);
        var ctl = new AdminAuditController(eco, store, poller, new AdminProperties(TOKEN));

        assertEquals(403, ctl.audits(AdminMailControllerTest.req("10.0.0.5", TOKEN)).getStatusCode().value());
        assertEquals(403, ctl.audits(AdminMailControllerTest.req("127.0.0.1", "nope")).getStatusCode().value());
        assertEquals(404, new AdminAuditController(eco, store, null, new AdminProperties(""))
                .audits(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getStatusCode().value());

        try {
            poller.pollNow();
        } catch (Exception ignored) {
            // 실패는 상태에 남는다
        }
        Map<String, Object> b = ctl.audits(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getBody();
        assertEquals("p6-123", b.get("server_version"));
        assertEquals(1, b.get("pending"));
        List<Map<String, Object>> errors = (List<Map<String, Object>>) b.get("errors");
        assertEquals(2, errors.size());
        Map<String, Object> paid = errors.stream().filter(m -> "m2".equals(m.get("match_id"))).findFirst().orElseThrow();
        assertEquals(true, paid.get("paid"));
        assertEquals(1, paid.get("unverified"));
        Map<String, Object> held = errors.stream().filter(m -> "m3".equals(m.get("match_id"))).findFirst().orElseThrow();
        assertEquals(false, held.get("paid"));
        assertNull(held.get("unverified"));
        Map<String, Object> poll = (Map<String, Object>) b.get("google_poll");
        assertTrue(String.valueOf(poll).contains("down"), poll.toString());

        Map<String, Object> noPoller = new AdminAuditController(eco, store, null, new AdminProperties(TOKEN))
                .audits(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getBody();
        assertEquals(Map.of("enabled", false), noPoller.get("google_poll"));
    }
}
