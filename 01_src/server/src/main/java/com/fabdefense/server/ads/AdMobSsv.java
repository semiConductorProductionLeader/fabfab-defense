package com.fabdefense.server.ads;

import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.PublicKey;
import java.security.Signature;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;
import java.util.function.Function;

/**
 * AdMob 서버 측 확인 콜백의 서명 확인 (구현사항 264 §7-2).
 * 서명할 내용 = 받은 쿼리 문자열의 "&signature=" 앞까지 (디코딩하지 않은 그대로). signature는 URL-safe Base64 DER ECDSA,
 * key_id로 고른 공개 키로 SHA256withECDSA.
 */
public final class AdMobSsv {
    /** 서명이 맞은 콜백. 값은 URL 디코딩한 것 */
    public record Callback(String adUnit, String customData, String userId, String transactionId,
            Map<String, String> params) {
    }

    private final Function<String, PublicKey> keys;

    public AdMobSsv(Function<String, PublicKey> keys) {
        this.keys = keys;
    }

    /** 서명이 맞으면 콜백, 아니면 (없음·형식·키 없음·틀림) null */
    public Callback verify(String rawQuery) {
        if (rawQuery == null) {
            return null;
        }
        int at = rawQuery.indexOf("&signature=");
        if (at <= 0) {
            return null;
        }
        Map<String, String> p = params(rawQuery);
        String sig = p.get("signature");
        String keyId = p.get("key_id");
        if (sig == null || keyId == null || sig.isEmpty()) {
            return null;
        }
        PublicKey key = keys.apply(keyId);
        if (key == null) {
            return null;
        }
        try {
            Signature s = Signature.getInstance("SHA256withECDSA");
            s.initVerify(key);
            s.update(rawQuery.substring(0, at).getBytes(StandardCharsets.UTF_8));
            if (!s.verify(Base64.getUrlDecoder().decode(sig))) {
                return null;
            }
        } catch (Exception e) {
            return null; // 잘못된 Base64·DER 등
        }
        return new Callback(p.getOrDefault("ad_unit", ""), p.getOrDefault("custom_data", ""),
                p.getOrDefault("user_id", ""), p.getOrDefault("transaction_id", ""), Map.copyOf(p));
    }

    static Map<String, String> params(String q) {
        Map<String, String> out = new HashMap<>();
        for (String part : q.split("&")) {
            int eq = part.indexOf('=');
            String k = eq < 0 ? part : part.substring(0, eq);
            String v = eq < 0 ? "" : part.substring(eq + 1);
            try {
                out.putIfAbsent(URLDecoder.decode(k, StandardCharsets.UTF_8), URLDecoder.decode(v, StandardCharsets.UTF_8));
            } catch (IllegalArgumentException e) {
                // 깨진 %인코딩: 그 자리는 버린다 (서명 확인은 원문으로)
            }
        }
        return out;
    }
}
