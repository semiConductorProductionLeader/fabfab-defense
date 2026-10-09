package com.fabdefense.loadtest;

import java.util.Map;

/**
 * 릴레이 한 단계 결과 (207 §3). 서버 자원 값은 스크립트가 띄운 서버일 때만 (없으면 −1).
 * 바뀜 1: 메타 왕복·판 결과 왕복 (--meta-sec, 없으면 빈 표본), DB 자원 (--db-stats, 없으면 −1)
 */
public record RelayResult(int pairs, int connected, int connectFailed, Stats register, Stats match, Stats delay,
        Stats turn, long sentTurns, long echoedTurns, long partnerTurns, Map<String, Integer> errors,
        int closedMidway, int unfinished, long elapsedMs, Stats lag, long startMs, long endMs,
        double cpuAvg, double cpuMax, double rssMaxMb, Stats meta, Stats result,
        double dbCpuAvg, double dbCpuMax, double dbMemMaxMb) {

    /** 메타·DB 없이 (207 §3 그대로) */
    public RelayResult(int pairs, int connected, int connectFailed, Stats register, Stats match, Stats delay,
            Stats turn, long sentTurns, long echoedTurns, long partnerTurns, Map<String, Integer> errors,
            int closedMidway, int unfinished, long elapsedMs, Stats lag, long startMs, long endMs,
            double cpuAvg, double cpuMax, double rssMaxMb) {
        this(pairs, connected, connectFailed, register, match, delay, turn, sentTurns, echoedTurns, partnerTurns,
                errors, closedMidway, unfinished, elapsedMs, lag, startMs, endMs, cpuAvg, cpuMax, rssMaxMb,
                new Stats(), new Stats(), -1, -1, -1);
    }

    /** 입력 지연 최소 3턴 = 150ms 안에 동료에게 닿아야 화면이 기다리지 않는다 (29 §3) */
    public static final double P99_LIMIT_MS = 150;
    /**
     * 봇 스케줄러가 계획 시각보다 이만큼(5틱) 늦으면 서버가 아니라 봇이 한계 — 부하가 표시보다 작다.
     * 늦은 턴은 다음 틱에 몰아 보내 총량은 같으므로 한두 틱 지각은 괜찮다 (210 과제 3)
     */
    public static final double LAG_LIMIT_MS = 250;

    public boolean botLimited() {
        return lag.count() > 0 && lag.p99() > LAG_LIMIT_MS;
    }

    public boolean passes() {
        return !botLimited() && connectFailed == 0 && connected == pairs * 2 && match.count() == pairs * 2
                && sentTurns > 0 && echoedTurns >= sentTurns * 0.999 && turn.p99() <= P99_LIMIT_MS
                && errors.isEmpty() && closedMidway == 0 && unfinished == 0;
    }

    RelayResult withServer(double avg, double max, double rssMb) {
        return new RelayResult(pairs, connected, connectFailed, register, match, delay, turn, sentTurns, echoedTurns,
                partnerTurns, errors, closedMidway, unfinished, elapsedMs, lag, startMs, endMs,
                avg, max, rssMb, meta, result, dbCpuAvg, dbCpuMax, dbMemMaxMb);
    }

    RelayResult withDb(double avg, double max, double memMb) {
        return new RelayResult(pairs, connected, connectFailed, register, match, delay, turn, sentTurns, echoedTurns,
                partnerTurns, errors, closedMidway, unfinished, elapsedMs, lag, startMs, endMs,
                cpuAvg, cpuMax, rssMaxMb, meta, result, avg, max, memMb);
    }
}
