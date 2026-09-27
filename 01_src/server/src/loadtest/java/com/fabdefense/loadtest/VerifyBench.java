package com.fabdefense.loadtest;

import com.fabdefense.server.econ.ReplayVerifier;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/**
 * 판 끝 검증 부하 (207 §4): 같은 녹화를 고정 스레드 풀로 count번 검증한다.
 * 서버(Economy)와 같은 모양 — 고정 풀 + 검증기 한 번이 한 판.
 */
public final class VerifyBench {
    private final ReplayVerifier verifier;
    private final String recordingJson;

    public VerifyBench(ReplayVerifier verifier, String recordingJson) {
        this.verifier = verifier;
        this.recordingJson = recordingJson;
    }

    public VerifyResult run(int threads, int count) {
        Stats each = new Stats();
        AtomicInteger failures = new AtomicInteger();
        AtomicReference<ReplayVerifier.Result> first = new AtomicReference<>();
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        long start = System.nanoTime();
        try {
            List<Future<?>> fs = new ArrayList<>();
            for (int i = 0; i < count; i++) {
                fs.add(pool.submit(() -> {
                    long t0 = System.nanoTime();
                    try {
                        ReplayVerifier.Result r = verifier.verify(recordingJson);
                        each.add((System.nanoTime() - t0) / 1e6);
                        if (!first.compareAndSet(null, r) && !same(first.get(), r)) {
                            failures.incrementAndGet();
                        }
                    } catch (Exception e) {
                        failures.incrementAndGet();
                    }
                }));
            }
            for (Future<?> f : fs) {
                f.get();
            }
        } catch (Exception e) {
            throw new IllegalStateException(e);
        } finally {
            pool.shutdownNow();
        }
        long elapsed = (System.nanoTime() - start) / 1_000_000;
        double perMinute = elapsed == 0 ? 0 : count / (elapsed / 1000.0) * 60;
        return new VerifyResult(threads, count, each, elapsed, perMinute, failures.get(), first.get());
    }

    private static boolean same(ReplayVerifier.Result a, ReplayVerifier.Result b) {
        return a.outcome() == b.outcome() && a.wave() == b.wave() && a.finalHash() == b.finalHash();
    }
}
