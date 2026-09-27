package com.fabdefense.server.econ;

import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * 뒤 재생 일꾼 (224 §4-2): poll-ms마다 Economy.auditTick()이 DB의 기다리는 줄을 검증 실행기에 넣는다.
 * 줄은 DB에 있으므로 서버를 다시 켜면 이어서 한다. poll-ms 0이면 돌지 않는다.
 */
public final class ReplayAuditor implements AutoCloseable {
    private static final Logger log = LoggerFactory.getLogger(ReplayAuditor.class);
    private final ScheduledExecutorService timer;

    public ReplayAuditor(Economy economy, long pollMs) {
        if (pollMs <= 0) {
            timer = null;
            return;
        }
        timer = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "replay-audit");
            t.setDaemon(true);
            return t;
        });
        timer.scheduleWithFixedDelay(() -> {
            try {
                economy.auditTick();
            } catch (RuntimeException ex) {
                log.error("audit tick failed", ex);
            }
        }, pollMs, pollMs, TimeUnit.MILLISECONDS);
    }

    @Override
    public void close() {
        if (timer != null) {
            timer.shutdownNow();
        }
    }
}
