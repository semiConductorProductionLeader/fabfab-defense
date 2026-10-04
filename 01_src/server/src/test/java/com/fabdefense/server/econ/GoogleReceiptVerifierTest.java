package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.nimbusds.jose.crypto.RSASSAVerifier;
import com.nimbusds.jwt.SignedJWT;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.RSAPublicKey;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** 구글 Publisher API 확인 (215 §6-4): JDK HttpServer로 토큰·구매 조회를 흉내 낸다 */
class GoogleReceiptVerifierTest {
    static final String PKG = "com.factoryjam.fabfabdefense";
    static final StoreCatalog CATALOG = StoreCatalog.load(Path.of("../client/data"));
    static KeyPair keys;

    HttpServer server;
    String base;
    int purchaseStatus = 200;
    /** 주소에 이것이 들어 있으면 404 (스토어 상품 여럿 시험) */
    String notFoundIn;
    String purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0}";
    int tokenStatus = 200;
    final AtomicInteger tokenCalls = new AtomicInteger();
    final List<String> paths = new ArrayList<>();
    final List<String> auths = new ArrayList<>();
    String lastAssertion;
    final AtomicLong now = new AtomicLong(1_000_000L);

    @BeforeEach
    void start() throws Exception {
        if (keys == null) {
            KeyPairGenerator g = KeyPairGenerator.getInstance("RSA");
            g.initialize(2048);
            keys = g.generateKeyPair();
        }
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/token", ex -> {
            tokenCalls.incrementAndGet();
            String body = new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            for (String kv : body.split("&")) {
                if (kv.startsWith("assertion=")) {
                    lastAssertion = URLDecoder.decode(kv.substring(10), StandardCharsets.UTF_8);
                }
            }
            reply(ex, tokenStatus, "{\"access_token\":\"at" + tokenCalls.get() + "\",\"expires_in\":3600}");
        });
        server.createContext("/androidpublisher", ex -> {
            paths.add(ex.getRequestURI().getRawPath());
            auths.add(ex.getRequestHeaders().getFirst("Authorization"));
            String path = ex.getRequestURI().getRawPath();
            boolean missing = notFoundIn != null && path.contains(notFoundIn);
            reply(ex, missing ? 404 : purchaseStatus, missing ? "{}" : purchaseBody);
        });
        server.start();
        base = "http://127.0.0.1:" + server.getAddress().getPort();
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    static void reply(com.sun.net.httpserver.HttpExchange ex, int status, String body) throws IOException {
        byte[] b = body.getBytes(StandardCharsets.UTF_8);
        ex.getResponseHeaders().add("Content-Type", "application/json");
        ex.sendResponseHeaders(status, b.length);
        ex.getResponseBody().write(b);
        ex.close();
    }

    GoogleReceiptVerifier verifier(boolean allowTest) {
        GoogleReceiptVerifier.Credentials c = new GoogleReceiptVerifier.Credentials("svc@test.iam.gserviceaccount.com",
                keys.getPrivate(), "kid1", base + "/token");
        return new GoogleReceiptVerifier(c, PKG, base + "/", allowTest, 3000, CATALOG, HttpClient.newHttpClient(),
                now::get);
    }

    /** 215 §2-1: 토큰에는 상품 id가 없어 이 게임 상품의 스토어 상품을 차례로 묻는다 */
    @Test
    void severalStoreIdsTriedInOrder() {
        StoreCatalog c = new StoreCatalog(PKG, List.of(new StoreCatalog.Entry("pass_premium", PKG + ".pass_premium2", "consumable"),
                new StoreCatalog.Entry("pass_premium", PKG + ".pass_premium", "consumable")));
        GoogleReceiptVerifier.Credentials cr = new GoogleReceiptVerifier.Credentials("svc@test.iam.gserviceaccount.com",
                keys.getPrivate(), "kid1", base + "/token");
        GoogleReceiptVerifier v = new GoogleReceiptVerifier(cr, PKG, base + "/", true, 3000, c, HttpClient.newHttpClient(),
                now::get);
        notFoundIn = "pass_premium2/";
        assertEquals(ReceiptVerifier.Status.OK, v.verify("pass_premium", "google:t").status());
        assertEquals(2, paths.size());
        assertTrue(paths.get(1).contains("/products/" + PKG + ".pass_premium/"));
        notFoundIn = "pass_premium";
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("pass_premium", "google:t"));
    }

    @Test
    void validPurchase() throws Exception {
        GoogleReceiptVerifier v = verifier(true);
        ReceiptVerifier.Verdict r = v.verify("diamonds_s", "google:tok-123.abc_DEF");
        assertEquals(ReceiptVerifier.Status.OK, r.status());
        assertEquals("google:" + GoogleReceiptVerifier.sha256("tok-123.abc_DEF"), r.txKey());
        assertEquals("/androidpublisher/v3/applications/" + PKG
                + "/purchases/products/com.factoryjam.fabfabdefense.diamonds_s/tokens/tok-123.abc_DEF", paths.get(0));
        assertEquals("Bearer at1", auths.get(0));
        // 서비스 계정 JWT: RS256, 발급자·대상·범위
        SignedJWT jwt = SignedJWT.parse(lastAssertion);
        assertTrue(jwt.verify(new RSASSAVerifier((RSAPublicKey) keys.getPublic())));
        assertEquals("svc@test.iam.gserviceaccount.com", jwt.getJWTClaimsSet().getIssuer());
        assertEquals(List.of(base + "/token"), jwt.getJWTClaimsSet().getAudience());
        assertEquals(GoogleReceiptVerifier.SCOPE, jwt.getJWTClaimsSet().getStringClaim("scope"));
    }

    @Test
    void accessTokenCachedUntilNearExpiry() {
        GoogleReceiptVerifier v = verifier(true);
        v.verify("diamonds_s", "google:a");
        v.verify("diamonds_m", "google:b");
        assertEquals(1, tokenCalls.get());
        now.addAndGet(3_541_000L); // 만료 60초 전 지남
        v.verify("diamonds_s", "google:c");
        assertEquals(2, tokenCalls.get());
        // 401이면 토큰을 버리고 다음에 새로 받는다
        purchaseStatus = 401;
        assertEquals(ReceiptVerifier.Verdict.UNAVAILABLE, v.verify("diamonds_s", "google:d"));
        purchaseStatus = 200;
        v.verify("diamonds_s", "google:e");
        assertEquals(3, tokenCalls.get());
    }

    @Test
    void purchaseStatesJudged() {
        GoogleReceiptVerifier v = verifier(true);
        purchaseBody = "{\"purchaseState\":1,\"consumptionState\":0}"; // 취소
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"));
        purchaseBody = "{\"purchaseState\":2,\"consumptionState\":0}"; // 대기
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"));
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":1}"; // 이미 소비
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"));
        purchaseBody = "{}";
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"));
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"purchaseType\":0}"; // 테스트 구매
        assertEquals(ReceiptVerifier.Status.OK, v.verify("diamonds_s", "google:t").status());
        assertEquals(ReceiptVerifier.Verdict.INVALID, verifier(false).verify("diamonds_s", "google:t"));
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"purchaseType\":1}"; // 프로모션
        assertEquals(ReceiptVerifier.Status.OK, verifier(false).verify("diamonds_s", "google:t").status());
        // 최종 리뷰 M1: 응답의 상품이 다르거나 여러 개면 받지 않는다
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"productId\":\"com.factoryjam.fabfabdefense.diamonds_xxl\"}";
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"));
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"productId\":\"com.factoryjam.fabfabdefense.diamonds_s\",\"quantity\":1}";
        assertEquals(ReceiptVerifier.Status.OK, v.verify("diamonds_s", "google:t").status());
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"quantity\":2}";
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"));
    }

    @Test
    void httpErrorsMapped() {
        GoogleReceiptVerifier v = verifier(true);
        for (int s : new int[] {400, 404, 410}) {
            purchaseStatus = s;
            assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:t"), "HTTP " + s);
        }
        for (int s : new int[] {403, 429, 500, 503}) {
            purchaseStatus = s;
            assertEquals(ReceiptVerifier.Verdict.UNAVAILABLE, v.verify("diamonds_s", "google:t"), "HTTP " + s);
        }
    }

    @Test
    void tokenFailureOrNetworkDownUnavailable() {
        tokenStatus = 400;
        assertEquals(ReceiptVerifier.Verdict.UNAVAILABLE, verifier(true).verify("diamonds_s", "google:t"));
        tokenStatus = 200;
        GoogleReceiptVerifier v = verifier(true);
        server.stop(0);
        assertEquals(ReceiptVerifier.Verdict.UNAVAILABLE, v.verify("diamonds_s", "google:t"));
    }

    @Test
    void badInputInvalidWithoutNetwork() {
        GoogleReceiptVerifier v = verifier(true);
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:a/b"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "google:a b"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("diamonds_s", "apple:x"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("nope", "google:t"));
        assertEquals(0, tokenCalls.get());
        assertTrue(paths.isEmpty());
    }

    @Test
    void noCredentialsUnavailable(@TempDir Path dir) throws Exception {
        IapProperties p = IapProperties.defaults();
        GoogleReceiptVerifier none = GoogleReceiptVerifier.fromProperties(p, CATALOG);
        assertFalse(none.ready());
        assertEquals(ReceiptVerifier.Verdict.UNAVAILABLE, none.verify("diamonds_s", "google:t"));
        // 서비스 계정 JSON 키 읽기
        String pem = "-----BEGIN PRIVATE KEY-----\n"
                + Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(keys.getPrivate().getEncoded())
                + "\n-----END PRIVATE KEY-----\n";
        Path f = dir.resolve("sa.json");
        Files.writeString(f, "{\"type\":\"service_account\",\"client_email\":\"svc@x\",\"private_key_id\":\"k\","
                + "\"private_key\":" + tools.jackson.databind.json.JsonMapper.builder().build().writeValueAsString(pem)
                + ",\"token_uri\":\"" + base + "/token\"}");
        GoogleReceiptVerifier.Credentials c = GoogleReceiptVerifier.Credentials.read(f);
        assertEquals("svc@x", c.clientEmail());
        assertEquals(base + "/token", c.tokenUri());
        assertNotNull(c.privateKey());
    }

    /** 289 §5·§7: 결제 환경(일반·테스터·프로모)과 확인 여부, 서버 확인(acknowledge) 주소 */
    @Test
    void envAndAcknowledge() {
        GoogleReceiptVerifier v = verifier(true);
        ReceiptVerifier.Verdict r = v.verify("diamonds_s", "google:tok1");
        assertEquals("google", r.env());
        assertEquals(PKG + ".diamonds_s", r.storeId());
        assertEquals("tok1", r.token());
        assertFalse(r.acknowledged());
        assertFalse(r.sandbox());
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"purchaseType\":0,\"acknowledgementState\":1}";
        r = v.verify("diamonds_s", "google:tok2");
        assertEquals("google_test", r.env());
        assertTrue(r.sandbox());
        assertTrue(r.acknowledged());
        purchaseBody = "{\"purchaseState\":0,\"consumptionState\":0,\"purchaseType\":1}";
        assertEquals("google_promo", v.verify("diamonds_s", "google:tok3").env());
        assertTrue(v.acknowledge(PKG + ".diamonds_s", "tok1"));
        assertEquals("/androidpublisher/v3/applications/" + PKG
                + "/purchases/products/com.factoryjam.fabfabdefense.diamonds_s/tokens/tok1:acknowledge",
                paths.get(paths.size() - 1));
        purchaseStatus = 400; // 이미 consume됨 등
        assertFalse(v.acknowledge(PKG + ".diamonds_s", "tok1"));
        GoogleReceiptVerifier off = new GoogleReceiptVerifier(null, PKG, base + "/", true, 3000, CATALOG,
                HttpClient.newHttpClient(), now::get);
        assertFalse(off.acknowledge(PKG + ".diamonds_s", "tok1"), "서비스 계정 없음");
    }
}
