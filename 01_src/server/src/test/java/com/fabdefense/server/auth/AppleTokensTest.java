package com.fabdefense.server.auth;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.MemoryAccountStore;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.crypto.ECDSAVerifier;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.net.http.HttpClient;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.ECPublicKey;
import java.security.spec.ECGenParameterSpec;
import java.time.Duration;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.RejectedExecutionException;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** 244 §4-3: 애플 토큰 교환·폐기 (가짜 애플 HTTP 서버, 테스트가 메모리에서 만든 P-256 키) */
class AppleTokensTest {
    static final long NOW = 1_800_000_000_000L;

    FakeAppleServer apple;
    KeyPair key;
    MemoryAccountStore store;
    AppleTokens tokens;

    @BeforeEach
    void setUp() throws Exception {
        apple = new FakeAppleServer();
        key = FakeAppleServer.newKey();
        store = new MemoryAccountStore();
        tokens = sync(apple.config(key));
    }

    @AfterEach
    void tearDown() {
        apple.close();
    }

    /** 일꾼 없이 바로 돈다 */
    AppleTokens sync(AppleTokens.Config cfg) {
        return new AppleTokens(cfg, null, store, HttpClient.newHttpClient(), Duration.ofSeconds(2), () -> NOW,
                Runnable::run);
    }

    void linkApple(String account, String subject) {
        assertTrue(store.createAccount(account, "h", 1));
        assertTrue(store.linkIdentity("apple", subject, account, 1));
    }

    /** client_secret: ES256, kid, iss=팀, sub=클라이언트, aud=애플, 5분, 이 키의 공개 키로 서명이 맞다 */
    void assertClientSecret(String jwt, ECPublicKey pub) throws Exception {
        SignedJWT s = SignedJWT.parse(jwt);
        assertEquals(JWSAlgorithm.ES256, s.getHeader().getAlgorithm());
        assertEquals("KEY1234567", s.getHeader().getKeyID());
        assertTrue(s.verify(new ECDSAVerifier(pub)), "공개 키로 서명 확인");
        JWTClaimsSet c = s.getJWTClaimsSet();
        assertEquals("TEAM123456", c.getIssuer());
        assertEquals("com.example.app", c.getSubject());
        assertEquals(List.of("https://appleid.apple.com"), c.getAudience(), "주소를 바꿔도 aud는 애플");
        assertEquals(NOW / 1000, c.getIssueTime().getTime() / 1000);
        assertEquals(5 * 60, (c.getExpirationTime().getTime() - c.getIssueTime().getTime()) / 1000);
    }

    @Test
    void exchangeStoresRefreshToken() throws Exception {
        linkApple("A", "a1");
        tokens.linked("a1", "code-1");
        FakeAppleServer.Req r = apple.requests.poll();
        assertNotNull(r);
        assertEquals("/auth/token", r.path());
        assertEquals("com.example.app", r.form().get("client_id"));
        assertEquals("code-1", r.form().get("code"));
        assertEquals("authorization_code", r.form().get("grant_type"));
        assertClientSecret(r.form().get("client_secret"), (ECPublicKey) key.getPublic());
        assertEquals("r-1", store.appleRefresh.get("apple/a1"));
        assertTrue(apple.requests.isEmpty(), "폐기 요청 없음");
    }

    @Test
    void otherSubjectIsNotStoredAndIsRevoked() {
        linkApple("A", "a1");
        apple.tokenSub = "someone-else";
        tokens.linked("a1", "code-1");
        assertEquals("/auth/token", apple.requests.poll().path());
        FakeAppleServer.Req rv = apple.requests.poll();
        assertEquals("/auth/revoke", rv.path(), "남의 코드로 받은 토큰은 버린다");
        assertEquals("r-1", rv.form().get("token"));
        assertNull(store.appleRefresh.get("apple/a1"));
    }

    @Test
    void appleErrorOrUnreachableStoresNothing() {
        linkApple("A", "a1");
        apple.tokenStatus = 400;
        tokens.linked("a1", "code-1");
        assertEquals(1, apple.requests.size());
        assertNull(store.appleRefresh.get("apple/a1"));
        apple.close();
        tokens.linked("a1", "code-2"); // 연결 거부: 예외 없이 로그만
        assertNull(store.appleRefresh.get("apple/a1"));
    }

    @Test
    void linkGoneDuringExchangeRevokesAtOnce() {
        // 연결 줄이 없다 (교환하는 사이 계정 삭제)
        tokens.linked("a1", "code-1");
        assertEquals("/auth/token", apple.requests.poll().path());
        FakeAppleServer.Req rv = apple.requests.poll();
        assertNotNull(rv);
        assertEquals("/auth/revoke", rv.path());
        assertEquals("r-1", rv.form().get("token"));
    }

    @Test
    void tooLongRefreshTokenIsRevoked() {
        linkApple("A", "a1");
        apple.refreshToken = "r".repeat(1025);
        tokens.linked("a1", "code-1");
        apple.requests.poll();
        assertEquals("/auth/revoke", apple.requests.poll().path());
        assertNull(store.appleRefresh.get("apple/a1"));
    }

