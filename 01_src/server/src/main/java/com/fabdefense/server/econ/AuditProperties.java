package com.fabdefense.server.econ;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** 판 보상 바로 지급·뒤 재생 설정 (구현사항 224 §4-4) */
@ConfigurationProperties("econ.audit")
public record AuditProperties(
        /** 혼자 하기 표본 (0~1) */
        @DefaultValue("0.2") double soloSample,
        /** 랜덤 협동 표본 (0~1) */
        @DefaultValue("0.05") double coopSample,
        /** 짝 청구 기다림: 이 안에 짝이 같은 청구를 보내면 재생하지 않는다 */
        @DefaultValue("120000") long pairWaitMs,
        /** 하루(광고 날짜 기준) 보상 판 수. 이만큼 받았으면 다음 판은 보류 */
        @DefaultValue("40") int dailyLimit,
        /** 일꾼 주기 (0이면 끔) */
        @DefaultValue("2000") long pollMs,
        /** 재생 오류 재시도 수 */
        @DefaultValue("3") int maxAttempts,
        /** 기다리는 줄이 이만큼이면 표본을 넣지 않는다 */
        @DefaultValue("500") int maxPending,
        /** 재생 오류 뒤 다시 하기까지 */
        @DefaultValue("30000") long retryMs) {

    public static AuditProperties defaults() {
        return new AuditProperties(0.2, 0.05, 120000, 40, 2000, 3, 500, 30000);
    }
}
