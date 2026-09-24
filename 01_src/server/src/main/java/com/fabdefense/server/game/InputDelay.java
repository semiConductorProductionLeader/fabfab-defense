package com.fabdefense.server.game;

/**
 * 판마다 두 사람의 핑으로 입력 지연 턴 수를 정한다 (구현사항 29 §3, 03 §2).
 * 한쪽 입력이 서버를 거쳐 다른 쪽에 닿는 시간 ≈ (rttA + rttB) / 2, +1턴은 흔들림 여유.
 */
public final class InputDelay {
    public static final int TURN_MS = 50;

    /** rtt가 음수면 모름: 아는 쪽 값을 쓰고, 둘 다 모르면 min. */
    public static int turns(int rttA, int rttB, int min, int max) {
        if (rttA < 0 && rttB < 0) {
            return min;
        }
        int a = rttA < 0 ? rttB : rttA;
        int b = rttB < 0 ? rttA : rttB;
        int d = (int) Math.ceil((a + b) / 2.0 / TURN_MS) + 1;
        return Math.clamp(d, min, max);
    }

    private InputDelay() {
    }
}