    @Test
    void revokeSendsEachTokenWithClientSecret() throws Exception {
        tokens.revoke(List.of("r-a", "r-b"));
        for (String t : List.of("r-a", "r-b")) {
            FakeAppleServer.Req r = apple.requests.poll();
            assertEquals("/auth/revoke", r.path());
            assertEquals(t, r.form().get("token"));
            assertEquals("refresh_token", r.form().get("token_type_hint"));
            assertEquals("com.example.app", r.form().get("client_id"));
            assertClientSecret(r.form().get("client_secret"), (ECPublicKey) key.getPublic());
        }
        apple.revokeStatus = 400;
        tokens.revoke(List.of("r-c")); // 실패는 로그만
        assertEquals("r-c", apple.requests.poll().form().get("token"));
        tokens.revoke(List.of());
        assertTrue(apple.requests.isEmpty());
    }

    @Test
    void emptyCodeOrSubjectDoesNothing() {
        linkApple("A", "a1");
        tokens.linked("a1", "");
        tokens.linked("a1", null);
        tokens.linked("", "code");
        assertTrue(apple.requests.isEmpty());
    }

    @Test
    void fullQueueDropsWithoutThrowing() {
        AppleTokens t = new AppleTokens(apple.config(key), null, store, HttpClient.newHttpClient(),
                Duration.ofSeconds(2), () -> NOW, r -> {
                    throw new RejectedExecutionException("full");
                });
        t.linked("a1", "code");
        t.revoke(List.of("r"));
        assertTrue(apple.requests.isEmpty());
    }

    // ---- 설정 (244 §4-6) ----

    static AuthProperties.Apple apple(String keyId, String keyFile, String clientId, String base) {
        return new AuthProperties.Apple("TEAM123456", keyId, keyFile, clientId, base);
    }

    static Path writeP8(Path dir, KeyPair k) throws Exception {
        String b64 = Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(k.getPrivate().getEncoded());
        Path p = dir.resolve("key.p8");
        Files.writeString(p, "-----BEGIN PRIVATE KEY-----\n" + b64 + "\n-----END PRIVATE KEY-----\n");
        return p;
    }

    @Test
    void offWithoutKeyIdOrFileOrClient(@TempDir Path dir) throws Exception {
        Path p8 = writeP8(dir, key);
        AppleTokens a = AppleTokens.create(apple("", p8.toString(), "", apple.url()), List.of("com.example.app"), store);
        assertFalse(a.enabled());
        assertTrue(a.offReason().contains("key-id"), a.offReason());
        a.linked("a1", "code");
        a.revoke(List.of("r"));
        AppleTokens b = AppleTokens.create(apple("K", "", "", apple.url()), List.of("x"), store);
        assertFalse(b.enabled());
        assertTrue(b.offReason().contains("key-file"), b.offReason());
        AppleTokens c = AppleTokens.create(apple("K", p8.toString(), "", apple.url()), List.of(" "), store);
        assertFalse(c.enabled());
        assertTrue(c.offReason().contains("client-id"), c.offReason());
        AppleTokens d = AppleTokens.create(apple("K", dir.resolve("none.p8").toString(), "", apple.url()),
                List.of("com.example.app"), store);
        assertFalse(d.enabled(), "키 파일이 없으면 꺼진 채로 뜬다");
        assertTrue(d.offReason().contains("NoSuchFileException"), d.offReason());
        assertTrue(apple.requests.isEmpty());
    }

    @Test
    void readsP8AndSignsWithIt(@TempDir Path dir) throws Exception {
        Path p8 = writeP8(dir, key);
        AppleTokens a = AppleTokens.create(apple("KEY1234567", p8.toString(), "", apple.url() + "/"),
                List.of(" com.example.app", "other"), store);
        try {
            assertTrue(a.enabled(), a.offReason());
            assertTrue(a.revokeNow("r-1"), "주소 끝 / 는 떼고 부른다");
            FakeAppleServer.Req r = apple.requests.poll();
            assertEquals("com.example.app", r.form().get("client_id"), "클라이언트 id는 apple-client-ids의 첫 값");
            SignedJWT s = SignedJWT.parse(r.form().get("client_secret"));
            assertTrue(s.verify(new ECDSAVerifier((ECPublicKey) key.getPublic())));
            // 일꾼 스레드로
            linkApple("A", "a1");
            a.linked("a1", "code-9");
            assertEquals("code-9", apple.next().form().get("code"));
        } finally {
            a.close();
        }
    }

    @Test
    void refusesNonP256Key(@TempDir Path dir) throws Exception {
        KeyPairGenerator g = KeyPairGenerator.getInstance("EC");
        g.initialize(new ECGenParameterSpec("secp384r1"));
        Path p8 = writeP8(dir, g.generateKeyPair());
        AppleTokens a = AppleTokens.create(apple("K", p8.toString(), "com.x", apple.url()), List.of(), store);
        assertFalse(a.enabled());
    }
}
