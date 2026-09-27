package com.fabdefense.loadtest;

import com.fabdefense.server.econ.ReplayVerifier;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 판 끝 검증 부하 (207 §4): 같은 녹화를 고정 스레드 풀로 count번 검증한다.
 * 서버(Economy)와 같은 모양 — 고정 풀 + 검증기 한 번이 한 판.
 */
public final class VerifyBench {
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final ReplayVerifier verifier;
    private final String recordingJson;

    private final long expectHash;
    private final long expectTurn;

    public VerifyBench(ReplayVerifier verifier, String recordingJson) {
        this.verifier = verifier;
        this.recordingJson = recordingJson;
        JsonNode rec = JSON.readTree(recordingJson);
        this.expectHash = rec.path("final_hash").asLong(-1);
        this.expectTurn = rec.path("final_turn").asLong(-1);
    }

    /** 서버처럼 녹화의 final_hash·final_turn과 맞는지 (녹화에 없으면 첫 결과끼리만 비교) */
    private boolean matchesRecording(ReplayVerifier.Result r) {
        return (expectHash < 0 || r.finalHash() == expectHash) && (expectTurn < 0 || r.turns() == expectTurn);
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
                        if (!matchesRecording(r) || (!first.compareAndSet(null, r) && !same(first.get(), r))) {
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
        // 실패한 검증은 처리량이 아니다 (경로가 틀려 바로 실패하면 엄청난 처리량처럼 보인다)
        double perMinute = elapsed == 0 ? 0 : (count - failures.get()) / (elapsed / 1000.0) * 60;
        return new VerifyResult(threads, count, each, elapsed, perMinute, failures.get(), first.get());
    }

    private static boolean same(ReplayVerifier.Result a, ReplayVerifier.Result b) {
        return a.outcome() == b.outcome() && a.wave() == b.wave() && a.finalHash() == b.finalHash();
    }
}
