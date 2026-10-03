package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.coupon.CouponLimiter;
import com.fabdefense.server.coupon.CouponStore;
import com.fabdefense.server.coupon.Coupons;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.store.JdbcAccountStore;
import java.util.Map;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 280 §3-5: meta coupon → 우편함 → mail_claim으로 받기. 시도 제한 (앱은 계정만) */
class EconomyCouponTest {
    static final long NOW_MS = 1_790_000_000_000L;
    static int db;

    JdbcAccountStore store;
    CouponStore coupons;
    Economy eco;
    FakeClient c;
    long now = NOW_MS;

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:ecocoupon" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        store = new JdbcAccountStore(h2);
        coupons = new CouponStore(h2);
        store.createAccount("A", "h", NOW_MS / 1000);
        eco = TestEcon.economy(store, () -> now);
        c = new FakeClient();
        coupons.create("FABFAB2026", "", "[{\"kind\":\"diamonds\",\"min\":70,\"max\":70}]", NOW_MS / 1000 - 10, 0, 0,
                NOW_MS / 1000);
    }

    Map<String, Object> send(String json) {
        return EconomyTest.send(eco, c, "A", json);
    }

    @Test
    void withoutCouponsIsUnavailable() {
        assertEquals("UNAVAILABLE", send("{'id':1,'op':'coupon','code':'FABFAB2026'}").get("code"));
    }

    @Test
    void redeemThenClaimFromMailbox() {
        eco.setCoupons(new Coupons(coupons, new CouponLimiter(), () -> now));
        Map<String, Object> r = send("{'id':1,'op':'coupon','code':'fabf-ab20-26'}");
        assertEquals(true, r.get("ok"), r.toString());
        String mail = (String) r.get("mail");
        assertTrue(mail.startsWith("m"), mail);
        assertEquals("USED", send("{'id':2,'op':'coupon','code':'FABFAB2026'}").get("code"));
        long before = (Long) EconomyTest.data(send("{'id':3,'op':'mail_list'}")).get("diamonds");
        Map<String, Object> got = send("{'id':4,'op':'mail_claim','mail':'" + mail + "'}");
        assertEquals(true, got.get("ok"), got.toString());
        assertEquals(before + 70, (Long) EconomyTest.data(got).get("diamonds"), "재화는 서버가 우편으로 준다");
    }

    @Test
    void accountFailuresAreLimited() {
        eco.setCoupons(new Coupons(coupons, new CouponLimiter(), () -> now));
        for (int i = 0; i < CouponLimiter.ACCOUNT_FAILS; i++) {
            assertEquals("NOT_FOUND", send("{'id':" + (i + 1) + ",'op':'coupon','code':'WRONG" + i + "XX'}").get("code"));
        }
        assertEquals("TOO_MANY", send("{'id':50,'op':'coupon','code':'FABFAB2026'}").get("code"), "맞는 코드도 막힌다");
        now += CouponLimiter.WINDOW_MS;
        assertEquals(true, send("{'id':51,'op':'coupon','code':'FABFAB2026'}").get("ok"), "15분 뒤 풀림");
    }
}
