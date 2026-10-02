package com.fabdefense.server.ads;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.PublicKey;
import java.security.Signature;
import java.security.spec.ECGenParameterSpec;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/** 264 §7-2: SSV 서명 확인 (만든 EC 키로 구글처럼 서명) */
class AdMobSsvTest {
    static final KeyPair KEY = keyPair();
    static final KeyPair OTHER = keyPair();
    static final String NONCE = "0123456789abcdef0123456789abcdef";

    static KeyPair keyPair() {
        try {
            KeyPairGenerator g = KeyPairGenerator.getInstance("EC");
            g.initialize(new ECGenParameterSpec("secp256r1"));
            return g.generateKeyPair();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    /** 구글 콜백 쿼리: 내용 + &signature=…&key_id=… (signature는 URL-safe Base64, 패딩 없음) */
    static String signedQuery(KeyPair k, String keyId, String content) {
        try {
            Signature s = Signature.getInstance("SHA256withECDSA");
            s.initSign(k.getPrivate());
            s.update(content.getBytes(StandardCharsets.UTF_8));
            String sig = Base64.getUrlEncoder().withoutPadding().encodeToString(s.sign());
            return content + "&signature=" + sig + "&key_id=" + keyId;
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    static String content(String adUnit, String custom, String user) {
        return "ad_network=5450213213286189855&ad_unit=" + adUnit + "&custom_data=" + custom
                + "&reward_amount=1&reward_item=Reward&timestamp=1790000000000&transaction_id=tx123&user_id=" + user;
    }

    static AdMobSsv ssv() {
        return new AdMobSsv(id -> id.equals("42") ? KEY.getPublic() : null);
    }

    @Test
    void validSignatureGivesCallback() {
        String q = signedQuery(KEY, "42", content("1749080332", "gold." + NONCE, "ABCD123456"));
        AdMobSsv.Callback c = ssv().verify(q);
        assertNotNull(c);
        assertEquals("1749080332", c.adUnit());
        assertEquals("gold." + NONCE, c.customData());
        assertEquals("ABCD123456", c.userId());
        assertEquals("tx123", c.transactionId());
    }

    @Test
    void encodedValuesAreSignedRawAndReadDecoded() {
        String q = signedQuery(KEY, "42", content("ca-app-pub-1%2F2", "gold." + NONCE, "ABCD123456"));
        AdMobSsv.Callback c = ssv().verify(q);
        assertNotNull(c, "서명은 디코딩 전 원문");
        assertEquals("ca-app-pub-1/2", c.adUnit());
    }

    @Test
    void badSignaturesAreRejected() {
        String content = content("u", "gold." + NONCE, "ABCD123456");
        assertNull(ssv().verify(signedQuery(OTHER, "42", content)), "다른 키로 서명");
        assertNull(ssv().verify(signedQuery(KEY, "7", content)), "모르는 key_id");
        String good = signedQuery(KEY, "42", content);
        assertNull(ssv().verify(good.replace("user_id=ABCD123456", "user_id=EVIL000000")), "내용을 바꿈");
        assertNull(ssv().verify(content), "서명 없음");
        assertNull(ssv().verify(null));
        assertNull(ssv().verify(content + "&signature=!!!&key_id=42"), "깨진 Base64");
        assertNull(ssv().verify("signature=abc&key_id=42"), "서명할 내용 없음");
    }

    @Test
    void keysParseAndCache() {
        String b64 = Base64.getEncoder().encodeToString(KEY.getPublic().getEncoded());
        String json = "{\"keys\":[{\"keyId\":3335741209,\"pem\":\"-----BEGIN PUBLIC KEY-----\",\"base64\":\"" + b64
                + "\"},{\"keyId\":1,\"base64\":\"bad\"}]}";
        Map<String, PublicKey> m = AdMobKeys.parse(json);
        assertEquals(KEY.getPublic(), m.get("3335741209"));
        assertEquals(1, m.size(), "읽지 못한 키는 건너뜀");
        long[] now = {1_000_000L};
        List<Long> fetches = new ArrayList<>();
        AdMobKeys keys = new AdMobKeys(() -> {
            fetches.add(now[0]);
            return json;
        }, () -> now[0]);
        assertEquals(KEY.getPublic(), keys.apply("3335741209"));
        assertEquals(KEY.getPublic(), keys.apply("3335741209"));
        assertEquals(1, fetches.size(), "24시간 둔다");
        assertNull(keys.apply("999"));
        assertEquals(1, fetches.size(), "모르는 키도 1분에 한 번까지");
        now[0] += AdMobKeys.MIN_REFETCH_MS;
        assertNull(keys.apply("999"));
        assertEquals(2, fetches.size());
        now[0] += AdMobKeys.TTL_MS;
        keys.apply("3335741209");
        assertEquals(3, fetches.size(), "24시간 지나면 다시");
    }

    @Test
    void keyFetchFailureKeepsOldKeys() {
        String b64 = Base64.getEncoder().encodeToString(KEY.getPublic().getEncoded());
        long[] now = {0};
        boolean[] fail = {false};
        AdMobKeys keys = new AdMobKeys(() -> {
            if (fail[0]) {
                throw new IllegalStateException("down");
            }
            return "{\"keys\":[{\"keyId\":5,\"base64\":\"" + b64 + "\"}]}";
        }, () -> now[0]);
        assertNotNull(keys.apply("5"));
        fail[0] = true;
        now[0] += AdMobKeys.TTL_MS;
        assertTrue(keys.apply("5") != null, "받기 실패면 있던 키");
    }
}
