package com.fabdefense.server.ads;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.security.KeyFactory;
import java.security.PublicKey;
import java.security.spec.X509EncodedKeySpec;
import java.time.Duration;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;
import java.util.function.Function;
import java.util.function.LongSupplier;
import java.util.function.Supplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 구글 AdMob SSV 공개 키 (구현사항 264 §7-2). verifier-keys.json을 받아 24시간 둔다.
 * 모르는 key_id면 다시 받되 1분에 한 번까지 (콜백 홍수로 구글을 두드리지 않게).
 */
public final class AdMobKeys implements Function<String, PublicKey> {
    private static final Logger log = LoggerFactory.getLogger(AdMobKeys.class);
    static final long TTL_MS = 24 * 3600_000L;
    static final long MIN_REFETCH_MS = 60_000L;

    private final Supplier<String> fetch;
    private final LongSupplier clock;
    private volatile Map<String, PublicKey> keys = Map.of();
    private volatile long fetchedAt = Long.MIN_VALUE / 2;
    private long triedAt = Long.MIN_VALUE / 2;

    public AdMobKeys(Supplier<String> fetch, LongSupplier clock) {
        this.fetch = fetch;
        this.clock = clock;
    }

    /** key_id의 공개 키, 없으면 null */
    @Override
    public PublicKey apply(String keyId) {
        long now = clock.getAsLong();
        Map<String, PublicKey> k = keys;
        if (now - fetchedAt >= TTL_MS || !k.containsKey(keyId)) {
            refresh(now);
            k = keys;
        }
        return k.get(keyId);
    }

    private synchronized void refresh(long now) {
        if (now - triedAt < MIN_REFETCH_MS) {
            return;
        }
        triedAt = now;
        try {
            Map<String, PublicKey> got = parse(fetch.get());
            if (!got.isEmpty()) {
                keys = got;
                fetchedAt = now;
            }
        } catch (RuntimeException e) {
            log.warn("AdMob SSV 키 받기 실패: {}", e.toString()); // 있던 키는 그대로 쓴다
        }
    }

    /** {"keys":[{"keyId":…, "pem":…, "base64":…}]} → key_id → EC 공개 키 (base64 = DER SubjectPublicKeyInfo) */
    static Map<String, PublicKey> parse(String json) {
        JsonNode root = JsonMapper.builder().build().readTree(json);
        Map<String, PublicKey> out = new HashMap<>();
        for (JsonNode k : root.path("keys")) {
            JsonNode id = k.get("keyId");
            JsonNode b64 = k.get("base64");
            if (id == null || b64 == null || !b64.isString()) {
                continue;
            }
            String keyId = id.isNumber() ? String.valueOf(id.longValue()) : id.asString();
            try {
                byte[] der = Base64.getDecoder().decode(b64.asString());
                out.put(keyId, KeyFactory.getInstance("EC").generatePublic(new X509EncodedKeySpec(der)));
            } catch (Exception e) {
                log.warn("AdMob SSV 키 {} 읽기 실패: {}", keyId, e.toString());
            }
        }
        return Map.copyOf(out);
    }

    /** HTTP로 받는 기본 */
    public static AdMobKeys http(String url, LongSupplier clock) {
        HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
        return new AdMobKeys(() -> {
            try {
                HttpResponse<String> r = client.send(HttpRequest.newBuilder(URI.create(url))
                        .timeout(Duration.ofSeconds(10)).GET().build(), HttpResponse.BodyHandlers.ofString());
                if (r.statusCode() != 200) {
                    throw new IllegalStateException("HTTP " + r.statusCode());
                }
                return r.body();
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new IllegalStateException(e);
            } catch (java.io.IOException e) {
                throw new IllegalStateException(e);
            }
        }, clock);
    }
}
