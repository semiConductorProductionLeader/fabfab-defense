package com.fabdefense.server.ops;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.appver.AppVersionStore;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;

/** 315 §5: 같은 DB의 "노드" 둘이 같은 날 경쟁해도 하나만 보낸다 (H2, PostgreSQL은 하위 클래스) */
class OpsDigestGuardTest {
    static final AtomicInteger DB = new AtomicInteger();

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:opsguard" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        return h2;
    }

    @Test
    void oncePerDayAcrossNodes() {
        DataSource ds = newDataSource();
        OpsDigestGuard n1 = new OpsDigestGuard(ds);
        OpsDigestGuard n2 = new OpsDigestGuard(ds);
        assertNull(n1.lastSent());
        assertTrue(n1.claim("2026-10-09", 100), "처음 날: 줄이 없어 INSERT");
        assertFalse(n2.claim("2026-10-09", 101), "같은 날 다른 노드");
        assertFalse(n1.claim("2026-10-09", 102), "같은 노드가 또");
        assertEquals("2026-10-09", n1.lastSent());
        assertTrue(n2.claim("2026-10-10", 200), "다음 날: 조건부 UPDATE");
        assertFalse(n1.claim("2026-10-10", 201));
        assertEquals("2026-10-10", n2.lastSent());
        // 앱 버전 줄(291)과 섞이지 않는다
        AppVersionStore app = new AppVersionStore(ds);
        assertTrue(app.readAll().isEmpty(), "app.* 만 읽는다");
        app.clear();
        assertEquals("2026-10-10", n1.lastSent(), "app.* 만 지운다");
    }

    @Test
    void racingNodesExactlyOneWins() throws Exception {
        for (int round = 0; round < 3; round++) {
            DataSource ds = newDataSource();
            if (round == 2) {
                assertTrue(new OpsDigestGuard(ds).claim("2026-10-08", 1), "전날 줄이 있을 때(UPDATE 경쟁)도");
            }
            int nodes = 4;
            CountDownLatch go = new CountDownLatch(1);
            CountDownLatch done = new CountDownLatch(nodes);
            AtomicInteger wins = new AtomicInteger();
            List<Throwable> errors = new ArrayList<>();
            for (int i = 0; i < nodes; i++) {
                OpsDigestGuard g = new OpsDigestGuard(ds);
                Thread t = new Thread(() -> {
                    try {
                        go.await();
                        if (g.claim("2026-10-09", 10)) {
                            wins.incrementAndGet();
                        }
                    } catch (Throwable e) {
                        synchronized (errors) {
                            errors.add(e);
                        }
                    } finally {
                        done.countDown();
                    }
                });
                t.start();
            }
            go.countDown();
            assertTrue(done.await(20, TimeUnit.SECONDS));
            assertEquals(List.of(), errors);
            assertEquals(1, wins.get(), "round " + round);
        }
    }
}
