package com.fabdefense.server.game;

import java.nio.ByteBuffer;
import java.util.ArrayDeque;
import java.util.Deque;

/**
 * 연결 하나의 왕복 시간 (구현사항 29 §3). ping 내용 = 보낸 시각(나노초) 8바이트.
 * 보낸 ping의 pong만 표본으로 쓴다. srtt = 7/8 이전 + 1/8 표본 (첫 표본은 그대로).
 */
public final class RttMeter {
    /** 답을 기다리는 ping 최대 수 (넘으면 오래된 것을 잊는다) */
    static final int MAX_OUTSTANDING = 8;

    private final Deque<Long> outstanding = new ArrayDeque<>();
    private double srttMs = -1;

    public synchronized byte[] ping(long nowNanos) {
        outstanding.addLast(nowNanos);
        if (outstanding.size() > MAX_OUTSTANDING) {
            outstanding.removeFirst();
        }
        return ByteBuffer.allocate(Long.BYTES).putLong(nowNanos).array();
    }

    public synchronized void pong(byte[] payload, long nowNanos) {
        if (payload == null || payload.length != Long.BYTES) {
            return;
        }
        long sent = ByteBuffer.wrap(payload).getLong();
        if (!outstanding.remove(sent) || nowNanos < sent) {
            return;
        }
        double sample = (nowNanos - sent) / 1_000_000.0;
        srttMs = srttMs < 0 ? sample : srttMs * 7 / 8 + sample / 8;
    }

    /** 모르면 −1 */
    public synchronized int rttMs() {
        return srttMs < 0 ? -1 : (int) Math.round(srttMs);
    }
}
