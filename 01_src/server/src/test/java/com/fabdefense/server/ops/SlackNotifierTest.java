package com.fabdefense.server.ops;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;

/** 315 §3: 가짜 전송으로 JSON·대기열·분당 상한·실패 삼킴·꺼짐 */
class SlackNotifierTest {
    static final JsonMapper JSON = JsonMapper.builder().build();
    long now = 1_790_000_000_000L;
    final List<String> posted = new CopyOnWriteArrayList<>();

    SlackNotifier notifier(int queue, int perMinute, SlackNotifier.Transport t) {
        return new SlackNotifier(t, queue, perMinute, () -> now);
    }

    SlackNotifier.Transport ok() {
        return json -> {
            posted.add(json);
            return 200;
        };
    }

    @Test
    void postsTextAsJson() throws Exception {
        try (SlackNotifier n = notifier(10, 20, ok())) {
            assertTrue(n.enabled());
            n.send("💳 결제 \"a\" \\ 줄\n둘");
            assertTrue(n.awaitIdle(5000));
            assertEquals(1, posted.size());
            assertEquals("💳 결제 \"a\" \\ 줄\n둘", JSON.readTree(posted.get(0)).get("text").asString());
            assertEquals(1, JSON.readTree(posted.get(0)).size(), "text만");
        }
    }

    @Test
    void disabledWhenNoWebhook() throws Exception {
        OpsSlackProperties empty = OpsSlackProperties.defaults();
        try (SlackNotifier n = SlackNotifier.fromProperties(empty)) {
            assertFalse(n.enabled());
            n.send("아무것도"); // 예외 없음
            assertTrue(n.awaitIdle(10));
        }
        OpsSlackProperties http = new OpsSlackProperties("http://hooks.slack.com/services/x", "", 9, "Asia/Seoul", 100,
                20, 5000, 10000);
        assertTrue(http.enabled(), "설정으로는 켜졌지만");
        try (SlackNotifier n = SlackNotifier.fromProperties(http)) {
            assertFalse(n.enabled(), "평문 http://는 거절");
        }
        OpsSlackProperties https = new OpsSlackProperties(" https://hooks.slack.com/services/T/B/x ", "", 9, "Asia/Seoul",
                100, 20, 5000, 10000);
        try (SlackNotifier n = SlackNotifier.fromProperties(https)) {
            assertTrue(n.enabled());
            assertFalse(n.salesSeparate());
        }
        OpsSlackProperties both = new OpsSlackProperties("https://hooks.slack.com/services/T/B/x",
                "https://hooks.slack.com/services/T/B/y", 9, "Asia/Seoul", 100, 20, 5000, 10000);
        try (SlackNotifier n = SlackNotifier.fromProperties(both)) {
            assertTrue(n.enabled());
            assertTrue(n.salesSeparate());
        }
        OpsSlackProperties badSales = new OpsSlackProperties("https://hooks.slack.com/services/T/B/x",
                "http://hooks.slack.com/services/T/B/y", 9, "Asia/Seoul", 100, 20, 5000, 10000);
        try (SlackNotifier n = SlackNotifier.fromProperties(badSales)) {
            assertTrue(n.enabled());
            assertFalse(n.salesSeparate(), "평문 SALES는 무시하고 기본으로");
        }
        OpsSlackProperties salesOnly = new OpsSlackProperties("", "https://hooks.slack.com/services/T/B/y", 9,
                "Asia/Seoul", 100, 20, 5000, 10000);
        try (SlackNotifier n = SlackNotifier.fromProperties(salesOnly)) {
            assertFalse(n.enabled(), "기본 웹훅이 없으면 전체가 꺼진다");
            assertFalse(n.salesSeparate());
        }
    }

