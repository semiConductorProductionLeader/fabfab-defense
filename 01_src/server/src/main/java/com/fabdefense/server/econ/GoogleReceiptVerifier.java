package com.fabdefense.server.econ;

import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyFactory;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.PrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Duration;
import java.util.Date;
import java.util.List;
import java.util.HexFormat;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 구글 플레이 구매 확인 (구현사항 215 §6-4): Android Publisher API v3 purchases.products.get.
 * 서비스 계정 JSON 키로 JWT(RS256)를 서명해 접근 토큰을 받고 만료 1분 전까지 다시 쓴다.
 * 영수증 = "google:" + 구매 토큰. 거래 키 = "google:" + sha256(토큰) 16진.
 * 소비·인정은 기기가 지급 뒤에 한다 (215 §5-2).
 */
public final class GoogleReceiptVerifier implements ReceiptVerifier {
    private static final Logger log = LoggerFactory.getLogger(GoogleReceiptVerifier.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    public static final String PREFIX = "google:";
    static final String SCOPE = "https://www.googleapis.com/auth/androidpublisher";
    /** 구글 구매 토큰 글자 (경로에 들어가므로 좁게) */
    private static final Pattern TOKEN = Pattern.compile("[A-Za-z0-9._\\-]{1,4096}");

    /** 서비스 계정 키에서 쓰는 것 */
    public record Credentials(String clientEmail, PrivateKey privateKey, String privateKeyId, String tokenUri) {
        /** 서비스 계정 JSON 키 파일 (구글 클라우드 콘솔에서 받은 그대로) */
        public static Credentials read(Path file) throws IOException {
            JsonNode n = JSON.readTree(Files.readString(file));
            String pem = n.get("private_key").asString();
            String b64 = pem.replace("-----BEGIN PRIVATE KEY-----", "").replace("-----END PRIVATE KEY-----", "")
                    .replaceAll("\\s", "");
            try {
                PrivateKey key = KeyFactory.getInstance("RSA")
                        .generatePrivate(new PKCS8EncodedKeySpec(java.util.Base64.getDecoder().decode(b64)));
                JsonNode kid = n.get("private_key_id");
                JsonNode uri = n.get("token_uri");
                return new Credentials(n.get("client_email").asString(), key, kid == null ? null : kid.asString(),
                        uri == null ? "https://oauth2.googleapis.com/token" : uri.asString());
            } catch (java.security.GeneralSecurityException e) {
                throw new IOException("bad service account key", e);
            }
        }
    }

    private final Credentials credentials;
    private final String packageName;
    private final String apiBase;
    private final boolean allowTestPurchases;
    private final Duration timeout;
    private final StoreCatalog catalog;
    private final HttpClient http;
    private final LongSupplier nowMs;
    private String accessToken;
    private long accessUntilMs;

    public GoogleReceiptVerifier(Credentials credentials, String packageName, String apiBase, boolean allowTestPurchases,
            long timeoutMs, StoreCatalog catalog, HttpClient http, LongSupplier nowMs) {
        this.credentials = credentials;
        this.packageName = packageName;
        this.apiBase = apiBase.endsWith("/") ? apiBase.substring(0, apiBase.length() - 1) : apiBase;
        this.allowTestPurchases = allowTestPurchases;
        this.timeout = Duration.ofMillis(timeoutMs);
        this.catalog = catalog;
        this.http = http;
        this.nowMs = nowMs;
    }

    /** 키 파일 경로가 비었거나 못 읽으면 credentials 없이 (구글 결제는 VERIFY_UNAVAILABLE) */
    public static GoogleReceiptVerifier fromProperties(IapProperties p, StoreCatalog catalog) {
        Credentials c = null;
        String file = p.googleServiceAccountFile() == null ? "" : p.googleServiceAccountFile().trim();
        if (file.isEmpty()) {
            log.warn("iap.google-service-account-file 없음: 구글 결제는 확인할 수 없다 (VERIFY_UNAVAILABLE)");
        } else {
            try {
                c = Credentials.read(Path.of(file));
            } catch (IOException | RuntimeException e) {
                log.error("구글 서비스 계정 키를 읽지 못했다: {} ({})", file, e.toString());
            }
        }
        HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofMillis(p.googleTimeoutMs())).build();
        return new GoogleReceiptVerifier(c, p.googlePackage(), p.googleApiBase(), p.googleTestPurchases(),
                p.googleTimeoutMs(), catalog, http, System::currentTimeMillis);
    }

    public boolean ready() {
        return credentials != null;
    }

