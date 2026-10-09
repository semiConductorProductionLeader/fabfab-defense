package com.fabdefense.server.econ;

import com.fabdefense.server.game.AccountStore;
import java.io.IOException;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;

/**
 * 구글 무효 구매(환불·취소·지불 거절) 주기 조회 (구현사항 246 §9). poll-ms마다 커서 − 하루부터 지금까지를 쪽 넘겨 읽고,
 * 거래마다 Economy.revokePurchase. 끝까지 읽었을 때만 커서를 옮긴다 (겹쳐도 회수는 한 번, 246 §3).
 * poll-ms 0이거나 서비스 계정이 없으면 돌지 않는다 (pollNow는 부를 수 있다).
 */
public final class GoogleVoidedPoller implements AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(GoogleVoidedPoller.class);
    public static final String CURSOR = "google_voided_cursor";
    static final long DAY_MS = 86_400_000L;
    /** API는 30일 전까지만 준다 */
    static final long MAX_BACK_MS = 29 * DAY_MS;
    /** 한 번에 읽는 쪽 수 한도 (1000개씩, 끝없는 쪽 넘김을 막는다) */
    static final int MAX_PAGES = 100;

    /** 무효 구매 한 쪽을 주는 곳 (GoogleReceiptVerifier.voidedPage, 시험은 가짜 HTTP 서버) */
    public interface Source {
        JsonNode page(long startMs, long endMs, String pageToken) throws IOException, InterruptedException;
    }

    private final Source source;
    private final Economy economy;
    private final AccountStore store;
    private final LongSupplier nowMs;
    private final ScheduledExecutorService timer;

    public GoogleVoidedPoller(Source source, Economy economy, AccountStore store, LongSupplier nowMs, long pollMs) {
        this.source = source;
        this.economy = economy;
        this.store = store;
        this.nowMs = nowMs;
        if (pollMs <= 0 || source == null) {
            timer = null;
            return;
        }
        timer = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "google-voided");
            t.setDaemon(true);
            return t;
        });
        // 첫 조회는 시작 1분 뒤 (시작을 늦추지 않게)
        timer.scheduleWithFixedDelay(() -> {
            try {
                scheduledPoll(pollMs);
            } catch (RuntimeException ex) {
                log.error("google voided poll failed", ex); // 상태는 pollNow가 적었다
            }
        }, Math.min(pollMs, 60_000L), pollMs, TimeUnit.MILLISECONDS);
    }

    /** 노드 사이 선점 줄 이름 (iap_state, num = 임대 끝 시각). 317 §5 */
    public static final String LEASE = "google_voided_lease";

    /**
     * 주기 실행: 여러 노드 중 하나만 조회하게 `iap_state` 줄을 선점한다 (317 §5). 임대는 pollMs의 ¾ — 같은 노드의 다음 주기(pollMs 뒤)는
     * 꼭 이기고, 다른 노드는 그 사이 진다. 선점 못 하면 −2 (상태에 안 적는다). 테스트용 package-private
     */
    int scheduledPoll(long pollMs) {
        long now = nowMs.getAsLong();
        if (!store.claimLease(LEASE, now, now + pollMs * 3 / 4)) {
            log.debug("google voided poll: another node holds the lease");
            return -2;
        }
        return pollNow();
    }

    Source source() {
        return source;
    }

    public boolean enabled() {
        return source != null;
    }

    public boolean scheduled() {
        return timer != null;
    }

    // ---- 상태 (289 §7: 실패를 운영자에게 보인다) ----
    private volatile long lastOkMs;
    private volatile long lastErrorMs;
    private volatile String lastError;
    private volatile int failures;

    /** 운영자 보기 (/admin/audits): 켬·마지막 성공·실패 시각과 까닭·연속 실패 수 */
    public java.util.Map<String, Object> status() {
        java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
        m.put("enabled", enabled());
        m.put("scheduled", scheduled());
        m.put("last_ok_ms", lastOkMs);
        m.put("last_error_ms", lastErrorMs);
        m.put("last_error", lastError);
        m.put("failures", failures);
        return m;
    }

    private void failed(String why) {
        lastErrorMs = nowMs.getAsLong();
        lastError = why;
        failures++;
        // 289 §7: 실패마다 ERROR (커서는 그대로라 다음 번에 겹쳐 다시 읽는다)
        log.error("google voided poll failed ({} in a row), cursor kept: {}", failures, why);
    }

    /** 한 번 조회. 새로 회수한 수, 실패면 −1 (커서 그대로). 둘이 겹치지 않게 synchronized */
    public synchronized int pollNow() {
        if (source == null) {
            return -1;
        }
        long end = nowMs.getAsLong();
        Long cursor = store.iapCursor(CURSOR);
        long start = Math.max(cursor == null ? 0 : cursor - DAY_MS, end - MAX_BACK_MS);
        int revoked = 0;
        int seen = 0;
        Set<String> tokens = new HashSet<>();
        String page = null;
        try {
            for (int i = 0; i < MAX_PAGES; i++) {
                JsonNode n = source.page(start, end, page);
                for (JsonNode v : n.path("voidedPurchases")) {
                    String token = v.path("purchaseToken").asString("");
                    if (token.isEmpty() || !tokens.add(token)) {
                        continue;
                    }
                    seen++;
                    String key = GoogleReceiptVerifier.PREFIX + GoogleReceiptVerifier.sha256(token);
                    Economy.RefundResult r = economy.revokePurchase(key, "google_voided");
                    if (r == Economy.RefundResult.REVOKED) {
                        revoked++;
                        log.warn("google voided order {} source {} reason {} → revoked", v.path("orderId").asString(""),
                                v.path("voidedSource").asInt(-1), v.path("voidedReason").asInt(-1));
                    }
                }
                JsonNode next = n.path("tokenPagination").path("nextPageToken");
                page = next.isString() && !next.asString().isEmpty() ? next.asString() : null;
                if (page == null) {
                    store.setIapCursor(CURSOR, end);
                    lastOkMs = end;
                    failures = 0;
                    log.info("google voided poll: {} voided, {} revoked", seen, revoked);
                    return revoked;
                }
            }
            failed("more than " + MAX_PAGES + " pages");
            return revoked;
        } catch (IOException e) {
            failed(e.getMessage());
            return -1;
        } catch (RuntimeException e) {
            failed(e.toString());
            throw e;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return -1;
        }
    }

    @Override
    public void close() {
        if (timer != null) {
            timer.shutdownNow();
        }
    }
}
