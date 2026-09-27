package com.fabdefense.loadtest;

import java.util.Map;

/** 릴레이 한 단계 결과 (207 §3). 서버 자원 값은 스크립트가 띄운 서버일 때만 (없으면 −1) */
public record RelayResult(int pairs, int connected, int connectFailed, Stats register, Stats match, Stats delay,
        Stats turn, long sentTurns, long echoedTurns, long partnerTurns, Map<String, Integer> errors,
        int closedMidway, int unfinished, long elapsedMs, double schedulerLagMaxMs, long startMs, long endMs,
        double cpuAvg, double cpuMax, double rssMaxMb) {

    /** 입력 지연 최소 3턴 = 150ms 안에 동료에게 닿아야 화면이 기다리지 않는다 (29 §3) */
    public static final double P99_LIMIT_MS = 150;

    public boolean passes() {
        return connectFailed == 0 && connected == pairs * 2 && match.count() == pairs * 2
                && sentTurns > 0 && echoedTurns >= sentTurns * 0.999 && turn.p99() <= P99_LIMIT_MS
                && errors.isEmpty() && closedMidway == 0 && unfinished == 0;
    }

    RelayResult withServer(double avg, double max, double rssMb) {
        return new RelayResult(pairs, connected, connectFailed, register, match, delay, turn, sentTurns, echoedTurns,
                partnerTurns, errors, closedMidway, unfinished, elapsedMs, schedulerLagMaxMs, startMs, endMs,
                avg, max, rssMb);
    }
}
