package com.fabdefense.server.admin;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** 운영자 요청 설정 (구현사항 179 §3). token이 비면 운영자 요청을 모두 막는다. 값은 환경 변수 ADMIN_TOKEN으로만 준다 */
@ConfigurationProperties("admin")
public record AdminProperties(@DefaultValue("") String token) {
}
