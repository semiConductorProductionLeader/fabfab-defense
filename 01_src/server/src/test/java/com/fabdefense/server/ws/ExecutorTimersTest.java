package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;

class ExecutorTimersTest {

    /** 321 §2-4: offloading 타이머의 일은 가상 스레드에서 — 막힌 일이 다음 일을 붙잡지 않는다 */
    @Test
    void offloadingRunsOnVirtualThreadsAndBlockedTaskDoesNotStallOthers() throws Exception {
        try (ExecutorTimers t = ExecutorTimers.offloading("socket-timers")) {
            CountDownLatch release = new CountDownLatch(1);
            CompletableFuture<Thread> first = new CompletableFuture<>();
            t.schedule(() -> {
                first.complete(Thread.currentThread());
                try {
                    release.await();
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }, 0);
            CompletableFuture<Thread> second = new CompletableFuture<>();
            t.schedule(() -> second.complete(Thread.currentThread()), 10);
            assertTrue(first.get(5, TimeUnit.SECONDS).isVirtual());
            assertTrue(second.get(5, TimeUnit.SECONDS).isVirtual(), "첫 일이 막혀 있어도 돈다");
            release.countDown();
        }
    }

    @Test
    void plainTimersKeepOneNamedThread() throws Exception {
        try (ExecutorTimers t = new ExecutorTimers()) {
            CompletableFuture<Thread> f = new CompletableFuture<>();
            t.schedule(() -> f.complete(Thread.currentThread()), 0);
            Thread th = f.get(5, TimeUnit.SECONDS);
            assertFalse(th.isVirtual());
            assertEquals("match-timers", th.getName());
        }
    }
}
