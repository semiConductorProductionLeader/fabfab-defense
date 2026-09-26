package com.fabdefense.server.auth;

import static org.junit.jupiter.api.Assertions.*;

import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.MACSigner;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jose.jwk.JWKSet;
import com.nimbusds.jose.jwk.RSAKey;
import com.nimbusds.jose.jwk.gen.RSAKeyGenerator;
import com.nimbusds.jose.jwk.source.ImmutableJWKSet;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.util.Date;
import java.util.Map;
import java.util.Set;
import java.util.function.Consumer;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/** 181 §2: ID 토큰 검사. 테스트가 만든 RSA 키·JWKS로 서명한다 */
class OidcVerifierTest {
    static RSAKey key;
    static RSAKey otherKey;

    @BeforeAll
    static void keys() throws Exception {
        key = new RSAKeyGenerator(2048).keyID("k1").generate();
        otherKey = new RSAKeyGenerator(2048).keyID("k1").generate();
    }

    static OidcVerifier verifier(boolean fake) {
        var google = new OidcVerifier.Provider(Set.of("https://accounts.google.com", "accounts.google.com"),
                Set.of("web-client"), new ImmutableJWKSet<>(new JWKSet(key.toPublicJWK())));
        return new OidcVerifier(Map.of("google", google), fake);
    }

    static JWTClaimsSet.Builder claims() {
        long now = System.currentTimeMillis();
        return new JWTClaimsSet.Builder().issuer("https://accounts.google.com").audience("web-client")
                .subject("sub-1").claim("nonce", "n1").issueTime(new Date(now)).expirationTime(new Date(now + 600_000));
    }

    static String sign(RSAKey k, Consumer<JWTClaimsSet.Builder> edit) throws Exception {
        JWTClaimsSet.Builder b = claims();
        edit.accept(b);
        SignedJWT jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.RS256).keyID("k1").build(), b.build());
        jwt.sign(new RSASSASigner(k));
        return jwt.serialize();
    }

    static String code(OidcVerifier v, String provider, String token) {
        return assertThrows(AuthFailure.class, () -> v.verify(provider, token)).code();
    }

    @Test
    void acceptsGoodToken() throws Exception {
        var r = verifier(false).verify("google", sign(key, b -> { }));
        assertEquals(new IdTokenVerifier.Verified("google", "sub-1", "n1"), r);
        var r2 = verifier(false).verify("google", sign(key, b -> b.issuer("accounts.google.com")));
        assertEquals("sub-1", r2.subject(), "구글의 짧은 iss도 받는다");
    }

    @Test
    void rejectsWrongSignatureIssuerAudienceAndExpiry() throws Exception {
        OidcVerifier v = verifier(false);
        assertEquals("BAD_TOKEN", code(v, "google", sign(otherKey, b -> { })), "다른 키로 서명");
        assertEquals("BAD_TOKEN", code(v, "google", sign(key, b -> b.issuer("https://evil.example"))));
        assertEquals("BAD_TOKEN", code(v, "google", sign(key, b -> b.audience("other-app"))));
        long now = System.currentTimeMillis();
        assertEquals("BAD_TOKEN", code(v, "google", sign(key, b -> b.expirationTime(new Date(now - 300_000)))));
        assertEquals("BAD_TOKEN", code(v, "google", sign(key, b -> b.subject(null))));
        assertEquals("BAD_TOKEN", code(v, "google", sign(key, b -> b.subject("x".repeat(256)))));
        assertEquals("BAD_TOKEN", code(v, "google", "not-a-jwt"));
    }

    @Test
    void rejectsHmacToken() throws Exception {
        SignedJWT jwt = new SignedJWT(new JWSHeader(JWSAlgorithm.HS256), claims().build());
        jwt.sign(new MACSigner(new byte[32]));
        assertEquals("BAD_TOKEN", code(verifier(false), "google", jwt.serialize()));
    }

    @Test
    void providerWithoutClientIdIsOff() throws Exception {
        assertEquals("PROVIDER_OFF", code(verifier(false), "apple", sign(key, b -> { })));
    }

    @Test
    void fakeTokensOnlyWhenEnabled() throws Exception {
        assertEquals(new IdTokenVerifier.Verified("apple", "dev", "n9"), verifier(true).verify("apple", "fake:dev:n9"));
        assertEquals("BAD_TOKEN", code(verifier(true), "google", "fake::n9"), "빈 sub");
        assertEquals("BAD_TOKEN", code(verifier(false), "google", "fake:dev:n9"));
        assertEquals("PROVIDER_OFF", code(verifier(false), "apple", "fake:dev:n9"));
    }

    /** 최종 리뷰 I1: 실제 클라이언트 id가 있는 제공자는 가짜 토큰을 받지 않는다 (진짜 외부 계정을 가짜 sub로 가로채지 못하게) */
    @Test
    void fakeTokensRefusedForConfiguredProvider() throws Exception {
        assertEquals("BAD_TOKEN", code(verifier(true), "google", "fake:real-google-sub:n9"));
        assertEquals("apple", verifier(true).verify("apple", "fake:dev:n9").provider(), "설정 없는 제공자는 개발용으로 받는다");
    }
}
