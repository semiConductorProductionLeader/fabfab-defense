package com.fabdefense.server.store;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.AccountStore.StoredProfile;
import com.fabdefense.server.telemetry.PlayEventStore;
import java.util.List;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 구현사항 29 §3 저장소 (H2 메모리). PostgresAccountStoreTest가 같은 테스트를 PostgreSQL에서 돌린다 (181 §3). */
class JdbcAccountStoreTest {
    private static final AtomicInteger DB = new AtomicInteger();
    DataSource ds;
    JdbcAccountStore store;

    /** 테스트마다 빈 DB */
    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:store" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        return h2;
    }

    @BeforeEach
    void setUp() {
        ds = newDataSource();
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

    /** 215 §6-5: 거래 기록과 프로필 저장은 한 트랜잭션 — 둘 다 되거나 둘 다 안 된다 */
    @Test
    void purchaseAndProfileSavedTogether() {
        assertTrue(store.putProfile("A", 1, "{\"d\":0}", 1));
        assertTrue(store.putProfileWithPurchase("A", 2, "{\"d\":120}", 2, "apple:1", "diamonds_s"));
        assertEquals(new StoredProfile(2, "{\"d\":120}"), store.loadProfile("A"));
        assertEquals("A", store.purchaseAccount("apple:1"));
        // 같은 거래: 프로필도 그대로
        assertFalse(store.putProfileWithPurchase("A", 3, "{\"d\":240}", 3, "apple:1", "diamonds_s"));
        assertEquals(new StoredProfile(2, "{\"d\":120}"), store.loadProfile("A"));
        // rev가 겹치면 거래도 남지 않는다
        assertThrows(IllegalStateException.class,
                () -> store.putProfileWithPurchase("A", 2, "{\"d\":999}", 4, "apple:2", "diamonds_s"));
        assertNull(store.purchaseAccount("apple:2"));
        assertEquals(new StoredProfile(2, "{\"d\":120}"), store.loadProfile("A"));
        // 처음 저장(프로필 없음)도 된다
        assertTrue(store.putProfileWithPurchase("B", 1, "{\"d\":1}", 5, "google:x", "ad_free"));
        assertEquals("B", store.purchaseAccount("google:x"));
    }

    /** 323 §2: 결제 줄 옮기기와 프로필 저장은 한 트랜잭션. 앞 계정이 아니거나 회수된 줄이면 둘 다 안 됨 */
    @Test
    void purchaseMovesWithProfile() {
        assertTrue(store.putProfileWithPurchase("A", 1, "{\"a\":1}", 1, "apple:9", "ad_free"));
        assertTrue(store.putProfile("B", 1, "{\"b\":0}", 1));
        assertTrue(store.hasActivePurchase("A", "ad_free"));
        assertFalse(store.hasActivePurchase("A", "diamonds_s"));
        assertFalse(store.hasActivePurchase("B", "ad_free"));
        assertFalse(store.putProfileWithMove("B", 2, "{\"b\":1}", 2, "apple:9", "C"), "앞 계정이 다르면 안 됨");
        assertEquals(new StoredProfile(1, "{\"b\":0}"), store.loadProfile("B"));
        assertFalse(store.putProfileWithMove("B", 2, "{\"b\":1}", 2, "nope", "A"), "줄 없음");
        assertThrows(IllegalStateException.class, () -> store.putProfileWithMove("B", 1, "{\"b\":9}", 2, "apple:9", "A"),
                "rev가 안 맞으면 예외");
        assertEquals("A", store.purchaseAccount("apple:9"), "예외면 줄도 되돌린다");
        assertTrue(store.putProfileWithMove("B", 2, "{\"b\":1}", 3, "apple:9", "A"));
        assertEquals("B", store.purchaseAccount("apple:9"));
        assertEquals(new StoredProfile(2, "{\"b\":1}"), store.loadProfile("B"));
        assertEquals(1L, store.purchase("apple:9").at(), "결제 시각은 그대로");
        assertFalse(store.hasActivePurchase("A", "ad_free"));
        assertTrue(store.hasActivePurchase("B", "ad_free"));
        // 프로필이 없는 계정으로도 옮긴다
        assertTrue(store.putProfileWithMove("C", 1, "{\"c\":1}", 4, "apple:9", "B"));
        assertEquals("C", store.purchaseAccount("apple:9"));
        // 회수된 줄은 옮기지 않는다
        assertTrue(store.markPurchaseRevoked("apple:9", 5, "apple_refund"));
        assertFalse(store.hasActivePurchase("C", "ad_free"));
        assertFalse(store.putProfileWithMove("B", 3, "{\"b\":2}", 6, "apple:9", "C"));
        assertEquals("C", store.purchaseAccount("apple:9"));
        assertEquals(2, store.loadProfile("B").rev());
    }

    /** 179 §3: 우편 표 — 모두·계정 앞, 기한, 기한 바꾸기, 지우기, 최근 목록 */
    @Test
    void mailsAreStoredPerTargetAndExpire() {
        long a = store.addMail(null, "{\"ko\":\"t\"}", "{\"ko\":\"b\"}", "[]", 100, 0);
        long b = store.addMail("ACC1", "{}", "{}", "[{\"kind\":\"gold\",\"min\":1,\"max\":1}]", 110, 500);
        long c = store.addMail("ACC2", "{}", "{}", "[]", 120, 0);
        assertNotEquals(a, b);
        List<Long> ids = store.mailsFor("ACC1", 200).stream().map(m -> m.id()).toList();
        assertEquals(List.of(a, b), ids.stream().sorted().toList(), "모두 + 내 앞");
        assertEquals(List.of(a), store.mailsFor("ACC1", 500).stream().map(m -> m.id()).toList(), "기한 지남");
        var m = store.mailsFor("ACC1", 200).stream().filter(x -> x.id() == b).findFirst().orElseThrow();
        assertEquals("ACC1", m.target());
        assertEquals(110, m.at());
        assertEquals(500, m.expires());
        assertTrue(m.items().contains("gold"));
        assertEquals(List.of(c, b, a), store.recentMails(10).stream().map(x -> x.id()).toList(), "새것부터");
        assertTrue(store.updateMailExpires(b, 0, 200), "기한 바꾸기 (179 §3 바뀜 2)");
        assertEquals(List.of(a, b), store.mailsFor("ACC1", 500).stream().map(x -> x.id()).sorted().toList(), "기한 없앰");
        assertTrue(store.updateMailExpires(b, 300, 200));
        assertEquals(List.of(a), store.mailsFor("ACC1", 300).stream().map(x -> x.id()).toList());
        assertFalse(store.updateMailExpires(b, 0, 300), "지난 우편은 살리지 않음");
        assertEquals(300, store.recentMails(10).stream().filter(x -> x.id() == b).findFirst().orElseThrow().expires());
        assertFalse(store.updateMailExpires(999, 0, 0));
        assertTrue(store.updateMailContent(c, "{\"ko\":\"t2\"}", "{\"ko\":\"b2\"}", "[]", 200), "고치기 (바뀜 3)");
        assertEquals("{\"ko\":\"b2\"}", store.findMail(c).body());
        assertEquals("ACC2", store.findMail(c).target());
        assertFalse(store.updateMailContent(b, "{}", "{}", "[]", 300), "지난 우편은 못 고침");
        assertFalse(store.updateMailContent(999, "{}", "{}", "[]", 0));
        assertNull(store.findMail(999));
        assertTrue(store.deleteMail(a));
        assertFalse(store.deleteMail(a));
        assertEquals(List.of(), store.mailsFor("ACC3", 200));
    }

    /** 181 §3: 외부 계정 하나는 한 계정에만, 한 계정은 제공자마다 하나만 */
    @Test
    void identitiesAreUniqueBothWays() {
        assertNull(store.identityAccount("google", "g1"));
        assertTrue(store.linkIdentity("google", "g1", "A", 5));
        assertEquals("A", store.identityAccount("google", "g1"));
        assertFalse(store.linkIdentity("google", "g1", "B", 6), "다른 계정에 같은 외부 계정");
        assertFalse(store.linkIdentity("google", "g2", "A", 7), "같은 계정에 같은 제공자 둘");
        assertTrue(store.linkIdentity("apple", "g1", "A", 8), "제공자가 다르면 sub가 같아도 된다");
        assertEquals(List.of("apple", "google"), store.identities("A"));
        assertEquals(List.of(), store.identities("B"));
    }

    /** 181 §3: 기기 키는 최근 keep개만 */
    @Test
    void deviceKeysKeepNewest() {
        for (int i = 0; i < 12; i++) {
            store.addKey("A", "k" + i, 100 + i, 10);
        }
        store.addKey("B", "kb", 5, 10);
        List<String> keys = store.keyHashes("A");
        assertEquals(10, keys.size());
        assertFalse(keys.contains("k0"));
        assertFalse(keys.contains("k1"));
        assertTrue(keys.contains("k11"));
        assertEquals(List.of("kb"), store.keyHashes("B"));
        assertEquals(List.of(), store.keyHashes("C"));
    }

    /** 248 §11-1: 재생 줄 선점은 한 노드만 */
    @Test
    void claimAuditOnce() {
        store.addAudit(new com.fabdefense.server.game.AccountStore.Audit("m9", 0, "A", "queued", "sample", "{}",
                "{}", "r", 0, 100, 50));
        assertTrue(store.claimAudit("m9", 0, "queued", 100, 5000));
        assertFalse(store.claimAudit("m9", 0, "queued", 100, 6000), "두 번째 노드는 못 잡는다");
        assertEquals(5000, store.audit("m9", 0).notBefore());
        assertTrue(store.dueAudits(4999, 10).isEmpty(), "선점 중에는 기다리는 줄이 아니다");
        assertFalse(store.claimAudit("m9", 0, "held", 5000, 7000), "상태가 다르면 안 잡는다");
        assertTrue(store.claimAudit("m9", 0, "queued", 5000, 100), "되돌리기");
        assertEquals(1, store.dueAudits(200, 10).size());
    }

    /** 248 §11-1: 재생 줄은 주인 노드(또는 주인 없음)만, 주인이 orphanBefore까지 안 집었으면 아무 노드나 */
    @Test
    void dueAuditsByOwner() {
        store.addAudit(new com.fabdefense.server.game.AccountStore.Audit("o1", 0, "A", "queued", "sample", "{}",
                "{}", "r", 0, 100, 50), "n1");
        store.addAudit(new com.fabdefense.server.game.AccountStore.Audit("o2", 0, "A", "queued", "sample", "{}",
                "{}", "r", 0, 110, 50));
        assertEquals(List.of("o1", "o2"), ids(store.dueAudits(200, 10, "n1", 0)));
        assertEquals(List.of("o2"), ids(store.dueAudits(200, 10, "n2", 0)), "남의 줄은 안 본다");
        assertEquals(List.of("o1", "o2"), ids(store.dueAudits(200, 10, "n2", 100)), "주인이 오래 안 집음");
        assertEquals(2, store.dueAudits(200, 10, "", 0).size(), "한 대 모드");
    }

    private static List<String> ids(List<com.fabdefense.server.game.AccountStore.Audit> l) {
        return l.stream().map(x -> x.matchId()).toList();
    }

    /** 248 §11-2: 로그인 nonce·표 — 계정마다 하나, 한 번만 쓰임, 만료 줄 지우기, 지운 계정 */
    @Test
    void authPendingRows() {
        String n = AccountStore.PENDING_NONCE;
        String t = AccountStore.PENDING_TICKET;
        store.putAuthPending(n, "A", "n1", null, 1000, 0);
        store.putAuthPending(n, "A", "n2", null, 1000, 0);
        assertEquals(new AccountStore.AuthPending("n2", null, 1000), store.authPending(n, "A"), "앞의 것은 버린다");
        assertNull(store.authPending(t, "A"), "kind마다 따로");
        assertFalse(store.removeAuthPending(n, "A", "n1"), "값이 다르면 안 지운다");
        assertTrue(store.removeAuthPending(n, "A", "n2"));
        assertFalse(store.removeAuthPending(n, "A", "n2"), "한 번만");
        store.putAuthPending(t, "B", "tk", "C", 500, 0);
        store.putAuthPending(t, "D", "tk2", "E", 10_000_000, 0);
        store.putAuthPending(n, "X", "x", null, 10_000_000, 1000);
        assertNotNull(store.authPending(t, "B"), "만료 줄 지우기는 1분에 한 번 (287 §2-4)");
        store.putAuthPending(n, "X", "x", null, 10_000_000, JdbcAccountStore.AUTH_PURGE_MS + 1000);
        assertNull(store.authPending(t, "B"), "만료 줄은 넣을 때 지운다");
        assertNotNull(store.authPending(t, "D"));
        store.forgetAuthPending("E");
        assertNull(store.authPending(t, "D"), "지운 계정을 가리키는 표");
        store.forgetAuthPending("X");
        assertNull(store.authPending(n, "X"));
    }

    /** 224 §4-1: 재생 줄 넣기·상태 바꾸기(기대 상태일 때만)·기다리는 줄·하루 수, 계정 표시 */
    @Test
    void auditRowsAndFlags() {
        com.fabdefense.server.game.AccountStore.Audit a = new com.fabdefense.server.game.AccountStore.Audit(
                "m1", 0, "A", "queued", "sample", "{\"claim\":null}", "{}", "{\"turns\":[]}", 0, 100, 50);
        assertTrue(store.addAudit(a));
        assertFalse(store.addAudit(a), "같은 판·자리는 한 줄");
        assertTrue(store.addAudit(new com.fabdefense.server.game.AccountStore.Audit("m1", 1, "B", "done", null, "{}",
                "{}", "", 0, 0, 60)));
        assertTrue(store.addAudit(new com.fabdefense.server.game.AccountStore.Audit("m2", 0, "A", "held", "flagged",
                "{}", "{}", "r", 0, 300, 70)));
        assertEquals(List.of("m1"), store.dueAudits(200, 10).stream().map(x -> x.matchId()).toList(), "not_before 순");
        assertEquals(2, store.dueAudits(300, 10).size());
        assertEquals(2, store.pendingAudits());
        assertEquals(2, store.auditsSince("A", 0));
        assertEquals(1, store.auditsSince("A", 60));
        assertFalse(store.updateAudit("m1", 0, "held", "ok", null, null, 0, 0, true, 1), "기대 상태가 아니면 안 바꾼다");
        assertTrue(store.updateAudit("m1", 0, "queued", "queued", "sample", "{\"doubled\":5}", 1, 400, false, 1));
        assertEquals(1, store.audit("m1", 0).attempts());
        assertEquals("{\"doubled\":5}", store.audit("m1", 0).reward());
        assertEquals("{\"turns\":[]}", store.audit("m1", 0).recording());
        assertTrue(store.updateAudit("m1", 0, "queued", "ok", null, null, 1, 400, true, 2));
        assertEquals("", store.audit("m1", 0).recording(), "끝나면 녹화를 비운다");
        assertEquals("{\"doubled\":5}", store.audit("m1", 0).reward(), "reward null = 그대로");
        assertNull(store.audit("nope", 0));
        assertEquals(0, store.flagCount("A"));
        store.addFlag("A", "mismatch", 1);
        store.addFlag("A", "mismatch", 2);
        assertEquals(2, store.flagCount("A"));
    }

    /** 224 §4-3: 프로필 저장 + 줄 상태를 한 트랜잭션으로 */
    @Test
    void profileWithAuditIsAtomic() {
        store.putProfile("A", 1, "{}", 1);
        store.addAudit(new com.fabdefense.server.game.AccountStore.Audit("m", 0, "A", "held", "x", "{}", "{}", "r", 0,
                0, 0));
        assertFalse(store.putProfileWithAudit("A", 2, "{\"g\":1}", 5, "m", 0, "queued", "granted", "x", "{}"),
                "줄 상태가 다르면 둘 다 안 함");
        assertEquals(1, store.loadProfile("A").rev());
        assertThrows(IllegalStateException.class,
                () -> store.putProfileWithAudit("A", 1, "{\"g\":1}", 5, "m", 0, "held", "granted", "x", "{}"));
        assertEquals("held", store.audit("m", 0).status(), "rev가 틀리면 줄도 되돌린다");
        assertTrue(store.putProfileWithAudit("A", 2, "{\"g\":1}", 5, "m", 0, "held", "granted", "x", "{\"gold\":3}"));
        assertEquals(new StoredProfile(2, "{\"g\":1}"), store.loadProfile("A"));
        assertEquals("granted", store.audit("m", 0).status());
        assertEquals("{\"gold\":3}", store.audit("m", 0).reward());
        assertEquals("", store.audit("m", 0).recording());
    }

    /** 244 §4-2: 애플 연결 줄에만 리프레시 토큰을 쓰고, 삭제가 지우기 전에 읽어 돌려준다 */
    @Test
    void appleRefreshStoredAndReturnedOnDelete() {
        assertTrue(store.createAccount("A", "h", 1));
        assertTrue(store.createAccount("B", "h", 1));
        assertFalse(store.setAppleRefresh("a1", "r0"), "연결 줄이 없으면 false");
        assertTrue(store.linkIdentity("apple", "a1", "A", 2));
        assertTrue(store.linkIdentity("google", "a1", "A", 2));
        assertTrue(store.linkIdentity("apple", "b1", "B", 2));
        assertTrue(store.setAppleRefresh("a1", "r1"));
        assertTrue(store.setAppleRefresh("a1", "r2"), "새 토큰으로 덮는다");
        String longest = "x".repeat(AccountStore.MAX_APPLE_REFRESH);
        assertTrue(store.setAppleRefresh("b1", longest));

        AccountStore.Deletion d = store.deleteAccount("A", 3);
        assertTrue(d.existed());
        assertEquals(List.of("r2"), d.appleRefreshTokens(), "구글 줄의 같은 sub에는 쓰지 않았다");
        assertNull(store.identityAccount("apple", "a1"));
        assertFalse(store.setAppleRefresh("a1", "r3"), "삭제 뒤에는 줄이 없다 → 부르는 쪽이 폐기");
        assertEquals(List.of(longest), store.deleteAccount("B", 4).appleRefreshTokens());
        assertTrue(store.createAccount("C", "h", 5));
        assertTrue(store.linkIdentity("apple", "c1", "C", 5));
        assertEquals(List.of(), store.deleteAccount("C", 6).appleRefreshTokens(), "토큰 없는 옛 연결");
    }

    /** 244 §4-2: 열이 없는 옛 identities 표에 열을 더한다 */
    @Test
    void addsAppleRefreshColumnToOldSchema() throws Exception {
        DataSource old = newDataSource();
        try (var c = old.getConnection(); var st = c.createStatement()) {
            st.execute("CREATE TABLE identities (provider VARCHAR(16) NOT NULL, subject VARCHAR(255) NOT NULL, "
                    + "account_id VARCHAR(16) NOT NULL, created_at BIGINT NOT NULL, PRIMARY KEY (provider, subject))");
            st.execute("INSERT INTO identities VALUES ('apple', 'a1', 'A', 1)");
        }
        JdbcAccountStore s = new JdbcAccountStore(old);
        assertEquals("A", s.identityAccount("apple", "a1"), "옛 줄은 그대로");
        assertTrue(s.setAppleRefresh("a1", "r1"));
        new JdbcAccountStore(old);
        assertTrue(s.createAccount("A", "h", 1));
        assertEquals(List.of("r1"), s.deleteAccount("A", 2).appleRefreshTokens(), "두 번째 실행도 열을 지우지 않는다");
    }

    /** 262 §4-1: 계정 삭제가 플레이 기록을 지우고, 지운 계정의 늦은 줄은 넣지 않는다 */
    @Test
    void deleteAccountRemovesPlayEvents() {
        PlayEventStore events = new PlayEventStore(ds);
        assertTrue(store.createAccount("A", "h", 1));
        assertTrue(store.createAccount("B", "h", 1));
        PlayEventStore.Row a = new PlayEventStore.Row("A", 5, "app_open", "ko", "", 0, "ab", "1.0", "iOS", 6);
        PlayEventStore.Row b = new PlayEventStore.Row("B", 5, "app_open", "ko", "", 0, "ab", "1.0", "iOS", 6);
        assertEquals(2, events.insert(List.of(a, b)));
        assertTrue(store.deleteAccount("A", 10).existed());
        var jdbc = new org.springframework.jdbc.core.JdbcTemplate(ds);
        assertEquals(List.of("B"), jdbc.queryForList("SELECT account_id FROM play_events", String.class));
        assertEquals(1, events.insert(List.of(a, b)), "지운 계정 줄은 넣지 않는다");
        assertEquals(0, jdbc.queryForObject("SELECT COUNT(*) FROM play_events WHERE account_id = 'A'", Integer.class));
    }

    /** 240 §2: 계정과 딸린 줄을 지우고 구매 기록은 가린다 */
    @Test
    void deleteAccountRemovesRowsAndMasksPurchases() {
        assertTrue(store.createAccount("A", "h", 1));
        assertTrue(store.createAccount("B", "h", 1));
        store.addKey("A", "k1", 2, 10);
        assertTrue(store.linkIdentity("google", "g1", "A", 3));
        assertTrue(store.putProfile("A", 1, "{}", 4));
        assertTrue(store.putProfile("B", 1, "{}", 4));
        store.addLeave("A", 5);
        store.addLeave("B", 5);
        store.addMail("A", "t", "b", "[]", 6, 0);
        store.addMail(null, "t", "b", "[]", 6, 0);
        store.addAudit(new AccountStore.Audit("m1", 0, "A", "queued", null, "{}", "{}", "rec", 0, 0, 7));
        store.addAudit(new AccountStore.Audit("m1", 1, "B", "queued", null, "{}", "{}", "rec", 0, 0, 7));
        store.addFlag("A", "x", 8);
        assertTrue(store.addPurchase("tx1", "A", "gems_s", 9));

        assertTrue(store.deleteAccount("A", 10).existed());
        assertEquals(AccountStore.Deletion.NONE, store.deleteAccount("A", 11), "두 번째는 없음");
        assertFalse(store.deleteAccount("NOPE", 11).existed());

        assertNull(store.secretHash("A"));
        assertEquals(List.of(), store.keyHashes("A"));
        assertNull(store.identityAccount("google", "g1"));
        assertNull(store.loadProfile("A"));
        assertEquals(List.of(), store.leavesSince("A", 0));
        assertEquals(1, store.mailsFor("A", 0).size(), "모두에게 보낸 우편만 남는다");
        assertNull(store.audit("m1", 0));
        assertEquals(0, store.flagCount("A"));
        assertEquals(AccountStore.DELETED_ACCOUNT, store.purchaseAccount("tx1"), "구매 기록은 가려서 남는다");
        // 다른 계정은 그대로
        assertEquals("h", store.secretHash("B"));
        assertNotNull(store.loadProfile("B"));
        assertEquals(1, store.leavesSince("B", 0).size());
        assertNotNull(store.audit("m1", 1));

        assertThrows(IllegalStateException.class, () -> store.putProfile("A", 2, "{}", 12),
                "지운 계정에 프로필이 다시 생기지 않는다");
        assertThrows(IllegalStateException.class,
                () -> store.putProfileWithPurchase("A", 2, "{}", 12, "tx2", "gems_s"));
        assertNull(store.loadProfile("A"));
        assertNull(store.purchaseAccount("tx2"), "거래도 되돌린다");
        assertFalse(store.createAccount("A", "h2", 13), "지운 id는 다시 만들지 않는다");
        // 삭제와 동시에 온 쓰기가 지운 id로 줄을 다시 만들지 않는다 (최종 리뷰 I1·M2)
        assertFalse(store.linkIdentity("apple", "a1", "A", 14));
        assertNull(store.identityAccount("apple", "a1"));
        store.addKey("A", "k2", 14, 10);
        assertEquals(List.of(), store.keyHashes("A"));
        store.addLeave("A", 14);
        assertEquals(List.of(), store.leavesSince("A", 0));
        store.addFlag("A", "y", 14);
        assertEquals(0, store.flagCount("A"));
        assertEquals(0, store.addMail("A", "t", "b", "[]", 14, 0));
        assertEquals(1, store.mailsFor("A", 0).size());
    }
    /** 246 §2: 지급 항목·회수 표시·되돌림 */
    @Test
    void purchaseRowsRevokeAndRestore() {
        assertTrue(store.putProfile("A", 1, "{}", 1));
        assertTrue(store.putProfileWithPurchase("A", 2, "{\"d\":120}", 5, "apple:1", "diamonds_s", "[{\"kind\":\"diamonds\"}]"));
        assertTrue(store.putProfileWithPurchase("A", 3, "{\"d\":240}", 6, "apple:2", "diamonds_s"));
        AccountStore.StoredPurchase p = store.purchase("apple:1");
        assertEquals(new AccountStore.StoredPurchase("apple:1", "A", "diamonds_s", 5, "[{\"kind\":\"diamonds\"}]", null,
                null, null), p);
        assertNull(store.purchase("apple:2").items());
        assertNull(store.purchase("nope"));
        assertEquals(List.of("apple:2", "apple:1"),
                store.purchasesOf("A", 10).stream().map(AccountStore.StoredPurchase::receipt).toList(), "최근 것부터");
        assertEquals(1, store.purchasesOf("A", 1).size());

        assertFalse(store.putProfileWithRevoke("B", 4, "{}", 7, "apple:1", true, "r", "{}"), "다른 계정의 줄");
        assertThrows(IllegalStateException.class,
                () -> store.putProfileWithRevoke("A", 3, "{}", 7, "apple:1", true, "r", "{}"), "rev가 안 맞으면 예외");
        assertNull(store.purchase("apple:1").revokedAt(), "예외면 줄도 되돌린다");
        assertFalse(store.putProfileWithRevoke("A", 4, "{}", 7, "apple:1", false, null, null), "살아 있는 줄은 되돌림 없음");
        assertTrue(store.putProfileWithRevoke("A", 4, "{\"d\":120}", 7, "apple:1", true, "apple_refund", "{\"x\":1}"));
        p = store.purchase("apple:1");
        assertEquals(7L, p.revokedAt());
        assertEquals("apple_refund", p.revokeReason());
        assertEquals("{\"x\":1}", p.revokeDetail());
        assertEquals(new StoredProfile(4, "{\"d\":120}"), store.loadProfile("A"));
        assertFalse(store.putProfileWithRevoke("A", 5, "{}", 8, "apple:1", true, "r", "{}"), "두 번 회수 안 됨");
        assertEquals(4, store.loadProfile("A").rev(), "프로필도 그대로");
        assertTrue(store.putProfileWithRevoke("A", 5, "{\"d\":240}", 9, "apple:1", false, null, null));
        assertNull(store.purchase("apple:1").revokedAt());
        assertNull(store.purchase("apple:1").revokeDetail());

        assertTrue(store.markPurchaseRevoked("apple:2", 10, "apple_refund"));
        assertFalse(store.markPurchaseRevoked("apple:2", 11, "apple_refund"));
        assertEquals(10L, store.purchase("apple:2").revokedAt());
    }

    /** 268 §2-1: 최근 회수 (모든 계정, 회수 때 최근 것부터, 되돌린 줄 빠짐) */
    @Test
    void revokedPurchasesNewestFirst() {
        assertTrue(store.putProfile("A", 1, "{}", 1));
        assertTrue(store.putProfile("B", 1, "{}", 1));
        assertTrue(store.putProfileWithPurchase("A", 2, "{}", 5, "apple:1", "diamonds_s"));
        assertTrue(store.putProfileWithPurchase("A", 3, "{}", 6, "apple:2", "diamonds_s"));
        assertTrue(store.putProfileWithPurchase("B", 2, "{}", 7, "google:x", "ad_free"));
        assertEquals(List.of(), store.revokedPurchases(10));
        assertTrue(store.putProfileWithRevoke("A", 4, "{}", 20, "apple:2", true, "apple_refund", "{}"));
        assertTrue(store.putProfileWithRevoke("B", 3, "{}", 30, "google:x", true, "google_voided", "{}"));
        assertTrue(store.markPurchaseRevoked("apple:1", 25, "admin"));
        assertEquals(List.of("google:x", "apple:1", "apple:2"),
                store.revokedPurchases(10).stream().map(AccountStore.StoredPurchase::receipt).toList());
        assertEquals("B", store.revokedPurchases(1).get(0).account());
        assertEquals(1, store.revokedPurchases(1).size());
        assertTrue(store.putProfileWithRevoke("B", 4, "{}", 31, "google:x", false, null, null));
        assertEquals(List.of("apple:1", "apple:2"),
                store.revokedPurchases(10).stream().map(AccountStore.StoredPurchase::receipt).toList(), "되돌린 줄 빠짐");
    }

    /** 246 §2-2·§2-3: 환불 횟수는 표시 count와 따로, 커서 */
    @Test
    void refundCountAndCursor() {
        assertEquals(0, store.refundCount("A"));
        assertEquals(0, store.addRefund("A", -1, 1), "0 아래로 안 감·줄을 만들지 않음");
        assertEquals(1, store.addRefund("A", 1, 2));
        assertEquals(0, store.flagCount("A"), "판 보상 보류 표시는 그대로");
        assertEquals(2, store.addRefund("A", 1, 3));
        store.addFlag("A", "mismatch", 4);
        assertEquals(1, store.flagCount("A"));
        assertEquals(2, store.refundCount("A"));
        assertEquals(1, store.addRefund("A", -1, 5));
        store.addFlag("B", "mismatch", 4);
        assertEquals(1, store.addRefund("B", 1, 5));
        assertEquals(1, store.flagCount("B"));

        assertNull(store.iapCursor("c"));
        store.setIapCursor("c", 5);
        store.setIapCursor("c", 7);
        assertEquals(7L, store.iapCursor("c"));

        assertTrue(store.createAccount("A", "h", 1));
        store.deleteAccount("A", 9);
        assertEquals(0, store.refundCount("A"));
        assertEquals(0, store.addRefund("A", 1, 10), "지운 계정에는 줄을 만들지 않는다");
    }

    @Test
    void addsRefundColumnsToOldSchema() throws Exception {
        DataSource old = newDataSource();
        try (var c = old.getConnection(); var st = c.createStatement()) {
            st.execute("CREATE TABLE purchases (receipt VARCHAR(200) PRIMARY KEY, account_id VARCHAR(16) NOT NULL, "
                    + "product VARCHAR(64) NOT NULL, at BIGINT NOT NULL)");
            st.execute("INSERT INTO purchases VALUES ('apple:9', 'A', 'ad_free', 3)");
            st.execute("CREATE TABLE account_flags (account_id VARCHAR(16) PRIMARY KEY, count INT NOT NULL, "
                    + "last_reason VARCHAR(64), updated_at BIGINT NOT NULL)");
            st.execute("INSERT INTO account_flags VALUES ('A', 2, 'mismatch', 1)");
        }
        JdbcAccountStore s = new JdbcAccountStore(old);
        new JdbcAccountStore(old);
        assertEquals(new AccountStore.StoredPurchase("apple:9", "A", "ad_free", 3, null, null, null, null),
                s.purchase("apple:9"));
        assertEquals(0, s.refundCount("A"), "옛 줄은 0");
        assertEquals(1, s.addRefund("A", 1, 4));
        assertEquals(2, s.flagCount("A"));
    }

    /** 289 §5·§1·§2·§3: 결제 환경, 확인 못 함 표시, 보류 줄 수, 맞은 줄 수, 상태별 줄 */
    @Test
    void integrityColumnsAndCounts() {
        assertTrue(store.createAccount("A", "h", 1));
        assertTrue(store.putProfileWithPurchase("A", 1, "{}", 100, "apple:s1", "diamonds_s", null, "sandbox"));
        assertTrue(store.putProfileWithPurchase("A", 2, "{}", 200, "google:t1", "diamonds_s", null, "google_test"));
        assertTrue(store.putProfileWithPurchase("A", 3, "{}", 300, "apple:p1", "diamonds_s", null, "production"));
        assertTrue(store.putProfileWithPurchase("A", 4, "{}", 400, "apple:old", "diamonds_s"));
        assertEquals("sandbox", store.purchase("apple:s1").env());
        assertNull(store.purchase("apple:old").env());
        assertEquals(2, store.purchasesSince("A", 0, List.of("sandbox", "google_test")));
        assertEquals(1, store.purchasesSince("A", 150, List.of("sandbox", "google_test")));
        assertEquals(0, store.purchasesSince("A", 0, List.of()));
        assertEquals(0, store.purchasesSince("B", 0, List.of("sandbox")));

        assertEquals(0, store.unverified("A"));
        store.addUnverified("A", 10);
        store.addUnverified("A", 11);
        assertEquals(2, store.unverified("A"));
        assertEquals(0, store.flagCount("A"), "확인 못 함은 의심 표시와 따로");
        store.addFlag("A", "x", 12);
        assertEquals(2, store.unverified("A"));
        store.clearUnverified("A", 13);
        assertEquals(0, store.unverified("A"));
        assertEquals(1, store.flagCount("A"));

        String[][] rows = {{"m1", "held", "{}"}, {"m2", "granted", "{}"}, {"m3", "rejected", "{}"},
                {"m4", "error", "{}"}, {"m5", "error", "{\"gold\":1}"}, {"m6", "ok", "{\"gold\":1}"},
                {"m7", "queued", "{\"gold\":1}"}};
        long at = 1000;
        for (String[] r : rows) {
            store.addAudit(new AccountStore.Audit(r[0], 0, "A", r[1], "sample", "{}", r[2], "rec", 0, 0, at++));
        }
        assertEquals(4, store.heldSince("A", 0), "held·granted·rejected·지급 안 한 error");
        assertEquals(0, store.heldSince("A", 5000));
        assertEquals(2, store.verifiedAudits("A"), "ok·granted");
        assertEquals(List.of("m4", "m5"), store.auditsWithStatus("error", 10).stream()
                .map(AccountStore.Audit::matchId).sorted().toList());
        assertEquals(1, store.auditsWithStatus("error", 1).size());
    }

    // ---- 여러 노드 공유 상태 (317) ----

    static AccountStore.Audit audit(String match, int seat, String account, String status) {
        return new AccountStore.Audit(match, seat, account, status, "", "{}", "{}", "", 0, 0, 0);
    }

    /** 317 §2: 잠금 안의 저장은 같은 트랜잭션 — 몸통이 예외를 내면 저장도 되돌아간다, 처음 프로필(줄 없음)도 돈다 */
    @Test
    void profileLockWrapsBodyInTransaction() {
        assertEquals("first", store.withProfileLock("A", () -> {
            assertTrue(store.putProfile("A", 1, "{\"a\":1}", 1), "줄이 없어도 (처음 프로필)");
            return "first";
        }));
        assertEquals(1, store.loadProfile("A").rev());
        assertThrows(IllegalStateException.class, () -> store.withProfileLock("A", () -> {
            assertTrue(store.putProfile("A", 2, "{\"a\":2}", 2));
            throw new IllegalStateException("boom");
        }));
        assertEquals(1, store.loadProfile("A").rev(), "몸통이 예외면 저장도 되돌린다");
        assertTrue(store.withProfileLock("A", () -> store.putProfile("A", 2, "{\"a\":2}", 3)));
        assertEquals(2, store.loadProfile("A").rev());
    }

    /**
     * 317 §2: 잠금 트랜잭션 안에서 안쪽 실패(키 충돌·쿠폰 NOT_FOUND의 rollbackOnly)가 나도 바깥은 계속 간다 — PostgreSQL은 실패한
     * 문장이 트랜잭션을 버리므로 안쪽은 저장점이어야 한다
     */
    @Test
    void innerFailuresDoNotPoisonProfileLock() {
        store.createAccount("A", "h", 1);
        store.putProfile("A", 1, "{}", 1);
        store.addAudit(audit("m", 0, "A", "done"));
        com.fabdefense.server.coupon.CouponStore coupons = new com.fabdefense.server.coupon.CouponStore(ds);
        com.fabdefense.server.ads.AdViewStore ads = new com.fabdefense.server.ads.AdViewStore(ds);
        assertTrue(ads.claim("n1", "A", "gold", 5));
        Boolean done = store.withProfileLock("A", () -> {
            assertFalse(store.createAccount("A", "h2", 2), "계정 키 충돌");
            assertFalse(store.addAudit(audit("m", 0, "A", "done")), "재생 줄 키 충돌");
            assertTrue(store.addPurchase("r1", "A", "p", 3));
            assertFalse(store.addPurchase("r1", "A", "p", 3), "구매 키 충돌");
            assertTrue(store.linkIdentity("g", "s", "A", 3));
            assertFalse(store.linkIdentity("g", "s", "B", 3), "연결 키 충돌");
            store.addFlag("A", "x", 4);
            store.addFlag("A", "y", 4);
            store.addUnverified("A", 4);
            store.setIapCursor("c", 1);
            store.setIapCursor("c", 2);
            assertTrue(store.claimLease("l", 10, 20));
            assertFalse(store.claimLease("l", 11, 21), "임대 중");
            assertTrue(store.addMatch(new AccountStore.StoredMatch("M", "n1", "v", true, false, 0, "{}", List.of("A"), 1,
                    null, null)));
            assertFalse(store.addMatch(new AccountStore.StoredMatch("M", "n1", "v", true, false, 0, "{}", List.of("A"), 1,
                    null, null)), "판 머리 키 충돌");
            assertFalse(store.putProfileAddAudit("A", 2, "{\"g\":1}", 5, audit("m", 0, "A", "done"), "n1"),
                    "줄이 이미 있으면 false");
            assertEquals(1, store.loadProfile("A").rev(), "프로필 그대로");
            assertEquals(com.fabdefense.server.coupon.CouponStore.Code.NOT_FOUND,
                    coupons.redeem("NOPE", "A", "app", 1).code(), "쿠폰 실패 (안쪽 rollbackOnly)");
            assertFalse(ads.claim("n1", "A", "gold", 6), "이미 쓴 광고 줄 (안쪽 INSERT 충돌 뒤 UPDATE 0)");
            assertEquals(com.fabdefense.server.ads.AdViewStore.Ssv.RECORDED, ads.recordSsv("n1", "A", "gold", "t", 6));
            assertEquals(com.fabdefense.server.ads.AdViewStore.Ssv.AGAIN, ads.recordSsv("n1", "A", "gold", "t", 6));
            assertEquals(com.fabdefense.server.ads.AdViewStore.Ssv.RECORDED, ads.recordSsv("n2", "B", "gold", "t", 6));
            assertFalse(ads.claim("n2", "A", "gold", 7), "다른 계정의 줄은 못 쓴다 (안쪽 INSERT 충돌 뒤)");
            // 안쪽이 다 실패한 뒤에도 바깥 트랜잭션은 산다
            assertTrue(store.putProfile("A", 2, "{\"g\":2}", 7));
            return true;
        });
        assertTrue(done);
        assertEquals(new StoredProfile(2, "{\"g\":2}"), store.loadProfile("A"), "바깥 저장이 남는다");
        assertEquals(2, store.flagCount("A"));
        assertEquals(1, store.unverified("A"));
        assertEquals(2L, store.iapCursor("c"));
        assertNotNull(store.loadMatch("M"));
    }

    /** 317 §2: 두 스레드가 같은 계정을 잠그면 차례로 — 둘 다 성공, rev +2 (잠금 없이는 하나가 rev 충돌로 진다) */
    @Test
    void profileLockSerializesThreads() throws Exception {
        store.putProfile("A", 1, "{}", 1);
        CyclicBarrier barrier = new CyclicBarrier(2);
        boolean[] ok = new boolean[2];
        Thread[] ts = new Thread[2];
        for (int i = 0; i < 2; i++) {
            int k = i;
            ts[i] = new Thread(() -> {
                try {
                    barrier.await();
                    ok[k] = store.withProfileLock("A", () -> {
                        long rev = store.loadProfile("A").rev();
                        try {
                            Thread.sleep(50); // 읽기와 저장 사이 — 잠금이 없으면 둘이 같은 rev를 읽는다
                        } catch (InterruptedException e) {
                            throw new RuntimeException(e);
                        }
                        return store.putProfile("A", rev + 1, "{\"k\":" + k + "}", 2);
                    });
                } catch (Exception e) {
                    throw new RuntimeException(e);
                }
            });
            ts[i].start();
        }
        for (Thread t : ts) {
            t.join();
        }
        assertTrue(ok[0] && ok[1], "둘 다 저장");
        assertEquals(3, store.loadProfile("A").rev());
    }

    /** 317 §4-2: 지급 + 재생 줄 한 트랜잭션 — 줄 충돌이면 둘 다 안 함(false), rev가 틀리면 줄도 되돌리고 예외 */
    @Test
    void profileAddAuditIsAtomic() {
        store.putProfile("A", 1, "{}", 1);
        assertThrows(IllegalStateException.class,
                () -> store.putProfileAddAudit("A", 1, "{\"g\":1}", 5, audit("m", 0, "A", "done"), "n1"));
        assertNull(store.audit("m", 0), "rev가 틀리면 줄도 되돌린다");
        assertTrue(store.putProfileAddAudit("A", 2, "{\"g\":1}", 5, audit("m", 0, "A", "done"), "n1"));
        assertEquals(new StoredProfile(2, "{\"g\":1}"), store.loadProfile("A"));
        assertFalse(store.putProfileAddAudit("A", 3, "{\"g\":2}", 6, audit("m", 0, "A", "done"), "n2"),
                "다른 노드가 먼저 넣은 줄");
        assertEquals(2, store.loadProfile("A").rev(), "지급도 없다");
    }

    /** 317 §3: 노드 사이 사건 — 자기 노드 것은 빼고 id 차례로, 치우기 */
    @Test
    void nodeEvents() {
        assertEquals(0, store.lastNodeEventId());
        store.addNodeEvent("logout", "A", "n1", 100);
        store.addNodeEvent("profile", "B", "n2", 200);
        store.addNodeEvent("logout", "C", "n1", 300);
        long last = store.lastNodeEventId();
        assertTrue(last >= 3);
        List<AccountStore.NodeEvent> forN2 = store.nodeEvents(0, "n2", 10);
        assertEquals(List.of("A", "C"), forN2.stream().map(AccountStore.NodeEvent::account).toList(), "n2는 n1 것만");
        assertEquals("logout", forN2.get(0).kind());
        assertEquals("n1", forN2.get(0).node());
        assertEquals(List.of("B"), store.nodeEvents(0, "n1", 10).stream().map(AccountStore.NodeEvent::account).toList());
        assertEquals(List.of("C"), store.nodeEvents(forN2.get(0).id(), "n2", 10).stream()
                .map(AccountStore.NodeEvent::account).toList(), "id 뒤만");
        assertEquals(1, store.nodeEvents(0, "n2", 1).size(), "limit");
        assertTrue(store.nodeEvents(last, "n2", 10).isEmpty());
        store.purgeNodeEvents(250);
        assertEquals(List.of("C"), store.nodeEvents(0, "n2", 10).stream().map(AccountStore.NodeEvent::account).toList(),
                "created_at < 250 치움");
        assertEquals(last, store.lastNodeEventId(), "치워도 마지막 id는 그대로");
    }

    /** 317 §4-1: 판 머리 넣기·끝내기(기록)·읽기·지우기·치우기 */
    @Test
    void matchBookRows() {
        AccountStore.StoredMatch m = new AccountStore.StoredMatch("M1", "n1", "v1", false, true, 2, "{\"seed_value\":7}",
                List.of("A", "B"), 1000, null, null);
        assertTrue(store.addMatch(m));
        assertFalse(store.addMatch(m), "같은 id는 한 번");
        AccountStore.StoredMatch got = store.loadMatch("M1");
        assertEquals("n1", got.node());
        assertEquals("v1", got.version());
        assertFalse(got.solo());
        assertTrue(got.friend());
        assertEquals(2, got.difficulty());
        assertEquals("{\"seed_value\":7}", got.config());
        assertEquals(List.of("A", "B"), got.accounts());
        assertEquals(1000, got.startedAt());
        assertNull(got.endedAt());
        assertNull(got.log());
        assertNull(store.loadMatch("none"));
        assertTrue(store.endMatch("M1", 2000, "{\"v\":1}"));
        assertFalse(store.endMatch("M1", 2500, "{\"v\":2}"), "끝은 한 번");
        got = store.loadMatch("M1");
        assertEquals(2000L, got.endedAt());
        assertEquals("{\"v\":1}", got.log());
        assertTrue(store.addMatch(new AccountStore.StoredMatch("S", "n1", "v1", true, false, 0, "{}", List.of("A", ""),
                3000, null, null)));
        assertEquals(List.of("A", ""), store.loadMatch("S").accounts(), "빈 자리는 빈 문자열");
        assertTrue(store.endMatch("S", 3500, null), "기록 없이 끝");
        assertNull(store.loadMatch("S").log());
        assertEquals(1, store.purgeMatches(2000), "started_at < 2000");
        assertNull(store.loadMatch("M1"));
        assertNotNull(store.loadMatch("S"));
        store.deleteMatch("S");
        assertNull(store.loadMatch("S"));
        assertThrows(IllegalArgumentException.class, () -> store.addMatch(new AccountStore.StoredMatch("X", "n1", "v",
                true, false, 0, "x".repeat(JdbcAccountStore.MAX_MATCH_CONFIG + 1), List.of("A"), 1, null, null)));
    }

    /** 342 §2-2: 오늘의 도전 판은 날 번호를 함께 적는다 (보통 판 null) */
    @Test
    void matchBookDailyDay() {
        assertTrue(store.addMatch(new AccountStore.StoredMatch("D", "n1", "v1", true, false, 0, "{}", List.of("A"), 1,
                null, null, 20406L)));
        assertEquals(20406L, store.loadMatch("D").dailyDay());
        assertTrue(store.addMatch(new AccountStore.StoredMatch("P", "n1", "v1", true, false, 0, "{}", List.of("A"), 1,
                null, null)));
        assertNull(store.loadMatch("P").dailyDay());
        assertTrue(store.endMatch("D", 5, null));
        assertEquals(20406L, store.loadMatch("D").dailyDay());
    }

    static AccountStore.DailyScore score(long day, String account, boolean won, int wave, long at) {
        return new AccountStore.DailyScore(day, account, won, wave, at, "m-" + account + at, 1, 2, 3);
    }

    /** 340 §5: 그날·계정마다 가장 좋은 기록 하나 (이김 → 웨이브 → 먼저), 순위·계정 수, 이름 바꾸기, 계정 삭제 */
    @Test
    void dailyScores() {
        assertTrue(store.putDailyScore(score(7, "A", false, 20, 100)));
        assertFalse(store.putDailyScore(score(7, "A", false, 19, 200)), "낮은 웨이브");
        assertFalse(store.putDailyScore(score(7, "A", false, 20, 300)), "같은 웨이브 늦게");
        assertTrue(store.putDailyScore(score(7, "A", false, 20, 50)), "같은 웨이브 먼저 (재생 차례가 바뀐 판)");
        assertTrue(store.putDailyScore(score(7, "A", false, 25, 400)));
        assertEquals(25, store.dailyScore(7, "A").wave());
        assertEquals("m-A400", store.dailyScore(7, "A").matchId());
        assertTrue(store.putDailyScore(score(7, "B", true, 50, 900)));
        assertFalse(store.putDailyScore(score(7, "B", false, 49, 100)), "이긴 기록이 앞");
        assertTrue(store.putDailyScore(score(7, "C", false, 25, 400)));
        assertTrue(store.putDailyScore(score(7, "D", false, 25, 500)));
        assertTrue(store.putDailyScore(score(8, "E", true, 50, 1)));
        assertNull(store.dailyScore(7, "E"));
        List<AccountStore.DailyScore> top = store.dailyTop(7, 50);
        assertEquals(List.of("B", "A", "C", "D"), top.stream().map(AccountStore.DailyScore::account).toList());
        assertTrue(top.get(0).won());
        assertEquals(1, store.dailyTop(7, 1).size());
        assertEquals(0, store.dailyAhead(store.dailyScore(7, "B")));
        assertEquals(1, store.dailyAhead(store.dailyScore(7, "A")));
        assertEquals(1, store.dailyAhead(store.dailyScore(7, "C")), "같은 기록은 같은 순위");
        assertEquals(3, store.dailyAhead(store.dailyScore(7, "D")));
        assertEquals(4, store.dailyPlayers(7));
        assertEquals(1, store.dailyPlayers(8));
        store.renameDailyScore(7, "A", 9, 8, 7);
        assertEquals(List.of(9L, 8L, 7L), List.of(store.dailyScore(7, "A").nickA(), store.dailyScore(7, "A").nickN(),
                store.dailyScore(7, "A").nickNum()));
        assertTrue(store.createAccount("A", "h", 1));
        store.deleteAccount("A", 2);
        assertNull(store.dailyScore(7, "A"));
        assertEquals(3, store.dailyPlayers(7));
        assertFalse(store.putDailyScore(score(7, "A", true, 50, 1000)), "지운 계정은 다시 넣지 않는다 (재생과 삭제가 겹칠 때)");
        assertNull(store.dailyScore(7, "A"));
    }

    /** 342 §2-5 pending: 이 계정의 since 뒤 기다리는(queued·held) 줄에 글자가 있나 — LIKE 특수 글자는 글자 그대로 */
    @Test
    void openAuditWithFindsWaitingRows() {
        String needle = "\"daily_day\":\"7\"";
        store.addAudit(new AccountStore.Audit("M1", 0, "A", "queued", "daily", "{\"mode\":\"daily\",\"daily_day\":\"7\"}",
                "{}", "{}", 0, 10, 10));
        store.addAudit(new AccountStore.Audit("M2", 0, "A", "ok", "daily", "{\"daily_day\":\"8\"}", "{}", "", 0, 10,
                10));
        assertTrue(store.openAuditWith("A", 5, needle));
        assertFalse(store.openAuditWith("A", 11, needle), "since 앞 줄");
        assertFalse(store.openAuditWith("B", 5, needle));
        assertFalse(store.openAuditWith("A", 5, "\"daily_day\":\"8\""), "끝난 줄");
        assertFalse(store.openAuditWith("A", 5, "\"daily%day\""), "% 는 글자 그대로");
        assertFalse(store.openAuditWith("A", 5, "\"daily_day\":\"7_\""));
    }

    /** 317 §5: 임대 선점은 하나만 — 끝 시각이 지나야 다음 */
    @Test
    void leaseClaimedOnce() {
        assertTrue(store.claimLease("g", 100, 160));
        assertFalse(store.claimLease("g", 150, 210));
        assertFalse(store.claimLease("g", 160, 220), "num < now 라야");
        assertTrue(store.claimLease("g", 161, 221));
        assertFalse(store.claimLease("g", 200, 260));
        assertTrue(store.claimLease("other", 200, 260), "이름마다 따로");
    }
}
