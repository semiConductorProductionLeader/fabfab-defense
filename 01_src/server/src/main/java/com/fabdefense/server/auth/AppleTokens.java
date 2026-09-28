package com.fabdefense.server.auth;

import com.fabdefense.server.game.AccountStore;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jose.jwk.Curve;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.JWTParser;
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
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.text.ParseException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.Executor;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.function.LongSupplier;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 애플 로그인 토큰 교환·폐기 (구현사항 244 §4-3).
 * 연결 때 인가 코드를 /auth/token으로 바꿔 리프레시 토큰을 연결 줄에 두고, 계정 삭제 때 /auth/revoke로 폐기한다.
 * 네트워크는 모두 전용 일꾼 스레드에서 하고 실패는 로그만 — 연결·삭제 답은 애플을 기다리지 않는다.
 * 토큰·코드·client_secret·subject는 로그에 적지 않는다.
 */
public final class AppleTokens implements AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(AppleTokens.class);
    /** 끌 때 남은 작업을 기다리는 최대 시간 */
    private static final Duration CLOSE_WAIT = Duration.ofSeconds(20);
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    /** 애플 주소이자 client_secret의 aud (주소 설정을 바꿔도 aud는 이 값) */
    public static final String APPLE_ORIGIN = "https://appleid.apple.com";
    /** client_secret 수명 (애플 최대 6개월 — 호출마다 새로 만들므로 짧게) */
    static final long SECRET_TTL_MS = 5 * 60_000L;
    static final int QUEUE = 256;
    static final Duration CONNECT_TIMEOUT = Duration.ofSeconds(5);
    static final Duration REQUEST_TIMEOUT = Duration.ofSeconds(10);

    /** 켜진 설정. baseUrl은 끝 / 없이 */
    public record Config(String teamId, String keyId, String clientId, ECPrivateKey key, String baseUrl) {
    }

    private final Config cfg;
    private final String offReason;
    private final AccountStore store;
    private final HttpClient http;
    private final Duration timeout;
    private final LongSupplier nowMs;
    private final Executor worker;

    /**
     * cfg null이면 꺼짐 (offReason). worker는 교환·폐기를 돌린다 (테스트는 Runnable::run으로 바로).
     */
    public AppleTokens(Config cfg, String offReason, AccountStore store, HttpClient http, Duration timeout,
            LongSupplier nowMs, Executor worker) {
        this.cfg = cfg;
        this.offReason = offReason;
        this.store = store;
        this.http = http;
        this.timeout = timeout;
        this.nowMs = nowMs;
        this.worker = worker;
    }

    /** 꺼진 것 (소셜 로그인 테스트·설정 없음) */
    public static AppleTokens off(String reason) {
        return new AppleTokens(null, reason, null, null, null, null, null);
    }

    /** 설정에서 (244 §4-6). 팀·키 ID·키 파일·클라이언트 id 중 하나라도 없거나 키를 못 읽으면 꺼진다. 시작 로그 한 번 */
    public static AppleTokens fromProperties(AuthProperties props, AccountStore store) {
        AuthProperties.Apple a = props.apple();
        AppleTokens t = create(a, props.appleClientIds(), store);
        if (t.enabled()) {
            log.info("애플 토큰 폐기: 켬 (client {}, key id {})", t.cfg.clientId(), t.cfg.keyId());
        } else {
            log.info("애플 토큰 폐기: 꺼짐 ({})", t.offReason);
        }
        return t;
    }

    static AppleTokens create(AuthProperties.Apple a, List<String> appleClientIds, AccountStore store) {
        if (a == null) {
            return off("설정 없음");
        }
        String clientId = blank(a.clientId()) ? firstId(appleClientIds) : a.clientId().trim();
        Map<String, String> need = new LinkedHashMap<>();
        need.put("team-id", a.teamId());
        need.put("key-id", a.keyId());
        need.put("key-file", a.keyFile());
        need.put("client-id", clientId);
        String missing = need.entrySet().stream().filter(e -> blank(e.getValue())).map(Map.Entry::getKey)
                .collect(Collectors.joining(", "));
        if (!missing.isEmpty()) {
            return off("설정 없음: " + missing);
        }
        ECPrivateKey key;
        try {
            key = readKey(Path.of(a.keyFile().trim()));
        } catch (IOException | GeneralSecurityException | IllegalArgumentException e) {
            // 파일 내용은 적지 않는다
            return off("키 파일을 읽지 못함: " + a.keyFile().trim() + " (" + e.getClass().getSimpleName() + ")");
        }
        String base = blank(a.baseUrl()) ? APPLE_ORIGIN : a.baseUrl().trim().replaceAll("/+$", "");
        HttpClient http = HttpClient.newBuilder().connectTimeout(CONNECT_TIMEOUT).build();
        ExecutorService worker = new ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS,
                new ArrayBlockingQueue<>(QUEUE), r -> {
                    Thread th = new Thread(r, "apple-tokens");
                    th.setDaemon(true);
                    return th;
                });
        return new AppleTokens(new Config(a.teamId().trim(), a.keyId().trim(), clientId, key, base), null, store,
                http, REQUEST_TIMEOUT, System::currentTimeMillis, worker);
    }

    public boolean enabled() {
        return cfg != null;
    }

    public String offReason() {
        return offReason;
    }

    /** 연결 성공 뒤 (244 §4-4): 인가 코드 교환 → 리프레시 토큰 저장. 대기열에 넣기만 한다 */
    public void linked(String subject, String authCode) {
        if (!enabled() || blank(subject) || blank(authCode)) {
            return;
        }
        submit(() -> exchangeAndStore(subject, authCode));
    }

    /** 계정 삭제 뒤 (244 §4-5): 토큰마다 폐기. 대기열에 넣기만 한다 */
    public void revoke(List<String> refreshTokens) {
        if (refreshTokens == null || refreshTokens.isEmpty()) {
            return;
        }
        if (!enabled()) {
            log.warn("apple tokens: {} token(s) not revoked — revoke is off ({})", refreshTokens.size(), offReason);
            return;
        }
        List<String> copy = List.copyOf(refreshTokens);
        submit(() -> {
            int ok = 0;
            for (String t : copy) {
                if (revokeNow(t)) {
                    ok++;
                }
            }
            log.info("apple token revoked {}/{}", ok, copy.size());
        });
    }

    private void submit(Runnable job) {
        try {
            worker.execute(() -> {
                try {
                    job.run();
                } catch (RuntimeException e) {
                    log.warn("apple tokens: job failed ({})", e.getClass().getSimpleName());
                }
            });
        } catch (RejectedExecutionException e) {
            log.warn("apple tokens queue full — job dropped");
        }
    }

    // ---- 바로 부르기 (일꾼 스레드, 테스트) ----

    /** 교환하고 연결 줄에 저장. 줄이 없으면(그사이 삭제) 받은 토큰을 곧바로 폐기. 저장했으면 true */
    boolean exchangeAndStore(String subject, String authCode) {
        JsonNode res = post("/auth/token", form("client_id", cfg.clientId(), "client_secret", clientSecret(),
                "code", authCode, "grant_type", "authorization_code"), "token");
        if (res == null) {
            return false;
        }
        String refresh = text(res, "refresh_token");
        if (refresh == null) {
            log.warn("apple token exchange: no refresh_token");
            return false;
        }
        String idToken = text(res, "id_token");
        String sub = null;
        try {
            // 애플에서 TLS로 바로 받은 값이라 서명은 다시 보지 않는다 (244 §4-3)
            sub = idToken == null ? null : JWTParser.parse(idToken).getJWTClaimsSet().getSubject();
        } catch (ParseException e) {
            sub = null;
        }
        if (!subject.equals(sub)) {
            // 다른 애플 사용자의 인가 코드: 남의 연결 줄에 쓰지 않고, 받은 토큰은 버린다(폐기)
            log.warn("apple token exchange: subject mismatch — not stored");
            revokeNow(refresh);
            return false;
        }
        if (refresh.length() > AccountStore.MAX_APPLE_REFRESH) {
            log.warn("apple token exchange: refresh_token too long ({}) — revoked", refresh.length());
            revokeNow(refresh);
            return false;
        }
        if (!store.setAppleRefresh(subject, refresh)) {
            // 교환하는 사이 계정이 지워졌다 (244 §4-2)
            log.info("apple token exchange: link gone — revoking");
            revokeNow(refresh);
            return false;
        }
        log.info("apple token stored");
        return true;
    }

    /** 리프레시 토큰 하나 폐기. 200이면 true */
    boolean revokeNow(String refreshToken) {
        return post("/auth/revoke", form("client_id", cfg.clientId(), "client_secret", clientSecret(),
                "token", refreshToken, "token_type_hint", "refresh_token"), "revoke") != null;
    }

    /** ES256 client_secret (244 §4-3) */
    String clientSecret() {
        long now = nowMs.getAsLong();
        try {
            SignedJWT jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.ES256).keyID(cfg.keyId()).build(),
                    new JWTClaimsSet.Builder()
                            .issuer(cfg.teamId())
                            .issueTime(new Date(now))
                            .expirationTime(new Date(now + SECRET_TTL_MS))
                            .audience(APPLE_ORIGIN)
                            .subject(cfg.clientId())
                            .build());
            jwt.sign(new ECDSASigner(cfg.key()));
            return jwt.serialize();
        } catch (JOSEException e) {
            throw new IllegalStateException("apple client_secret sign failed", e);
        }
    }

    /** 200이면 답 JSON (본문이 비었으면 빈 객체), 아니면 로그(상태·애플 error 값만) 뒤 null */
    private JsonNode post(String path, String body, String what) {
        HttpResponse<String> res;
        try {
            res = http.send(HttpRequest.newBuilder(URI.create(cfg.baseUrl() + path)).timeout(timeout)
                    .header("Content-Type", "application/x-www-form-urlencoded")
                    .POST(HttpRequest.BodyPublishers.ofString(body)).build(), HttpResponse.BodyHandlers.ofString());
        } catch (IOException e) {
            log.warn("apple {}: request failed ({})", what, e.getClass().getSimpleName());
            return null;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            log.warn("apple {}: interrupted", what);
            return null;
        }
        JsonNode json;
        try {
            json = res.body() == null || res.body().isBlank() ? JSON.createObjectNode() : JSON.readTree(res.body());
        } catch (RuntimeException e) {
            json = null;
        }
        if (res.statusCode() != 200) {
            String err = json == null ? null : text(json, "error");
            log.warn("apple {}: HTTP {} {}", what, res.statusCode(), err == null ? "" : safe(err));
            return null;
        }
        if (json == null) {
            log.warn("apple {}: bad JSON", what);
            return null;
        }
        return json;
    }

    private static String text(JsonNode n, String key) {
        JsonNode v = n.get(key);
        return v == null || !v.isString() || v.asString().isEmpty() ? null : v.asString();
    }

    /** 애플 error 값 (invalid_grant 같은 짧은 코드)만 적는다 */
    private static String safe(String s) {
        String cut = s.length() > 40 ? s.substring(0, 40) : s;
        return cut.replaceAll("[^A-Za-z0-9_\\-]", "?");
    }

    private static String form(String... kv) {
        List<String> parts = new ArrayList<>();
        for (int i = 0; i < kv.length; i += 2) {
            parts.add(URLEncoder.encode(kv[i], StandardCharsets.UTF_8) + "="
                    + URLEncoder.encode(kv[i + 1], StandardCharsets.UTF_8));
        }
        return String.join("&", parts);
    }

    /** 애플 Sign in with Apple 키 (.p8 = PKCS#8 PEM, P-256) */
    public static ECPrivateKey readKey(Path file) throws IOException, GeneralSecurityException {
        String pem = Files.readString(file);
        String b64 = pem.replace("-----BEGIN PRIVATE KEY-----", "").replace("-----END PRIVATE KEY-----", "")
                .replaceAll("\\s", "");
        byte[] der = Base64.getDecoder().decode(b64);
        if (!(KeyFactory.getInstance("EC").generatePrivate(new PKCS8EncodedKeySpec(der)) instanceof ECPrivateKey key)) {
            throw new GeneralSecurityException("not an EC key");
        }
        if (!Curve.P_256.equals(Curve.forECParameterSpec(key.getParams()))) {
            throw new GeneralSecurityException("not a P-256 key");
        }
        return key;
    }

    private static String firstId(List<String> ids) {
        if (ids == null) {
            return "";
        }
        return ids.stream().map(String::trim).filter(s -> !s.isEmpty()).findFirst().orElse("");
    }

    private static boolean blank(String s) {
        return s == null || s.isBlank();
    }

    /** 끌 때: 남은 폐기를 잠깐 기다린다 (재배포 직전 삭제의 폐기가 사라지지 않게, 최종 리뷰 M1) */
    @Override
    public void close() {
        if (worker instanceof ExecutorService es) {
            es.shutdown();
            try {
                if (!es.awaitTermination(CLOSE_WAIT.toMillis(), TimeUnit.MILLISECONDS)) {
                    log.warn("apple tokens: {} jobs dropped at shutdown", es.shutdownNow().size());
                }
            } catch (InterruptedException e) {
                es.shutdownNow();
                Thread.currentThread().interrupt();
            }
        }
        if (http != null) {
            http.close();
        }
    }
}
