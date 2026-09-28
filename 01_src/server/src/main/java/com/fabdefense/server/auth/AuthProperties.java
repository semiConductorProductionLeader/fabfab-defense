package com.fabdefense.server.auth;

import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 로그인 연결 설정 (181 §6). 클라이언트 id가 비면 그 제공자는 꺼진다.
 * fakeTokens: 개발용 fake:&lt;sub&gt;:&lt;nonce&gt; 토큰을 받는다 (운영은 끈다)
 * apple: 애플 토큰 교환·폐기 (244 §4-6). 키가 없으면 꺼진다
 */
@ConfigurationProperties("auth")
public record AuthProperties(
        @DefaultValue("false") boolean fakeTokens,
        @DefaultValue("") List<String> googleClientIds,
        @DefaultValue("") List<String> appleClientIds,
        @DefaultValue Apple apple) {

    /** 애플 토큰 교환·폐기 설정. clientId가 비면 appleClientIds의 첫 값 */
    public record Apple(
            @DefaultValue("") String teamId,
            @DefaultValue("") String keyId,
            @DefaultValue("") String keyFile,
            @DefaultValue("") String clientId,
            @DefaultValue(AppleTokens.APPLE_ORIGIN) String baseUrl) {
    }
}
