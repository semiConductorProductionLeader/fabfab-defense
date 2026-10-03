package com.fabdefense.server.coupon;

import java.util.Arrays;
import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** 쿠폰 설정 (구현사항 280 §3-6): 웹 요청 켜기, 받는 웹 출처(쉼표) */
@ConfigurationProperties("coupon")
public record CouponProperties(
        /** POST /coupon/redeem 켬 (끄면 404) */
        @DefaultValue("true") boolean webEnabled,
        /** CORS로 받는 출처 (쉼표) */
        @DefaultValue("https://factoryjamgames.com,https://www.factoryjamgames.com") String webOrigins) {

    public List<String> origins() {
        if (webOrigins == null || webOrigins.isBlank()) {
            return List.of();
        }
        return Arrays.stream(webOrigins.split(",")).map(String::strip).filter(s -> !s.isEmpty()).toList();
    }
}