    @Test
    void salesGoesToSecondWebhookOrFallsBack() throws Exception {
        List<String> salesPosted = new CopyOnWriteArrayList<>();
        SlackNotifier.Transport sales = json -> {
            salesPosted.add(json);
            return 200;
        };
        try (SlackNotifier n = new SlackNotifier(ok(), sales, 10, 20, () -> now)) {
            assertTrue(n.salesSeparate());
            n.send("요약");
            n.sendSales("결제");
            assertTrue(n.awaitIdle(5000));
            assertEquals(List.of("요약"), texts());
            assertEquals(List.of("결제"), salesPosted.stream().map(j -> JSON.readTree(j).get("text").asString()).toList());
        }
        posted.clear();
        try (SlackNotifier n = new SlackNotifier(ok(), null, 10, 20, () -> now)) {
            assertFalse(n.salesSeparate());
            n.sendSales("결제");
            n.send("요약");
            assertTrue(n.awaitIdle(5000));
            assertEquals(List.of("결제", "요약"), texts(), "SALES가 없으면 기본 웹훅으로");
        }
        try (SlackNotifier n = new SlackNotifier(null, sales, 10, 20, () -> now)) {
            n.sendSales("x");
            assertTrue(n.awaitIdle(10));
            assertEquals(1, salesPosted.size(), "기본이 꺼져 있으면 SALES도 안 쓴다");
        }
    }

    @Test
    void failuresNeverReachCaller() throws Exception {
        AtomicInteger calls = new AtomicInteger();
        SlackNotifier.Transport t = json -> {
            int i = calls.incrementAndGet();
            if (i == 1) {
                throw new IOException("connect timeout");
            }
            if (i == 2) {
                return 500;
            }
            if (i == 3) {
                throw new IllegalStateException("boom");
            }
            posted.add(json);
            return 200;
        };
        try (SlackNotifier n = notifier(10, 20, t)) {
            n.send("1");
            n.send("2");
            n.send("3");
            n.send("4");
            assertTrue(n.awaitIdle(5000));
            assertEquals(4, calls.get(), "실패 뒤에도 다음 것을 보낸다");
            assertEquals(1, posted.size());
        }
    }

    @Test
    void rateLimitDropsBeyondPerMinuteAndResetsNextWindow() throws Exception {
        try (SlackNotifier n = notifier(100, 3, ok())) {
            for (int i = 0; i < 5; i++) {
                n.send("m" + i);
            }
            assertTrue(n.awaitIdle(5000));
            assertEquals(List.of("m0", "m1", "m2"), texts(), "4·5번째는 버림");
            now += 59_999;
            n.send("still");
            assertTrue(n.awaitIdle(5000));
            assertEquals(3, posted.size(), "같은 창");
            now += 1;
            n.send("next");
            assertTrue(n.awaitIdle(5000));
            assertEquals("next", texts().get(3), "다음 창에서 다시 보낸다");
        }
    }

    @Test
    void fullQueueDrops() throws Exception {
        CountDownLatch block = new CountDownLatch(1);
        CountDownLatch started = new CountDownLatch(1);
        SlackNotifier.Transport slow = json -> {
            started.countDown();
            block.await(5, TimeUnit.SECONDS);
            posted.add(json);
            return 200;
        };
        try (SlackNotifier n = notifier(2, 100, slow)) {
            n.send("a"); // 보내는 중 (스레드가 집음)
            assertTrue(started.await(5, TimeUnit.SECONDS));
            n.send("b");
            n.send("c"); // 대기열 2칸
            n.send("d"); // 넘침 → 버림
            n.send("e");
            block.countDown();
            assertTrue(n.awaitIdle(5000));
            assertEquals(List.of("a", "b", "c"), texts());
        }
    }

    @Test
    void longTextIsCut() throws Exception {
        try (SlackNotifier n = notifier(10, 20, ok())) {
            n.send("x".repeat(5000));
            assertTrue(n.awaitIdle(5000));
            String text = JSON.readTree(posted.get(0)).get("text").asString();
            assertEquals(SlackNotifier.MAX_CHARS, text.length());
            assertTrue(text.endsWith("…"));
        }
    }

    List<String> texts() {
        return posted.stream().map(j -> JSON.readTree(j).get("text").asString()).toList();
    }
}
