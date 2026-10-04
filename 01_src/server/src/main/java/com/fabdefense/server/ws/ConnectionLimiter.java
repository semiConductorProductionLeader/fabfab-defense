package com.fabdefense.server.ws;

import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * 동시 연결 수 (287 §1-3): IP당(ClientIp.key — IPv6 /64)·노드 전체. 0이면 끔. 노드 메모리.
 * 악수에서 full로 먼저 보고(버퍼를 잡기 전에 거절), 연결이 열린 뒤 acquire로 진짜 센다. 닫히면 release.
 */
public final class ConnectionLimiter {
    /** full의 답 */
    public enum Full { NO, IP, TOTAL }

    private final int perIp;
    private final int total;
    private final ConcurrentHashMap<String, AtomicInteger> byIp = new ConcurrentHashMap<>();
    private final AtomicInteger all = new AtomicInteger();

    public ConnectionLimiter(int perIp, int total) {
        this.perIp = perIp;
        this.total = total;
    }

    /** 지금 하나 더 받으면 넘치나 (악수 앞 검사, 세지 않는다) */
    public Full full(String ip) {
        if (total > 0 && all.get() >= total) {
            return Full.TOTAL;
        }
        if (perIp > 0 && ip != null) {
            AtomicInteger n = byIp.get(ip);
            if (n != null && n.get() >= perIp) {
                return Full.IP;
            }
        }
        return Full.NO;
    }

    /** 하나 센다. 넘치면 세지 않고 false */
    public boolean acquire(String ip) {
        if (total > 0 && all.incrementAndGet() > total) {
            all.decrementAndGet();
            return false;
        }
        if (perIp > 0 && ip != null) {
            boolean[] ok = {true};
            byIp.compute(ip, (k, n) -> {
                if (n == null) {
                    n = new AtomicInteger();
                }
                if (n.get() >= perIp) {
                    ok[0] = false;
                } else {
                    n.incrementAndGet();
                }
                return n;
            });
            if (!ok[0]) {
                if (total > 0) {
                    all.decrementAndGet();
                }
                return false;
            }
        }
        return true;
    }

    /** acquire가 true였던 연결이 닫힘 */
    public void release(String ip) {
        if (total > 0) {
            all.decrementAndGet();
        }
        if (perIp > 0 && ip != null) {
            byIp.computeIfPresent(ip, (k, n) -> n.decrementAndGet() <= 0 ? null : n);
        }
    }

    /** 센 연결 수 (테스트·운영 확인, 전체 제한이 꺼졌으면 0) */
    public int count() {
        return all.get();
    }

    /** 이 IP의 연결 수 */
    public int count(String ip) {
        AtomicInteger n = byIp.get(ip);
        return n == null ? 0 : n.get();
    }
}
