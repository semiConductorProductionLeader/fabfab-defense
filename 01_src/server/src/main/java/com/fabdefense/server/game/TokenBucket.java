package com.fabdefense.server.game;

/**
 * 토큰 통 (287 §2-1): 초당 rate개씩 차고 burst개까지 담는다. 메시지 하나에 하나를 쓴다.
 * 한 연결의 메시지는 차례로 오지만 판 릴레이·로비가 다른 스레드일 수 있어 잠근다.
 */
public final class TokenBucket {
    private final double ratePerMs;
    private final double burst;
    private double tokens;
    private long lastMs;

    public TokenBucket(double perSecond, int burst, long nowMs) {
        this.ratePerMs = perSecond / 1000.0;
        this.burst = burst;
        this.tokens = burst;
        this.lastMs = nowMs;
    }

    /** 하나 쓴다. 비었으면 false */
    public synchronized boolean take(long nowMs) {
        if (nowMs > lastMs) {
            tokens = Math.min(burst, tokens + (nowMs - lastMs) * ratePerMs);
            lastMs = nowMs;
        }
        if (tokens < 1) {
            return false;
        }
        tokens -= 1;
        return true;
    }
}
