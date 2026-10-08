package com.fabdefense.server.ops;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Map;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.TimeUnit;
import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.json.JsonMapper;

/**
 * 슬랙 Incoming Webhook으로 글 한 줄 보내기 (구현사항 315 §3). send는 대기열에 넣고 곧바로 돌아오며 예외를 올리지 않는다.
 * 데몬 스레드 하나가 차례로 POST {"text": …}. 대기열이 차거나 분당 상한을 넘으면 버리고 경고 한 줄 (창마다 한 번).
 * 웹훅 URL은 어디에도 찍지 않는다. 재시도 없음 — 알림은 회계가 아니다 (기록은 DB·로그).
 * 결제·환불은 두 번째 웹훅(SLACK_WEBHOOK_URL_SALES)이 있으면 그리로, 없으면 기본 웹훅으로 (sendSales).
 */
public final class SlackNotifier implements AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(SlackNotifier.class);
    private static final JsonMapper JSON = JsonMapper.builder().build();
    /** 슬랙 text 안전 길이 — 넘으면 자른다 */
    static final int MAX_CHARS = 3000;
    static final long WINDOW_MS = 60_000L;

    /** 웹훅에 JSON을 보내고 HTTP 상태 코드를 돌려준다 (테스트는 가짜) */
    public interface Transport {
        int post(String json) throws IOException, InterruptedException;
    }

    /** 보낼 곳 + 글 */
    private record Msg(Transport to, String text) {
    }

    private final Transport transport;
    /** 결제·환불용. null이면 transport로 */
    private final Transport sales;
    private final BlockingQueue<Msg> queue;
    private final int perMinute;
    private final LongSupplier nowMs;
    private final Thread worker;
    private final Object rate = new Object();
    private long windowStart = Long.MIN_VALUE;
    private int acceptedInWindow;
    private boolean rateWarned;
    private long lastQueueWarnMs = Long.MIN_VALUE;
    /** 대기 중 + 보내는 중 (awaitIdle) */
    private int pending;
    private volatile boolean closed;

    /**
     * 설정으로 만든다. webhook이 비거나 http://면 꺼진 알림기 (enabled() false). webhook-sales는 있을 때만 (https:// 아니면
     * 경고하고 기본 웹훅으로)
     */
    public static SlackNotifier fromProperties(OpsSlackProperties p) {
        String url = p.webhook() == null ? "" : p.webhook().trim();
        if (url.isEmpty()) {
            return new SlackNotifier(null, p.queue(), p.perMinute(), System::currentTimeMillis);
        }
        if (!url.startsWith("https://")) {
            log.warn("운영 슬랙 알림: SLACK_WEBHOOK_URL이 https://가 아니라 끔 (평문으로 보내지 않는다)");
            return new SlackNotifier(null, p.queue(), p.perMinute(), System::currentTimeMillis);
        }
        HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofMillis(p.connectTimeoutMs())).build();
        Transport main = httpTransport(http, url, p.readTimeoutMs(), "SLACK_WEBHOOK_URL");
        String salesUrl = p.webhookSales() == null ? "" : p.webhookSales().trim();
        Transport sales = null;
        if (!salesUrl.isEmpty()) {
            if (salesUrl.startsWith("https://")) {
                sales = httpTransport(http, salesUrl, p.readTimeoutMs(), "SLACK_WEBHOOK_URL_SALES");
            } else {
                log.warn("운영 슬랙 알림: SLACK_WEBHOOK_URL_SALES가 https://가 아니라 무시 — 결제·환불도 기본 웹훅으로");
            }
        }
        return new SlackNotifier(main, sales, p.queue(), p.perMinute(), System::currentTimeMillis);
    }

    private static Transport httpTransport(HttpClient http, String url, long readTimeoutMs, String name) {
        if (!url.startsWith("https://hooks.slack.com/")) {
            log.warn("운영 슬랙 알림: {} 주소가 hooks.slack.com이 아니다 — 그대로 쓴다", name);
        }
        URI uri = URI.create(url);
        Duration read = Duration.ofMillis(readTimeoutMs);
        return json -> {
            HttpRequest req = HttpRequest.newBuilder(uri).timeout(read)
                    .header("Content-Type", "application/json; charset=utf-8")
                    .POST(HttpRequest.BodyPublishers.ofString(json, StandardCharsets.UTF_8)).build();
            return http.send(req, HttpResponse.BodyHandlers.discarding()).statusCode();
        };
    }

    /** transport가 null이면 꺼짐: send는 아무것도 하지 않는다 */
    public SlackNotifier(Transport transport, int queueSize, int perMinute, LongSupplier nowMs) {
        this(transport, null, queueSize, perMinute, nowMs);
    }

    /** sales가 null이면 결제·환불도 transport로 */
    public SlackNotifier(Transport transport, Transport sales, int queueSize, int perMinute, LongSupplier nowMs) {
        this.transport = transport;
        this.sales = transport == null ? null : sales;
        this.perMinute = perMinute;
        this.nowMs = nowMs;
        this.queue = new ArrayBlockingQueue<>(Math.max(1, queueSize));
        if (transport == null) {
            worker = null;
            return;
        }
        worker = new Thread(this::run, "ops-slack");
        worker.setDaemon(true);
        worker.start();
    }

    public boolean enabled() {
        return transport != null;
    }

    /** 결제·환불 웹훅이 따로 있다 */
    public boolean salesSeparate() {
        return sales != null;
    }

    /** 글을 보낸다 (뒤에서). 꺼져 있으면 아무것도 안 함. 어떤 경우에도 예외를 올리지 않는다 */
    public void send(String text) {
        enqueue(transport, text);
    }

    /** 결제·환불 글: 두 번째 웹훅이 있으면 그리로, 없으면 기본 웹훅으로 */
    public void sendSales(String text) {
        enqueue(sales != null ? sales : transport, text);
    }

    private void enqueue(Transport to, String text) {
        if (to == null || closed || text == null) {
            return;
        }
        try {
            String t = text.length() > MAX_CHARS ? text.substring(0, MAX_CHARS - 1) + "…" : text;
            long now = nowMs.getAsLong();
            synchronized (rate) {
                if (windowStart == Long.MIN_VALUE || now - windowStart >= WINDOW_MS) { // 뺄셈 넘침 방지
                    windowStart = now;
                    acceptedInWindow = 0;
                    rateWarned = false;
                }
                if (acceptedInWindow >= perMinute) {
                    if (!rateWarned) {
                        rateWarned = true;
                        log.warn("slack rate limit ({}/min), dropping until next window", perMinute);
                    }
                    return;
                }
                if (!queue.offer(new Msg(to, t))) {
                    if (lastQueueWarnMs == Long.MIN_VALUE || now - lastQueueWarnMs >= WINDOW_MS) {
                        lastQueueWarnMs = now;
                        log.warn("slack queue full ({}), dropped", queue.size());
                    }
                    return;
                }
                acceptedInWindow++;
                pending++;
            }
        } catch (RuntimeException ex) {
            log.warn("slack send skipped: {}", ex.toString());
        }
    }

    /** 대기 중·보내는 중인 글이 모두 끝날 때까지 (테스트·끌 때). 시간 안에 끝나면 true */
    public boolean awaitIdle(long timeoutMs) throws InterruptedException {
        long deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(timeoutMs);
        synchronized (rate) {
            while (pending > 0) {
                long left = deadline - System.nanoTime();
                if (left <= 0) {
                    return false;
                }
                rate.wait(Math.max(1, TimeUnit.NANOSECONDS.toMillis(left)));
            }
            return true;
        }
    }

    private void run() {
        while (!closed) {
            Msg m;
            try {
                m = queue.take();
            } catch (InterruptedException e) {
                return;
            }
            try {
                int status = m.to().post(JSON.writeValueAsString(Map.of("text", m.text())));
                if (status / 100 != 2) {
                    log.warn("slack post failed: HTTP {}", status);
                }
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return;
            } catch (IOException | RuntimeException ex) {
                log.warn("slack post failed: {}", ex.toString());
            } finally {
                synchronized (rate) {
                    pending--;
                    rate.notifyAll();
                }
            }
        }
    }

    /** 끌 때: 최대 2초 기다린 뒤 남은 것은 버린다 */
    @Override
    public void close() {
        if (worker == null) {
            return;
        }
        try {
            awaitIdle(2000);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        closed = true;
        worker.interrupt();
    }
}
