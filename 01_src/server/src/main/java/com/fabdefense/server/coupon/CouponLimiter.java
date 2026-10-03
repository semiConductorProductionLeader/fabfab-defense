package com.fabdefense.server.coupon;

import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 쿠폰 시도 제한 (구현사항 280 §3-4). 메모리 고정 창: 열쇠마다 첫 셈 때 창이 열리고, 창 안에서 한도에 닿으면 창이 끝날 때까지 막는다.
 * IP는 여기(메모리)에만 있고 DB·로그에 남기지 않는다. 노드마다 따로 센다.
 */
public final class CouponLimiter {
    public static final long WINDOW_MS = 15 * 60_000L;
    public static final int ACCOUNT_FAILS = 10;
    public static final int IP_FAILS = 30;
    public static final int IP_REQUESTS = 60;
    static final int MAX_KEYS = 10_000;

    private static final class Window {
        long start;
        int count;

        Window(long start) {
            this.start = start;
        }
    }

    /** 넣은 차례 (가장 오래된 것부터 버린다) */
    private final LinkedHashMap<String, Window> windows = new LinkedHashMap<>();
    private final long windowMs;
    private final int maxKeys;

    public CouponLimiter() {
        this(WINDOW_MS, MAX_KEYS);
    }

    CouponLimiter(long windowMs, int maxKeys) {
        this.windowMs = windowMs;
        this.maxKeys = maxKeys;
    }

    /** 이 열쇠가 막혀 있나 (한도에 닿음) */
    public synchronized boolean blocked(String key, int limit, long nowMs) {
        Window w = windows.get(key);
        return w != null && nowMs - w.start < windowMs && w.count >= limit;
    }

    /** 하나 센다 */
    public synchronized void count(String key, long nowMs) {
        Window w = windows.get(key);
        if (w == null || nowMs - w.start >= windowMs) {
            if (w != null) {
                windows.remove(key);
            }
            if (windows.size() >= maxKeys) {
                prune(nowMs);
            }
            w = new Window(nowMs);
            windows.put(key, w);
        }
        w.count++;
    }

    synchronized int size() {
        return windows.size();
    }

    /** 끝난 창을 치우고, 그래도 넘치면 오래된 것부터 버린다 */
    private void prune(long nowMs) {
        windows.values().removeIf(w -> nowMs - w.start >= windowMs);
        Iterator<Map.Entry<String, Window>> it = windows.entrySet().iterator();
        while (windows.size() >= maxKeys && it.hasNext()) {
            it.next();
            it.remove();
        }
    }
}
