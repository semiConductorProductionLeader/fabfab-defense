package com.fabdefense.server.telemetry;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** 플레이 기록 받기 설정 (구현사항 262 §4-4) */
@ConfigurationProperties("telemetry")
public record TelemetryProperties(
        /** 끄면 welcome에 events 깃발이 없고, 받은 events는 OFF로 답한다 */
        @DefaultValue("true") boolean enabled,
        /** 이보다 오래된 줄을 매일 지운다 (2026-10-09 180 → 90, DB 용량 — 262 §4-4 바뀜) */
        @DefaultValue("90") int retentionDays,
        /** 한 메시지의 이벤트 수 상한 (넘으면 묶음 전체 BAD) */
        @DefaultValue("50") int maxBatch,
        /** 계정마다 한 시간 창에 받는 이벤트 수 (넘는 것은 버림, 노드마다 메모리) */
        @DefaultValue("600") int hourlyLimit,
        /** DB 쓰기 전 메모리 대기열 상한 (차면 버림) */
        @DefaultValue("10000") int queue) {

    public static TelemetryProperties defaults() {
        return new TelemetryProperties(true, 90, 50, 600, 10000);
    }
}
