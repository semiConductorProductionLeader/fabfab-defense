package com.fabdefense.server.ws;

import com.fabdefense.server.game.Timers;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/** 재접속 마감용 스레드 하나 (구현사항 27 §3). */
public final class ExecutorTimers implements Timers, AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(ExecutorTimers.class);

    private final ScheduledExecutorService ex = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "match-timers");
        t.setDaemon(true);
        return t;
    });

    @Override
    public Handle schedule(Runnable task, long delayMs) {
        ScheduledFuture<?> f = ex.schedule(() -> {
            try {
                task.run();
            } catch (RuntimeException e) {
                log.warn("timer task failed", e);
            }
        }, delayMs, TimeUnit.MILLISECONDS);
        return () -> f.cancel(false);
    }

    @Override
    public void close() {
        ex.shutdownNow();
    }
}
