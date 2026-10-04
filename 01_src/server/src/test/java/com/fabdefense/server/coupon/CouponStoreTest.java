package com.fabdefense.server.coupon;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.coupon.CouponStore.Code;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.store.JdbcAccountStore;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 280 §3-3: 사용 한 트랜잭션 (우편·기록·사용 수), 기간·꺼짐·한도·계정당 1회, 동시 요청, 계정 삭제 */
class CouponStoreTest {
    private static final AtomicInteger DB = new AtomicInteger();
    static final long NOW = 1_790_000_000L;
    static final String ITEMS = "[{\"kind\":\"diamonds\",\"min\":50,\"max\":50}]";

    AccountStore accounts;
    CouponStore store;

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:coupon" + DB.incrementAndGet() + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        return h2;
    }

    @BeforeEach
    void setUp() {
        DataSource ds = newDataSource();
        accounts = new JdbcAccountStore(ds);
        store = new CouponStore(ds);
        for (int i = 0; i < 20; i++) {
            accounts.createAccount(acc(i), "h", 1);
        }
    }

    static String acc(int i) {
        return String.format("ACC%07d", i);
    }

    long make(String code, long starts, long ends, int max) {
        long id = store.create(code, "memo", ITEMS, starts, ends, max, NOW);
        assertTrue(id > 0);
        return id;
    }

    @Test
    void redeemSendsMailRecordsAndCounts() {
        long id = make("FABFAB2026", NOW - 10, 0, 0);
        var r = store.redeem("FABFAB2026", acc(0), "app", NOW);
        assertEquals(Code.OK, r.code());
        assertTrue(r.mailId() > 0);
        var mails = accounts.mailsFor(acc(0), NOW);
        assertEquals(1, mails.size());
        var m = mails.get(0);
        assertEquals(r.mailId(), m.id());
        assertEquals(acc(0), m.target());
        assertEquals(ITEMS, m.items());
        assertEquals(NOW + 30 * 86400L, m.expires());
        assertTrue(m.title().contains("쿠폰 보상"));
        assertTrue(m.body().contains("쿠폰 FABFAB2026 보상"), m.body());
        assertEquals(0, accounts.mailsFor(acc(1), NOW).size(), "다른 계정 앞이 아니다");
        assertEquals(1, store.get(id).used());
        assertEquals(1, store.redemptionsOf(acc(0)));
        assertEquals(Code.USED, store.redeem("FABFAB2026", acc(0), "web", NOW + 5).code(), "앱·웹 합쳐 계정당 한 번");
        assertEquals(1, store.get(id).used());
        assertEquals(1, accounts.mailsFor(acc(0), NOW).size());
    }

    @Test
    void closedCoupons() {
        make("SOON1234", NOW + 100, 0, 0);
        make("OVER1234", NOW - 100, NOW, 0);
        long off = make("OFF12345", NOW - 100, 0, 0);
        store.setActive(off, false);
        assertEquals(Code.NOT_FOUND, store.redeem("NOPE1234", acc(0), "app", NOW).code());
        assertEquals(Code.NOT_STARTED, store.redeem("SOON1234", acc(0), "app", NOW).code());
        assertEquals(Code.EXPIRED, store.redeem("OVER1234", acc(0), "app", NOW).code(), "끝 시각은 들지 않는다");
        assertEquals(Code.DISABLED, store.redeem("OFF12345", acc(0), "app", NOW).code());
        assertEquals(Code.NO_ACCOUNT, store.redeem("SOON1234", "NOBODY", "web", NOW + 200).code());
        assertEquals(0, store.redemptionsOf(acc(0)), "실패는 기록이 남지 않는다");
        assertEquals(0, accounts.mailsFor(acc(0), NOW).size());
        store.setActive(off, true);
        assertEquals(Code.OK, store.redeem("OFF12345", acc(0), "app", NOW).code(), "다시 켜기");
        assertEquals(false, store.setActive(9999, false));
    }

    @Test
    void limitIsKept() {
        long id = make("LIMIT222", NOW - 1, 0, 2);
        assertEquals(Code.OK, store.redeem("LIMIT222", acc(0), "app", NOW).code());
        assertEquals(Code.OK, store.redeem("LIMIT222", acc(1), "app", NOW).code());
        assertEquals(Code.LIMIT, store.redeem("LIMIT222", acc(2), "app", NOW).code());
        assertEquals(2, store.get(id).used());
        assertEquals(0, store.redemptionsOf(acc(2)), "되돌림");
        assertEquals(0, accounts.mailsFor(acc(2), NOW).size());
    }

    @Test
    void duplicateCodeIsRefused() {
        make("SAME1234", NOW, 0, 0);
        assertEquals(0, store.create("SAME1234", "", ITEMS, NOW, 0, 0, NOW));
        assertEquals(1, store.recent(10).size());
    }

    @Test
    void concurrentRedeemsKeepLimitAndOncePerAccount() throws Exception {
        long id = make("RUSH5555", NOW - 1, 0, 5);
        List<Callable<Code>> jobs = new ArrayList<>();
        for (int i = 0; i < 16; i++) {
            String a = acc(i);
            jobs.add(() -> store.redeem("RUSH5555", a, "app", NOW).code());
        }
        List<Code> got = runTogether(jobs);
        assertEquals(5, got.stream().filter(c -> c == Code.OK).count(), got.toString());
        assertEquals(11, got.stream().filter(c -> c == Code.LIMIT).count(), got.toString());
        assertEquals(5, store.get(id).used());

        make("ONCE7777", NOW - 1, 0, 0);
        List<Callable<Code>> same = new ArrayList<>();
        for (int i = 0; i < 8; i++) {
            same.add(() -> store.redeem("ONCE7777", acc(19), "web", NOW).code());
        }
        List<Code> one = runTogether(same);
        assertEquals(1, one.stream().filter(c -> c == Code.OK).count(), one.toString());
        assertEquals(7, one.stream().filter(c -> c == Code.USED).count(), one.toString());
    }

    static List<Code> runTogether(List<Callable<Code>> jobs) throws Exception {
        ExecutorService ex = Executors.newFixedThreadPool(jobs.size());
        CountDownLatch go = new CountDownLatch(1);
        try {
            List<Future<Code>> fs = new ArrayList<>();
            for (Callable<Code> j : jobs) {
                fs.add(ex.submit(() -> {
                    go.await();
                    return j.call();
                }));
            }
            go.countDown();
            List<Code> out = new ArrayList<>();
            for (Future<Code> f : fs) {
                out.add(f.get());
            }
            return out;
        } finally {
            ex.shutdownNow();
        }
    }

    @Test
    void accountDeletionRemovesRedemptions() {
        long id = make("GONE1234", NOW - 1, 0, 0);
        assertEquals(Code.OK, store.redeem("GONE1234", acc(3), "app", NOW).code());
        accounts.deleteAccount(acc(3), NOW * 1000);
        assertEquals(0, store.redemptionsOf(acc(3)));
        assertEquals(1, store.get(id).used(), "나눠 준 수는 그대로");
        assertEquals(Code.NO_ACCOUNT, store.redeem("GONE1234", acc(3), "web", NOW).code());
    }

    @Test
    void listNewestFirst() {
        make("AAAA1111", NOW, 0, 0);
        make("BBBB2222", NOW, NOW + 10, 3);
        var l = store.recent(10);
        assertEquals("BBBB2222", l.get(0).code());
        assertEquals(3, l.get(0).maxUses());
        assertEquals(NOW + 10, l.get(0).endsAt());
        assertEquals(true, l.get(0).active());
        assertEquals("memo", l.get(1).memo());
    }

    @Test
    void webFailuresDoNotBlockAppForThatAccount() { // 287 §4: 웹 실패 열쇠는 IP+계정, 앱은 계정
        make("APPOK123", NOW - 10, 0, 0);
        long[] now = {NOW * 1000};
        Coupons c = new Coupons(store, new CouponLimiter(), () -> now[0]);
        for (int i = 0; i < CouponLimiter.ACCOUNT_FAILS; i++) {
            assertEquals(Code.NOT_FOUND, c.redeem(acc(5), "WRONG" + i + "XX", "web", "198.51.100.1").code());
        }
        assertEquals(Code.TOO_MANY, c.redeem(acc(5), "WRONGZZZ", "web", "198.51.100.1").code(), "그 IP+계정은 막힘");
        assertEquals(Code.NOT_FOUND, c.redeem(acc(5), "WRONGYYY", "web", "198.51.100.2").code(), "다른 IP는 따로");
        assertEquals(Code.OK, c.redeem(acc(5), "APPOK123", "app", null).code(), "남이 웹에서 틀려도 앱 쿠폰은 된다");
    }
}
