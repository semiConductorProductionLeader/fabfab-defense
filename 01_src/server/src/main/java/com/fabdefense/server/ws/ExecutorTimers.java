package com.fabdefense.server.ws;

import com.fabdefense.server.game.Timers;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * 재접속 마감용 스레드 하나 (구현사항 27 §3). offloading이면 때가 된 일을 가상 스레드에서 돌린다 (321 §2-4: 웹소켓 ping·hello
 * 시한 — 보내기가 막힌 연결 하나가 타이머 스레드를 붙잡지 않게)
 */
public final class ExecutorTimers implements Timers, AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(ExecutorTimers.class);

    private final ScheduledExecutorService ex;
    private final boolean offload;

    public ExecutorTimers() {
        this("match-timers", false);
    }

    private ExecutorTimers(String name, boolean offload) {
        this.offload = offload;
        this.ex = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, name);
            t.setDaemon(true);
            return t;
        });
    }

    /** 일마다 가상 스레드 (순서를 지키지 않는다 — 연결마다 따로인 일만) */
    public static ExecutorTimers offloading(String name) {
        return new ExecutorTimers(name, true);
    }

    @Override
    public Handle schedule(Runnable task, long delayMs) {
        Runnable guarded = () -> {
            try {
                task.run();
            } catch (RuntimeException e) {
                log.warn("timer task failed", e);
            }
        };
        ScheduledFuture<?> f = ex.schedule(offload ? () -> Thread.ofVirtual().start(guarded) : guarded, delayMs,
                TimeUnit.MILLISECONDS);
        return () -> f.cancel(false);
    }

    @Override
    public void close() {
        ex.shutdownNow();
    }
}
