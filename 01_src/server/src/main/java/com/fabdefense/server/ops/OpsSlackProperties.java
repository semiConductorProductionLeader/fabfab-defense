package com.fabdefense.server.ops;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 운영 슬랙 알림 설정 (구현사항 315 §2). webhook이 비면 기능 전체가 꺼진다 (개발·테스트 기본).
 * 환경 변수 SLACK_WEBHOOK_URL — GitHub 저장소 비밀값과 같은 이름 (노드 .env 한 줄).
 * SLACK_WEBHOOK_URL_SALES(선택)가 있으면 결제·환불만 그리로 간다.
 */
@ConfigurationProperties("ops.slack")
public record OpsSlackProperties(
        /** 슬랙 Incoming Webhook URL. 로그에 찍지 않는다 */
        @DefaultValue("") String webhook,
        /** 결제·환불 전용 웹훅 (선택). 비면 webhook으로 */
        @DefaultValue("") String webhookSales,
        /** 아침 요약 시각 (시, digest-zone 기준) */
        @DefaultValue("9") int digestHour,
        /** 요약의 하루 경계·시각 */
        @DefaultValue("Asia/Seoul") String digestZone,
        /** 보내기 대기열 상한 (차면 버림) */
        @DefaultValue("100") int queue,
        /** 분당 보내는 수 상한 (넘는 것은 버림) */
        @DefaultValue("20") int perMinute,
        @DefaultValue("5000") long connectTimeoutMs,
        @DefaultValue("10000") long readTimeoutMs) {

    public OpsSlackProperties {
        if (digestHour < 0 || digestHour > 23) {
            throw new IllegalArgumentException("ops.slack.digest-hour 0~23");
        }
        if (queue < 1 || perMinute < 1) {
            throw new IllegalArgumentException("ops.slack.queue·per-minute 1 이상");
        }
        java.time.ZoneId.of(digestZone); // 틀린 이름이면 시작하지 않는다
    }

    public static OpsSlackProperties defaults() {
        return new OpsSlackProperties("", "", 9, "Asia/Seoul", 100, 20, 5000, 10000);
    }

    public boolean enabled() {
        return webhook != null && !webhook.isBlank();
    }
}
