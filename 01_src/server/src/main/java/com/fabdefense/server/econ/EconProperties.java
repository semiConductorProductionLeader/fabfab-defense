package com.fabdefense.server.econ;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** 서버 재화·재생 검증 설정 (구현사항 37 §3). 경로는 실행 위치 기준. */
@ConfigurationProperties("econ")
public record EconProperties(
        @DefaultValue("../client/data") String dataDir,
        @DefaultValue("godot") String godotBin,
        @DefaultValue("../client") String clientDir,
        @DefaultValue("120000") long verifyTimeoutMs,
        @DefaultValue("2") int verifyThreads,
        @DefaultValue("45") long minTurnMs,
        @DefaultValue("10800000") long resultTtlMs,
        @DefaultValue("true") boolean fakeReceipts,
        @DefaultValue("540") int adDayOffsetMinutes) {
}
