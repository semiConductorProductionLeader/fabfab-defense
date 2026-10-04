package com.fabdefense.server.econ;

import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** 보상 무결성 보강 설정 (구현사항 289 §14) */
@ConfigurationProperties("econ.integrity")
public record IntegrityProperties(
        /** 서버 버전과 다른 판 줄을 포기(error)하기까지 (판을 만든 때부터) */
        @DefaultValue("604800000") long versionHoldMs,
        /** 버전 다른 줄을 다시 보기까지 (그 버전 노드가 집게) */
        @DefaultValue("3600000") long versionRetryMs,
        /** 계정 하루 보류 줄 상한. 넘으면 DENIED */
        @DefaultValue("10") int maxHeldPerDay,
        /** 기다리는 줄이 넘칠 때 표본 바닥 */
        @DefaultValue("0.05") double minSample,
        /** 확인된 줄이 적은 계정의 혼자 하기 표본 */
        @DefaultValue("0.5") double untrustedSample,
        /** 확인된 줄(ok·granted)이 이만큼이면 믿을 만한 계정 */
        @DefaultValue("5") int trustedAfter,
        /** 계정 결제 요청 1분 상한 */
        @DefaultValue("5") int purchasePerMinute,
        /** 계정 틀린 영수증 1시간 상한 */
        @DefaultValue("10") int invalidPerHour,
        /** 샌드박스·구글 테스트 결제 계정 하루 상한 */
        @DefaultValue("5") int sandboxDailyLimit,
        /** 샌드박스 상한이 없는 계정 id */
        @DefaultValue("") List<String> sandboxAccounts) {

    public IntegrityProperties {
        sandboxAccounts = sandboxAccounts == null ? List.of()
                : sandboxAccounts.stream().map(String::trim).filter(s -> !s.isEmpty()).toList();
    }

    public static IntegrityProperties defaults() {
        return new IntegrityProperties(604800000L, 3600000L, 10, 0.05, 0.5, 5, 5, 10, 5, List.of());
    }
}
