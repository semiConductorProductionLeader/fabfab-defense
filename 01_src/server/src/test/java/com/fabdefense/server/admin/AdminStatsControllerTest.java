package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.store.JdbcAccountStore;
import com.fabdefense.server.telemetry.PlayStats;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 262 §5: 운영자 지표 — 보호는 우편 관리자와 같다 (258 §3-2) */
class AdminStatsControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;
    AdminStatsController ctl;
    PlayStats stats;

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:adminstats" + System.nanoTime() + ";DB_CLOSE_DELAY=-1");
        new JdbcAccountStore(h2);
        stats = new PlayStats(h2, () -> 1_000_000_000_000L, 540);
        ctl = new AdminStatsController(stats, new AdminProperties(TOKEN));
    }

    @Test
    void guarded() {
        assertEquals(403, ctl.stats(AdminMailControllerTest.req("10.0.0.5", TOKEN), null).getStatusCode().value());
        assertEquals(403, ctl.stats(AdminMailControllerTest.req("127.0.0.1", "nope"), "x").getStatusCode().value(),
                "보호가 먼저 (잘못된 days여도 403)");
        var off = new AdminStatsController(stats, new AdminProperties(""));
        assertEquals(404, off.stats(AdminMailControllerTest.req("127.0.0.1", TOKEN), null).getStatusCode().value());
    }

    @Test
    void daysAreChecked() {
        var ok = ctl.stats(AdminMailControllerTest.req("127.0.0.1", TOKEN), null);
        assertEquals(200, ok.getStatusCode().value());
        assertEquals(PlayStats.DEFAULT_DAYS, ok.getBody().get("days"));
        assertEquals(7, ctl.stats(AdminMailControllerTest.req("127.0.0.1", TOKEN), "7").getBody().get("days"));
        for (String bad : new String[] {"0", "61", "-3", "abc", "1e3"}) {
            assertEquals(400, ctl.stats(AdminMailControllerTest.req("127.0.0.1", TOKEN), bad).getStatusCode().value(),
                    bad);
        }
    }
}
