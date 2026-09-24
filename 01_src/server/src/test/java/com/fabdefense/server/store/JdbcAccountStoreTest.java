package com.fabdefense.server.store;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.AccountStore.StoredProfile;
import java.util.List;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.atomic.AtomicInteger;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 구현사항 29 §3 저장소 (H2 메모리). */
class JdbcAccountStoreTest {
    private static final AtomicInteger DB = new AtomicInteger();
    JdbcDataSource ds;
    JdbcAccountStore store;

    @BeforeEach
    void setUp() {
        ds = new JdbcDataSource();
        ds.setURL("jdbc:h2:mem:store" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        store = new JdbcAccountStore(ds);
    }

    @Test
    void schemaCanBeCreatedTwice() {
        assertTrue(store.createAccount("A", "h", 1));
        JdbcAccountStore again = new JdbcAccountStore(ds);
        assertEquals("h", again.secretHash("A"), "두 번째 스키마 실행이 데이터를 지우지 않는다");
    }

    @Test
    void accountsAreStoredAndDuplicateIdRefused() {
        assertTrue(store.createAccount("ABC", "hash1", 10));
        assertFalse(store.createAccount("ABC", "hash2", 11));
        assertEquals("hash1", store.secretHash("ABC"));
        assertNull(store.secretHash("NOPE"));
    }

    @Test
    void profileIsStoredOnlyWithLargerRev() {
        assertNull(store.loadProfile("A"));
        assertTrue(store.putProfile("A", 1, "{\"gold\":1}", 5));
        assertEquals(new StoredProfile(1, "{\"gold\":1}"), store.loadProfile("A"));
        assertTrue(store.putProfile("A", 3, "{\"gold\":3}", 6));
        assertFalse(store.putProfile("A", 3, "{\"gold\":9}", 7), "같은 rev는 거부");
        assertFalse(store.putProfile("A", 2, "{\"gold\":2}", 8), "작은 rev는 거부");
        assertEquals(new StoredProfile(3, "{\"gold\":3}"), store.loadProfile("A"));
    }

    @Test
    void concurrentFirstSavesHaveOneWinner() throws Exception {
        for (int round = 0; round < 20; round++) {
            String id = "R" + round;
            CyclicBarrier barrier = new CyclicBarrier(2);
            boolean[] won = new boolean[2];
            Thread[] ts = new Thread[2];
            for (int i = 0; i < 2; i++) {
                int k = i;
                ts[i] = new Thread(() -> {
                    try {
                        barrier.await();
                        won[k] = store.putProfile(id, 1, "{\"k\":" + k + "}", 1);
                    } catch (Exception e) {
                        throw new RuntimeException(e);
                    }
                });
                ts[i].start();
            }
            for (Thread t : ts) {
                t.join();
            }
            assertTrue(won[0] ^ won[1], "같은 rev로 동시에 처음 저장하면 하나만 이긴다");
            String winner = won[0] ? "{\"k\":0}" : "{\"k\":1}";
            assertEquals(winner, store.loadProfile(id).data());
        }
    }

    @Test
    void leavesAreQueriedByTimeAndOldOnesDeleted() {
        store.addLeave("A", 100);
        store.addLeave("A", 300);
        store.addLeave("A", 200);
        store.addLeave("B", 250);
        assertEquals(List.of(200L, 300L), store.leavesSince("A", 200));
        assertEquals(List.of(100L, 200L, 300L), store.leavesSince("A", 0));
        store.deleteLeavesBefore("A", 250);
        assertEquals(List.of(300L), store.leavesSince("A", 0));
        assertEquals(List.of(250L), store.leavesSince("B", 0), "다른 계정은 그대로");
    }

    @Test
    void purchasesAreRecordedOnceAndLookedUp() {
        assertNull(store.purchaseAccount("fake:diamonds_s:1"));
        assertTrue(store.addPurchase("fake:diamonds_s:1", "A", "diamonds_s", 5));
        assertFalse(store.addPurchase("fake:diamonds_s:1", "B", "diamonds_s", 6), "같은 거래는 거부");
        assertEquals("A", store.purchaseAccount("fake:diamonds_s:1"));
    }
}
