package com.fabdefense.server.admin;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.ConstructorBinding;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 운영자 요청 설정 (구현사항 179 §3, 258 §3-1). token이 비면 운영자 요청을 모두 막는다. 값은 환경 변수 ADMIN_TOKEN으로만 준다.
 * port: 관리 포트 (ADMIN_PORT, 0 = 끔). 켜면 그 포트에 커넥터를 더하고, 그 포트로 온 요청은 루프백과 같게 본다 (토큰은 그래도 필요).
 */
@ConfigurationProperties("admin")
public record AdminProperties(String token, int port) {
    @ConstructorBinding
    public AdminProperties(@DefaultValue("") String token, @DefaultValue("0") int port) {
        this.token = token;
        this.port = port;
    }

    /** 관리 포트 없이 (테스트·옛 호출) */
    public AdminProperties(String token) {
        this(token, 0);
    }
}
