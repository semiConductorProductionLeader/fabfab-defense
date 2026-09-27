package com.fabdefense.server.econ;

import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 실제 결제 검증 설정 (구현사항 215 §6-6). 비밀값은 구글 서비스 계정 키 파일 하나이고, 경로만 환경 변수로 받는다.
 * appleEnvironments: JWS environment 중 받는 것 (앱 심사는 운영 앱으로 샌드박스 결제를 하므로 기본은 둘 다)
 */
@ConfigurationProperties("iap")
public record IapProperties(
        @DefaultValue("com.factoryjam.fabfabdefense") String appleBundleId,
        @DefaultValue("Production,Sandbox") List<String> appleEnvironments,
        @DefaultValue("com.factoryjam.fabfabdefense") String googlePackage,
        @DefaultValue("") String googleServiceAccountFile,
        @DefaultValue("true") boolean googleTestPurchases,
        @DefaultValue("https://androidpublisher.googleapis.com") String googleApiBase,
        @DefaultValue("10000") long googleTimeoutMs) {

    public static IapProperties defaults() {
        return new IapProperties("com.factoryjam.fabfabdefense", List.of("Production", "Sandbox"),
                "com.factoryjam.fabfabdefense", "", true, "https://androidpublisher.googleapis.com", 10000);
    }
}
