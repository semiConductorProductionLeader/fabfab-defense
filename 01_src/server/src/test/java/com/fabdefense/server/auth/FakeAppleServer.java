package com.fabdefense.server.auth;

import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.PlainJWT;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.ECGenParameterSpec;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;

/** 테스트용 애플 /auth/token·/auth/revoke (244 §6). 루프백 빈 포트. 받은 요청을 차례로 쌓는다 */
public final class FakeAppleServer implements AutoCloseable {
    /** 받은 요청: 경로와 폼 값 */
    public record Req(String path, Map<String, String> form) {
    }

    public final BlockingQueue<Req> requests = new LinkedBlockingQueue<>();
    /** /auth/token 답의 id_token sub */
    public volatile String tokenSub = "a1";
    public volatile String refreshToken = "r-1";
    public volatile int tokenStatus = 200;
    public volatile int revokeStatus = 200;
    /** 있으면 답하기 전에 기다린다 (애플이 멈춤) */
    public volatile CountDownLatch hang;
    private final HttpServer server;

    public FakeAppleServer() throws IOException {
        server = HttpServer.create(new InetSocketAddress(InetAddress.getLoopbackAddress(), 0), 0);
        server.createContext("/auth/token", ex -> handle(ex, true));
        server.createContext("/auth/revoke", ex -> handle(ex, false));
        server.setExecutor(java.util.concurrent.Executors.newCachedThreadPool(r -> {
            Thread t = new Thread(r, "fake-apple");
            t.setDaemon(true);
            return t;
        }));
        server.start();
    }

    public String url() {
        return "http://127.0.0.1:" + server.getAddress().getPort();
    }

    /** 다음 요청 (5초 안에 없으면 null) */
    public Req next() throws InterruptedException {
        return requests.poll(5, TimeUnit.SECONDS);
    }

    private void handle(HttpExchange ex, boolean token) throws IOException {
        Map<String, String> form = new HashMap<>();
        String body = new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
        for (String kv : body.split("&")) {
            int i = kv.indexOf('=');
            if (i > 0) {
                form.put(URLDecoder.decode(kv.substring(0, i), StandardCharsets.UTF_8),
                        URLDecoder.decode(kv.substring(i + 1), StandardCharsets.UTF_8));
            }
        }
        CountDownLatch h = hang;
        if (h != null) {
            try {
                h.await(10, TimeUnit.SECONDS);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
        requests.add(new Req(ex.getRequestURI().getPath(), form));
        int status;
        String res;
        if (token) {
            status = tokenStatus;
            res = status == 200
                    ? "{\"access_token\":\"acc\",\"token_type\":\"Bearer\",\"expires_in\":3600,\"refresh_token\":\""
                            + refreshToken + "\",\"id_token\":\""
                            + new PlainJWT(new JWTClaimsSet.Builder().issuer(AppleTokens.APPLE_ORIGIN)
                                    .subject(tokenSub).build()).serialize() + "\"}"
                    : "{\"error\":\"invalid_grant\"}";
        } else {
            status = revokeStatus;
            res = status == 200 ? "" : "{\"error\":\"invalid_client\"}";
        }
        byte[] out = res.getBytes(StandardCharsets.UTF_8);
        ex.getResponseHeaders().add("Content-Type", "application/json");
        ex.sendResponseHeaders(status, out.length == 0 ? -1 : out.length);
        if (out.length > 0) {
            ex.getResponseBody().write(out);
        }
        ex.close();
    }

    @Override
    public void close() {
        CountDownLatch h = hang;
        if (h != null) {
            h.countDown();
        }
        server.stop(0);
    }

    /** 테스트가 메모리에서 만드는 P-256 키 (애플 .p8과 같은 곡선) */
    public static KeyPair newKey() {
        try {
            KeyPairGenerator g = KeyPairGenerator.getInstance("EC");
            g.initialize(new ECGenParameterSpec("secp256r1"));
            return g.generateKeyPair();
        } catch (java.security.GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /** 이 서버를 보는 켜진 AppleTokens */
    public AppleTokens.Config config(KeyPair key) {
        return new AppleTokens.Config("TEAM123456", "KEY1234567", "com.example.app", (ECPrivateKey) key.getPrivate(),
                url());
    }
}
