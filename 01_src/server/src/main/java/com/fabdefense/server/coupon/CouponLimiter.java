package com.fabdefense.server.coupon;

import com.fabdefense.server.ops.WindowLimiter;

/**
 * 쿠폰 시도 제한 (구현사항 280 §3-4, 287 §4). 메모리 고정 창 (WindowLimiter): 열쇠마다 첫 셈 때 창이 열리고,
 * 창 안에서 한도에 닿으면 창이 끝날 때까지 막는다. IP는 여기(메모리)에만 있고 DB·로그에 남기지 않는다. 노드마다 따로 센다.
 * 열쇠가 넘치면 막힌 열쇠는 마지막에 버린다 (가장 작은 한도 ACCOUNT_FAILS에 닿은 열쇠는 지킨다).
 */
public final class CouponLimiter extends WindowLimiter {
    public static final long WINDOW_MS = 15 * 60_000L;
    public static final int ACCOUNT_FAILS = 10;
    public static final int IP_FAILS = 30;
    public static final int IP_REQUESTS = 60;
    static final int MAX_KEYS = 50_000;

    public CouponLimiter() {
        this(WINDOW_MS, MAX_KEYS);
    }

    CouponLimiter(long windowMs, int maxKeys) {
        super(windowMs, maxKeys, ACCOUNT_FAILS);
    }
}
