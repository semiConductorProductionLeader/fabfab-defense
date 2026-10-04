package com.fabdefense.server.ops;

import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 메모리 고정 창 셈 (쿠폰 시도 제한 280 §3-4, 등록 제한 287 §2-2). 열쇠마다 첫 셈 때 창이 열리고,
 * 창 안에서 한도에 닿으면 창이 끝날 때까지 막는다. 노드마다 따로 센다.
 * 열쇠가 상한을 넘으면 끝난 창 → 아직 막힐 수 없는(셈 &lt; protectFrom) 오래된 열쇠 → (그래도 넘칠 때만) 막힌 열쇠 차례로 버린다 (287 §4).
 */
public class WindowLimiter {
    private static final class Window {
        final long start;
        int count;

        Window(long start) {
            this.start = start;
        }
    }

    /** 넣은 차례 (가장 오래된 것부터 버린다) */
    private final LinkedHashMap<String, Window> windows = new LinkedHashMap<>();
    private final long windowMs;
    private final int maxKeys;
    private final int protectFrom;

    /** protectFrom: 이만큼 센 열쇠는 막혀 있을 수 있다 — 넘칠 때 나중에 버린다 (쓰는 한도 중 가장 작은 값) */
    public WindowLimiter(long windowMs, int maxKeys, int protectFrom) {
        this.windowMs = windowMs;
        this.maxKeys = maxKeys;
        this.protectFrom = Math.max(1, protectFrom);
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

    /** 막혀 있지 않으면 하나 세고 true, 막혀 있으면 false (등록 제한) */
    public synchronized boolean tryCount(String key, int limit, long nowMs) {
        if (blocked(key, limit, nowMs)) {
            return false;
        }
        count(key, nowMs);
        return true;
    }

    public synchronized int size() {
        return windows.size();
    }

    private void prune(long nowMs) {
        windows.values().removeIf(w -> nowMs - w.start >= windowMs);
        if (windows.size() < maxKeys) {
            return;
        }
        // 막힐 수 없는 것부터: 막힌 열쇠를 버리면 그 공격자가 바로 풀린다
        Iterator<Map.Entry<String, Window>> it = windows.entrySet().iterator();
        while (windows.size() >= maxKeys && it.hasNext()) {
            if (it.next().getValue().count < protectFrom) {
                it.remove();
            }
        }
        it = windows.entrySet().iterator();
        while (windows.size() >= maxKeys && it.hasNext()) {
            it.next();
            it.remove();
        }
    }
}
