package com.fabdefense.server.econ;

import java.util.ArrayDeque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 결제 요청 횟수 (구현사항 289 §8): 계정마다 1분 시도 수·1시간 틀린 영수증 수. 메모리·노드마다.
 * 세는 것은 Economy가 고른다 — 처음 보는 거래로 스토어 확인을 부른 시도와 틀린 영수증만 (이미 적힌 거래 다시는 안 셈).
 * 넘으면 스토어에 묻기 전에 RATE_LIMITED.
 */
final class PurchaseLimiter {
    static final long MINUTE = 60_000L;
    static final long HOUR = 3_600_000L;
    /** 계정 수가 이를 넘으면 빈 줄을 치운다 */
    static final int PRUNE_AT = 10_000;

    private final Map<String, ArrayDeque<Long>> tries = new ConcurrentHashMap<>();
    private final Map<String, ArrayDeque<Long>> invalid = new ConcurrentHashMap<>();

    /** 상한에 닿았나 (세지 않는다) */
    boolean blocked(String account, long now, int perMinute, int invalidPerHour) {
        if (tries.size() > PRUNE_AT) {
            prune(tries, now - MINUTE);
        }
        if (invalid.size() > PRUNE_AT) {
            prune(invalid, now - HOUR);
        }
        ArrayDeque<Long> bad = invalid.get(account);
        if (bad != null) {
            synchronized (bad) {
                drop(bad, now - HOUR);
                if (bad.size() >= invalidPerHour) {
                    return true;
                }
            }
        }
        ArrayDeque<Long> q = tries.get(account);
        if (q == null) {
            return false;
        }
        synchronized (q) {
            drop(q, now - MINUTE);
            return q.size() >= perMinute;
        }
    }

    /** 시도 하나 (처음 보는 거래로 스토어 확인을 불렀다) */
    void count(String account, long now) {
        ArrayDeque<Long> q = tries.computeIfAbsent(account, k -> new ArrayDeque<>());
        synchronized (q) {
            drop(q, now - MINUTE);
            q.addLast(now);
        }
    }

    /** 틀린 영수증 하나 */
    void invalid(String account, long now) {
        ArrayDeque<Long> q = invalid.computeIfAbsent(account, k -> new ArrayDeque<>());
        synchronized (q) {
            drop(q, now - HOUR);
            q.addLast(now);
        }
    }

    private static void drop(ArrayDeque<Long> q, long before) {
        while (!q.isEmpty() && q.peekFirst() <= before) {
            q.removeFirst();
        }
    }

    private static void prune(Map<String, ArrayDeque<Long>> m, long before) {
        m.entrySet().removeIf(e -> {
            synchronized (e.getValue()) {
                drop(e.getValue(), before);
                return e.getValue().isEmpty();
            }
        });
    }
}
