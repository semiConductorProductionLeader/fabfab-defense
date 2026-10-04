package com.fabdefense.server.coupon;

import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * 쿠폰 쓰기 (구현사항 280 §3-3·§3-4): 시도 제한 → 정규화 → 저장소 한 트랜잭션. 앱(meta coupon)과 웹(POST /coupon/redeem)이 같이 쓴다.
 * 실패로 세는 것: 없는 코드·모양 틀림·없는 계정 (코드가 있음을 뜻하는 결과는 세지 않는다).
 */
public final class Coupons {
    private static final Logger log = LoggerFactory.getLogger(Coupons.class);

    private final CouponStore store;
    private final CouponLimiter limiter;
    private final LongSupplier nowMs;

    public Coupons(CouponStore store, CouponLimiter limiter, LongSupplier nowMs) {
        this.store = store;
        this.limiter = limiter;
        this.nowMs = nowMs;
    }

    public CouponStore store() {
        return store;
    }

    /**
     * via "app" | "web". ip는 웹만 (앱은 null — 로그인한 계정 제한이 맞다). 웹은 ClientIp.bucket으로 묶은 값.
     * 계정 열쇠: 앱 "a:계정", 웹 "w:IP|계정" — 웹 실패가 그 계정의 앱 쿠폰을 막지 못하게 (287 §4)
     */
    public CouponStore.Redeemed redeem(String account, String raw, String via, String ip) {
        long now = nowMs.getAsLong();
        String accKey = ip == null ? "a:" + account : "w:" + ip + "|" + account;
        String failKey = ip == null ? null : "f:" + ip;
        String reqKey = ip == null ? null : "r:" + ip;
        if (limiter.blocked(accKey, CouponLimiter.ACCOUNT_FAILS, now)
                || ip != null && (limiter.blocked(failKey, CouponLimiter.IP_FAILS, now)
                        || limiter.blocked(reqKey, CouponLimiter.IP_REQUESTS, now))) {
            return new CouponStore.Redeemed(CouponStore.Code.TOO_MANY, 0);
        }
        if (reqKey != null) {
            limiter.count(reqKey, now);
        }
        String code = CouponCodes.normalize(raw);
        CouponStore.Redeemed r = code == null ? new CouponStore.Redeemed(CouponStore.Code.NOT_FOUND, 0)
                : store.redeem(code, account, via, now / 1000);
        if (r.code() == CouponStore.Code.NOT_FOUND || r.code() == CouponStore.Code.NO_ACCOUNT) {
            limiter.count(accKey, now);
            if (failKey != null) {
                limiter.count(failKey, now);
            }
        } else if (r.code() == CouponStore.Code.OK) {
            log.info("coupon {} redeemed by {} via {}", code, account, via);
        }
        return r;
    }
}