    @Override
    public String knownTxKey(String receipt) {
        if (!receipt.startsWith(PREFIX)) {
            return null;
        }
        String token = receipt.substring(PREFIX.length());
        return TOKEN.matcher(token).matches() ? PREFIX + sha256(token) : null;
    }

    @Override
    public Verdict verify(String product, String receipt) {
        if (!receipt.startsWith(PREFIX)) {
            return Verdict.INVALID;
        }
        String token = receipt.substring(PREFIX.length());
        List<StoreCatalog.Entry> entries = catalog.entries(product);
        if (entries.isEmpty() || !TOKEN.matcher(token).matches()) {
            return Verdict.INVALID;
        }
        if (credentials == null) {
            return Verdict.UNAVAILABLE;
        }
        // 영수증(구매 토큰)에는 스토어 상품 id가 없다: 이 게임 상품의 스토어 상품을 차례로 묻는다 (보통 하나, 215 §2-1)
        for (StoreCatalog.Entry e : entries) {
            Verdict v = verifyOne(e.storeId(), token);
            if (v != Verdict.INVALID) {
                return v;
            }
        }
        return Verdict.INVALID;
    }

    private Verdict verifyOne(String storeId, String token) {
        try {
            String bearer = accessToken();
            if (bearer == null) {
                return Verdict.UNAVAILABLE;
            }
            String url = apiBase + "/androidpublisher/v3/applications/" + enc(packageName) + "/purchases/products/"
                    + enc(storeId) + "/tokens/" + enc(token);
            HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(url)).timeout(timeout)
                    .header("Authorization", "Bearer " + bearer).GET().build(), HttpResponse.BodyHandlers.ofString());
            int s = res.statusCode();
            if (s == 200) {
                return judge(JSON.readTree(res.body()), token, storeId);
            }
            if (s == 401) {
                forgetToken();
            }
            if (s == 400 || s == 404 || s == 410) {
                log.info("google receipt invalid: HTTP {} {}", s, storeId);
                return Verdict.INVALID;
            }
            log.warn("google purchase check HTTP {}: {}", s, abbreviate(res.body()));
            return Verdict.UNAVAILABLE;
        } catch (IOException e) {
            log.warn("google purchase check failed: {}", e.toString());
            return Verdict.UNAVAILABLE;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return Verdict.UNAVAILABLE;
        } catch (RuntimeException e) {
            log.warn("google purchase check error", e);
            return Verdict.UNAVAILABLE;
        }
    }

    /**
     * 서버 쪽 결제 확인 (289 §7): 지급한 뒤 잠금 밖에서. 구글은 3일 안에 확인이 없으면 결제를 돌려준다.
     * 이미 확인·consume된 결제는 오류로 올 수 있다 — 부른 쪽은 로그만. 됐으면 true
     */
    public boolean acknowledge(String storeId, String token) {
        if (credentials == null || storeId == null || token == null) {
            return false;
        }
        try {
            String bearer = accessToken();
            if (bearer == null) {
                return false;
            }
            String url = apiBase + "/androidpublisher/v3/applications/" + enc(packageName) + "/purchases/products/"
                    + enc(storeId) + "/tokens/" + enc(token) + ":acknowledge";
            HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(url)).timeout(timeout)
                    .header("Authorization", "Bearer " + bearer).header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString("{}")).build(), HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() == 401) {
                forgetToken();
            }
            if (res.statusCode() / 100 == 2) {
                return true;
            }
            log.info("google acknowledge {} HTTP {}: {}", storeId, res.statusCode(), abbreviate(res.body()));
            return false;
        } catch (IOException e) {
            log.warn("google acknowledge {} failed: {}", storeId, e.toString());
            return false;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return false;
        }
    }

    /** 무효 구매 한 쪽 (246 §9): 성공한 응답 JSON. 키 없음·토큰 못 받음·HTTP 오류는 IOException */
    public JsonNode voidedPage(long startMs, long endMs, String pageToken) throws IOException, InterruptedException {
        if (credentials == null) {
            throw new IOException("no service account");
        }
        String bearer = accessToken();
        if (bearer == null) {
            throw new IOException("no access token");
        }
        String url = apiBase + "/androidpublisher/v3/applications/" + enc(packageName)
                + "/purchases/voidedpurchases?startTime=" + startMs + "&endTime=" + endMs + "&maxResults=1000"
                + (pageToken == null ? "" : "&token=" + enc(pageToken));
        HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(url)).timeout(timeout)
                .header("Authorization", "Bearer " + bearer).GET().build(), HttpResponse.BodyHandlers.ofString());
        if (res.statusCode() == 401) {
            forgetToken();
        }
        if (res.statusCode() != 200) {
            throw new IOException("voided purchases HTTP " + res.statusCode() + ": " + abbreviate(res.body()));
        }
        return JSON.readTree(res.body());
    }

    /** ProductPurchase 응답 판정 */
    private Verdict judge(JsonNode p, String token, String storeId) {
        // 상품은 주소가 정하지만, 응답에 다른 상품·여러 개가 오면 받지 않는다 (최종 리뷰 M1 — 여러 개 사도 한 번만 주게 되므로)
        JsonNode pid = p.get("productId");
        if (pid != null && pid.isString() && !pid.asString().equals(storeId)) {
            log.info("google receipt invalid: productId {}", pid.asString());
            return Verdict.INVALID;
        }
        if (intField(p, "quantity", 1) > 1) {
            log.info("google receipt invalid: quantity {}", intField(p, "quantity", 1));
            return Verdict.INVALID;
        }
        int state = intField(p, "purchaseState", -1);
        if (state != 0) {
            log.info("google receipt invalid: purchaseState {}", state); // 1 취소, 2 대기
            return Verdict.INVALID;
        }
        if (intField(p, "consumptionState", 0) != 0) {
            log.info("google receipt invalid: already consumed");
            return Verdict.INVALID;
        }
        int type = p.has("purchaseType") ? intField(p, "purchaseType", -1) : -1;
        if (type == 0 && !allowTestPurchases) {
            log.info("google receipt invalid: test purchase refused");
            return Verdict.INVALID;
        }
        // 289 §5: 0 라이선스 테스터, 1 프로모 코드, 없음 = 일반. §7: 확인 여부(acknowledgementState 1)
        String env = type == 0 ? "google_test" : type == 1 ? "google_promo" : "google";
        return new Verdict(Status.OK, PREFIX + sha256(token), env, storeId, token,
                intField(p, "acknowledgementState", 0) == 1);
    }

    private static int intField(JsonNode p, String key, int missing) {
        JsonNode v = p.get(key);
        return v == null || !v.isNumber() ? missing : v.intValue();
    }

    private synchronized void forgetToken() {
        accessToken = null;
        accessUntilMs = 0;
    }

    /** 캐시된 접근 토큰 (만료 60초 전까지). 못 받으면 null */
    private synchronized String accessToken() throws IOException, InterruptedException {
        long now = nowMs.getAsLong();
        if (accessToken != null && now < accessUntilMs) {
            return accessToken;
        }
        String assertion;
        try {
            JWSHeader.Builder h = new JWSHeader.Builder(JWSAlgorithm.RS256);
            if (credentials.privateKeyId() != null) {
                h.keyID(credentials.privateKeyId());
            }
            SignedJWT jwt = new SignedJWT(h.build(), new JWTClaimsSet.Builder()
                    .issuer(credentials.clientEmail())
                    .audience(credentials.tokenUri())
                    .claim("scope", SCOPE)
                    .issueTime(new Date(now))
                    .expirationTime(new Date(now + 3600_000L))
                    .build());
            jwt.sign(new RSASSASigner(credentials.privateKey()));
            assertion = jwt.serialize();
        } catch (com.nimbusds.jose.JOSEException e) {
            throw new IOException("jwt sign", e);
        }
        String body = "grant_type=" + enc("urn:ietf:params:oauth:grant-type:jwt-bearer") + "&assertion=" + enc(assertion);
        HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(credentials.tokenUri())).timeout(timeout)
                .header("Content-Type", "application/x-www-form-urlencoded")
                .POST(HttpRequest.BodyPublishers.ofString(body)).build(), HttpResponse.BodyHandlers.ofString());
        if (res.statusCode() != 200) {
            log.warn("google token HTTP {}: {}", res.statusCode(), abbreviate(res.body()));
            return null;
        }
        JsonNode n = JSON.readTree(res.body());
        JsonNode t = n.get("access_token");
        if (t == null || !t.isString()) {
            log.warn("google token: no access_token");
            return null;
        }
        long ttl = n.has("expires_in") ? n.get("expires_in").asLong() : 3600;
        accessToken = t.asString();
        accessUntilMs = now + Math.max(0, ttl - 60) * 1000L;
        return accessToken;
    }

    private static String enc(String s) {
        return URLEncoder.encode(s, StandardCharsets.UTF_8);
    }

    private static String abbreviate(String s) {
        return s == null ? "" : s.length() > 300 ? s.substring(0, 300) + "…" : s;
    }

    public static String sha256(String s) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
