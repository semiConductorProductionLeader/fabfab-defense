package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.MemoryAccountStore;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 구현사항 246 §9: 구글 무효 구매 조회 — JDK HttpServer로 토큰·쪽 넘김을 흉내 낸다 (실제 네트워크 없음) */
class GoogleVoidedPollerTest {
    static final String PKG = "com.factoryjam.fabfabdefense";
    static final long DAY = 86_400_000L;
    static KeyPair keys;

    HttpServer server;
    String base;
    int status = 200;
    /** 쪽 토큰(없으면 "") → 응답 본문 */
    final Map<String, String> pages = new HashMap<>();
    final List<Map<String, String>> queries = new ArrayList<>();
    final AtomicLong now = new AtomicLong(1_790_000_000_000L);
    MemoryAccountStore store;
    Economy eco;
    GoogleVoidedPoller poller;

    @BeforeEach
    void start() throws Exception {
        if (keys == null) {
            KeyPairGenerator g = KeyPairGenerator.getInstance("RSA");
            g.initialize(2048);
            keys = g.generateKeyPair();
        }
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/token", ex -> GoogleReceiptVerifierTest.reply(ex, 200,
                "{\"access_token\":\"at\",\"expires_in\":3600}"));
        server.createContext("/androidpublisher", ex -> {
            assertEquals("/androidpublisher/v3/applications/" + PKG + "/purchases/voidedpurchases",
                    ex.getRequestURI().getRawPath());
            assertEquals("Bearer at", ex.getRequestHeaders().getFirst("Authorization"));
            Map<String, String> q = new HashMap<>();
            for (String kv : ex.getRequestURI().getRawQuery().split("&")) {
                int i = kv.indexOf('=');
                q.put(kv.substring(0, i), URLDecoder.decode(kv.substring(i + 1), StandardCharsets.UTF_8));
            }
            queries.add(q);
            String body = pages.getOrDefault(q.getOrDefault("token", ""), "{}");
            GoogleReceiptVerifierTest.reply(ex, status, status == 200 ? body : "{\"error\":{}}");
        });
        server.start();
        base = "http://127.0.0.1:" + server.getAddress().getPort();
        store = new MemoryAccountStore();
        eco = TestEcon.economy(store, now::get);
        GoogleReceiptVerifier v = new GoogleReceiptVerifier(new GoogleReceiptVerifier.Credentials(
                "svc@test.iam.gserviceaccount.com", keys.getPrivate(), "kid1", base + "/token"), PKG, base, true, 3000,
                StoreCatalog.load(Path.of("../client/data")), HttpClient.newHttpClient(), now::get);
        poller = new GoogleVoidedPoller(v::voidedPage, eco, store, now::get, 0);
    }

    @AfterEach
    void stop() {
        server.stop(0);
        poller.close();
    }

    /** 가짜 영수증으로 산 것처럼 구글 거래 키 줄을 만든다 */
    void bought(String account, String token) {
        eco.profile(account);
        var sp = store.profiles.get(account);
        assertTrue(store.putProfileWithPurchase(account, sp.rev() + 1, sp.data(), now.get(),
                GoogleReceiptVerifier.PREFIX + GoogleReceiptVerifier.sha256(token), "diamonds_s",
                "[{\"kind\":\"diamonds\",\"amount\":120}]"));
    }

    static String voided(String token, String next) {
        return "{\"voidedPurchases\":[{\"purchaseToken\":\"" + token + "\",\"orderId\":\"GPA.1\",\"voidedTimeMillis\":\"1\","
                + "\"voidedSource\":0,\"voidedReason\":1}]"
                + (next == null ? "" : ",\"tokenPagination\":{\"nextPageToken\":\"" + next + "\"}") + "}";
    }

    @Test
    void pagesThroughAndMovesCursor() {
        bought("A", "tokA");
        bought("B", "tokB");
        pages.put("", voided("tokA", "p2"));
        pages.put("p2", voided("tokB", null).replace("]", ",{\"purchaseToken\":\"unknown\"}]"));
        assertEquals(2, poller.pollNow());
        assertEquals(2, queries.size());
        assertEquals(String.valueOf(now.get() - GoogleVoidedPoller.MAX_BACK_MS), queries.get(0).get("startTime"),
                "커서 없음: 29일 전부터");
        assertEquals(String.valueOf(now.get()), queries.get(0).get("endTime"));
        assertNull(queries.get(0).get("token"));
        assertEquals("p2", queries.get(1).get("token"));
        assertEquals(now.get(), store.iapCursor(GoogleVoidedPoller.CURSOR));
        assertNotNull(store.purchase(GoogleReceiptVerifier.PREFIX + GoogleReceiptVerifier.sha256("tokA")).revokedAt());
        assertEquals("google_voided",
                store.purchase(GoogleReceiptVerifier.PREFIX + GoogleReceiptVerifier.sha256("tokB")).revokeReason());

        // 다음 번: 커서 − 하루부터, 같은 항목이 다시 와도 한 번만
        long cursor = now.get();
        now.addAndGet(3 * 3_600_000L);
        queries.clear();
        assertEquals(0, poller.pollNow());
        assertEquals(String.valueOf(cursor - DAY), queries.get(0).get("startTime"));
        assertEquals(1, store.refundCount("A"));
        assertEquals(1, store.refundCount("B"));
    }

    @Test
    void failureKeepsCursor() {
        bought("A", "tokA");
        store.setIapCursor(GoogleVoidedPoller.CURSOR, now.get() - DAY);
        pages.put("", voided("tokA", "p2")); // p2는 오류
        server.removeContext("/androidpublisher");
        server.createContext("/androidpublisher", ex -> {
            String q = ex.getRequestURI().getRawQuery();
            boolean second = q.contains("token=p2");
            GoogleReceiptVerifierTest.reply(ex, second ? 500 : 200, second ? "{}" : pages.get(""));
        });
        assertEquals(-1, poller.pollNow());
        assertEquals(now.get() - DAY, store.iapCursor(GoogleVoidedPoller.CURSOR), "중간 실패면 커서 그대로");
        // 289 §7: 실패를 운영자에게 보인다
        assertEquals(1, poller.status().get("failures"));
        assertEquals(now.get(), poller.status().get("last_error_ms"));
        assertEquals(0L, poller.status().get("last_ok_ms"));
        assertTrue(String.valueOf(poller.status().get("last_error")).contains("500"));
        assertNotNull(store.purchase(GoogleReceiptVerifier.PREFIX + GoogleReceiptVerifier.sha256("tokA")).revokedAt(),
                "읽은 쪽은 회수 (다음 번에 겹쳐도 한 번)");
    }

    @Test
    void offWithoutSourceOrInterval() {
        GoogleVoidedPoller off = new GoogleVoidedPoller(null, eco, store, now::get, 1000);
        assertFalse(off.enabled());
        assertFalse(off.scheduled());
        assertEquals(-1, off.pollNow());
        off.close();
        assertTrue(poller.enabled());
        assertFalse(poller.scheduled(), "간격 0");
    }

    @Test
    void oldCursorClampedTo29Days() {
        store.setIapCursor(GoogleVoidedPoller.CURSOR, now.get() - 90 * DAY);
        pages.put("", "{}");
        assertEquals(0, poller.pollNow());
        assertEquals(String.valueOf(now.get() - GoogleVoidedPoller.MAX_BACK_MS), queries.get(0).get("startTime"));
        assertEquals(now.get(), store.iapCursor(GoogleVoidedPoller.CURSOR));
    }

    /** 317 §5: 주기 실행은 노드 하나만 — 임대 줄을 먼저 잡은 쪽만 조회한다. pollNow(손으로)는 선점 없이 */
    @Test
    void scheduledPollTakesLease() {
        pages.put("", "{}");
        long poll = 60_000;
        assertEquals(0, poller.scheduledPoll(poll), "처음: 임대를 잡고 조회");
        assertEquals(1, queries.size());
        GoogleVoidedPoller other = new GoogleVoidedPoller(poller.source(), eco, store, now::get, 0);
        now.addAndGet(1000);
        assertEquals(-2, other.scheduledPoll(poll), "다른 노드: 임대 중이라 조회하지 않는다");
        assertEquals(1, queries.size());
        assertEquals(0, other.pollNow(), "손으로 돌리는 것은 선점 없이");
        assertEquals(2, queries.size());
        now.addAndGet(poll);
        assertEquals(0, other.scheduledPoll(poll), "임대가 끝나면 누구든");
        assertEquals(3, queries.size());
        assertEquals(-2, poller.scheduledPoll(poll));
        other.close();
    }
}
