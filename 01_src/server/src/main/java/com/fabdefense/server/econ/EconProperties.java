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
        @DefaultValue("540") int adDayOffsetMinutes,
        /** 검증 대기열 길이. 넘치면 VERIFY_UNAVAILABLE (최종 리뷰 I3) */
        @DefaultValue("32") int verifyQueue,
        /** 계정마다 동시에 검증하는 판 결과 수 */
        @DefaultValue("2") int maxVerifyPerAccount,
        /** 계정마다 장부에 두는 혼자 하기 판 수. 넘치면 검증 중이 아닌 오래된 판부터 뺀다 */
        @DefaultValue("3") int maxOpenSolo) {
}
