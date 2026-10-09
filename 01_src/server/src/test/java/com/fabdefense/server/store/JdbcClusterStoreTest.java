package com.fabdefense.server.store;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.ClusterStore;
import com.fabdefense.server.game.ClusterStore.Scope;
import com.fabdefense.server.game.ClusterStore.Ticket;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

/** 여러 노드 대기표·방 코드 (구현사항 248 §5-3), H2. PostgresClusterStoreTest가 PostgreSQL에서 같은 테스트를 돈다. */
class JdbcClusterStoreTest {
    private static final AtomicInteger DB = new AtomicInteger();
    static final long STALE = 60_000;
    DataSource ds;
    JdbcClusterStore store;
    long now = 1_000_000_000L;

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:cluster" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        return h2;
    }

    @BeforeEach
    void setUp() {
        ds = newDataSource();
        store = new JdbcClusterStore(ds, STALE);
    }

    int rows(String table) {
        return new JdbcTemplate(ds).queryForObject("SELECT COUNT(*) FROM " + table, Integer.class);
    }

    int openRows() {
        return new JdbcTemplate(ds).queryForObject("SELECT COUNT(*) FROM match_queue WHERE claimed_at IS NULL",
                Integer.class);
    }

    @Test
    void schemaTwice() {
        store.takeOrPut("k", "t1", "n1", true, Scope.ANY, now);
        new JdbcClusterStore(ds, STALE);
        assertEquals(1, rows("match_queue"));
    }

    @Test
    void takeOldestOrPut() {
        assertNull(store.takeOrPut("k", "t1", "n1", true, Scope.ANY, now));
        assertNull(store.takeOrPut("other", "t2", "n2", true, Scope.ANY, now + 1), "다른 키는 따로");
        Ticket t = store.takeOrPut("k", "t3", "n2", true, Scope.ANY, now + 2);
        assertEquals(new Ticket("t1", "n1"), t);
        assertEquals(2, rows("match_queue"), "잡으면 내 표는 넣지 않는다");
        assertNull(store.takeOrPut("k", "t4", "n2", false, Scope.ANY, now + 3), "잡힌 표는 다시 안 잡힌다");
        assertEquals(2, rows("match_queue"), "put=false면 넣지 않는다");
    }

    @Test
    void scopes() {
        store.takeOrPut("k", "a", "n1", true, Scope.ANY, now);
        assertNull(store.takeOrPut("k", "b", "n2", true, Scope.SELF, now + 1), "SELF는 다른 노드 표를 안 잡는다");
        assertEquals(new Ticket("b", "n2"), store.takeOrPut("k", "c", "n2", false, Scope.SELF, now + 2));
        assertNull(store.takeOrPut("k", "d", "n1", false, Scope.OTHERS, now + 3), "n2의 열린 표 없음");
        assertEquals(new Ticket("a", "n1"), store.takeOrPut("k", "e", "n2", false, Scope.OTHERS, now + 4));
    }

    /** 248 §8-1: 드레인 중 redirect는 받을 노드(ready·살아 있음)가 있을 때만 */
    @Test
    void otherReadyNodes() {
        assertFalse(store.otherReady("n1", now), "아무도 없음");
        store.nodeSeen("n1", true, now);
        assertFalse(store.otherReady("n1", now), "자기는 세지 않는다");
        store.nodeSeen("n2", false, now);
        assertFalse(store.otherReady("n1", now), "드레인 중인 노드");
        store.nodeSeen("n2", true, now + 1);
        assertTrue(store.otherReady("n1", now + 1));
        assertFalse(store.otherReady("n1", now + 2 + STALE), "꺼진 노드");
    }

    @Test
    void staleRowsAreInvisibleAndSwept() {
        store.takeOrPut("k", "a", "n1", true, Scope.ANY, now);
        assertTrue(store.reserveRoom("ABCDEF", "n1", now));
        long later = now + STALE + 1;
        assertNull(store.takeOrPut("k", "b", "n2", true, Scope.ANY, later), "꺼진 노드 표는 안 잡는다");
        assertNull(store.roomNode("ABCDEF", later));
        assertTrue(store.reserveRoom("ABCDEF", "n2", later), "꺼진 노드의 코드는 다시 쓸 수 있다");
        store.heartbeat("n2", List.of("b"), List.of("ABCDEF"), later, 15_000, 30_000);
        assertEquals(1, rows("match_queue"));
        assertEquals("n2", store.roomNode("ABCDEF", later));
    }

    /** 317 §6: 오래 꺼진 노드 줄은 heartbeat가 지운다 (staleMs×10). 잠깐 늦은 노드 줄은 남는다 */
    @Test
    void deadNodeRowsArePurged() {
        store.nodeSeen("n1", true, now);
        store.nodeSeen("n2", true, now);
        long later = now + STALE * 2;
        store.heartbeat("n2", List.of(), List.of(), later, 15_000, 30_000);
        assertEquals(2, rows("cluster_nodes"), "staleMs의 2배는 남긴다 (재시작 중일 수 있다)");
        assertFalse(store.otherReady("n2", later), "그래도 보이지는 않는다");
        long dead = now + STALE * JdbcClusterStore.NODE_PURGE_MULT + 1;
        store.heartbeat("n2", List.of(), List.of(), dead, 15_000, 30_000);
        assertEquals(1, rows("cluster_nodes"), "n1 줄은 지워진다 (자기 줄은 안 지운다)");
        store.nodeSeen("n2", true, dead);
        assertEquals(1, rows("cluster_nodes"));
        store.nodeSeen("n1", true, dead + 1);
        assertEquals(2, rows("cluster_nodes"), "다시 켜면 다시 생긴다");
        assertTrue(store.otherReady("n2", dead + 1));
    }

    @Test
    void heartbeatReopensClaimsAndDropsOrphans() {
        store.takeOrPut("k", "a", "n1", true, Scope.ANY, now);
        store.takeOrPut("k", "orphan-x", "n1", true, Scope.SELF, now); // a가 열려 있어 SELF가 a를 잡는다
        assertEquals(1, rows("match_queue"));
        store.takeOrPut("k2", "orphan", "n1", true, Scope.ANY, now);
        now += 16_000;
        store.heartbeat("n1", List.of("a"), List.of(), now, 15_000, 30_000);
        assertEquals(2, openRows(), "잡힌 지 오래된 a가 다시 열린다");
        now += 20_000;
        store.heartbeat("n1", List.of("a"), List.of(), now, 15_000, 30_000);
        assertEquals(1, rows("match_queue"), "목록에 없는 이 노드 줄은 지운다");
    }

    @Test
    void moveToOlderTicketOnly() {
        store.takeOrPut("k", "old", "n1", true, Scope.SELF, now);
        store.takeOrPut("k", "new", "n2", true, Scope.SELF, now + 5);
        assertNull(store.moveTo("k", "old", "n1", false, now + 10), "먼저 온 쪽은 옮기지 않는다");
        assertEquals(new Ticket("old", "n1"), store.moveTo("k", "new", "n2", false, now + 10));
        assertEquals(1, rows("match_queue"), "옮긴 쪽 표는 지운다");
        assertNull(store.moveTo("k", "old", "n1", true, now + 11), "잡힌 표는 옮기지 않는다");
    }

    @Test
    void moveToAnyAge() {
        store.takeOrPut("k", "old", "n1", true, Scope.SELF, now);
        store.takeOrPut("k", "new", "n2", true, Scope.SELF, now + 5);
        assertEquals(new Ticket("new", "n2"), store.moveTo("k", "old", "n1", true, now + 10));
    }

    @Test
    void roomCodes() {
        assertTrue(store.reserveRoom("AAAAAA", "n1", now));
        assertFalse(store.reserveRoom("AAAAAA", "n2", now), "살아 있는 코드는 하나");
        assertEquals("n1", store.roomNode("AAAAAA", now));
        store.releaseRoom("AAAAAA", "n2");
        assertEquals("n1", store.roomNode("AAAAAA", now), "다른 노드는 못 푼다");
        store.releaseRoom("AAAAAA", "n1");
        assertNull(store.roomNode("AAAAAA", now));
    }

    @Test
    void clearNode() {
        store.takeOrPut("k", "a", "n1", true, Scope.ANY, now);
        store.takeOrPut("j", "b", "n2", true, Scope.ANY, now);
        store.reserveRoom("AAAAAA", "n1", now);
        store.clearNode("n1");
        assertEquals(1, rows("match_queue"));
        assertEquals(0, rows("room_codes"));
    }

    /** 여러 노드가 한 키에 동시에: 열린 표는 늘 하나 이하 (서로 못 만나는 두 사람이 없다) */
    @Test
    void concurrentTakeOrPutNeverLeavesTwoOpen() throws Exception {
        int n = 16;
        ExecutorService ex = Executors.newFixedThreadPool(n);
        CyclicBarrier go = new CyclicBarrier(n);
        List<Future<Ticket>> fs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            int id = i;
            fs.add(ex.submit(() -> {
                go.await();
                return store.takeOrPut("k", "t" + id, "n" + (id % 3), true, Scope.ANY, now + id);
            }));
        }
        int claims = 0;
        for (Future<Ticket> f : fs) {
            if (f.get() != null) {
                claims++;
            }
        }
        ex.shutdown();
        assertEquals(n / 2, claims, "절반은 넣고 절반은 잡는다");
        assertEquals(0, openRows());
    }

    /** 동시에 같은 코드: 하나만 잡는다 */
    @Test
    void concurrentReserveSameCode() throws Exception {
        int n = 8;
        ExecutorService ex = Executors.newFixedThreadPool(n);
        CyclicBarrier go = new CyclicBarrier(n);
        List<Future<Boolean>> fs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            int id = i;
            fs.add(ex.submit(() -> {
                go.await();
                return store.reserveRoom("QQQQQQ", "n" + id, now);
            }));
        }
        int ok = 0;
        for (Future<Boolean> f : fs) {
            ok += f.get() ? 1 : 0;
        }
        ex.shutdown();
        assertEquals(1, ok);
    }
}
