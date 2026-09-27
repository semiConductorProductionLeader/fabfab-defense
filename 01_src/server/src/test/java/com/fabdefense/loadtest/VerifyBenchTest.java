package com.fabdefense.loadtest;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.ReplayVerifier;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;

/** 207 §4: 검증 동시 수별 걸린 시간·분당 처리 */
class VerifyBenchTest {
    static final ReplayVerifier.Result R = new ReplayVerifier.Result(3, 20, 1, 7, 99, 12600);

    static ReplayVerifier sleeping(long ms) {
        return json -> {
            Thread.sleep(ms);
            return R;
        };
    }

    @Test
    void measuresThroughput() {
        VerifyResult r = new VerifyBench(sleeping(100), "{}").run(2, 4);
        assertEquals(2, r.threads());
        assertEquals(4, r.count());
        assertEquals(0, r.failures());
        assertEquals(4, r.each().count());
        assertTrue(r.each().p50() >= 100);
        assertTrue(r.elapsedMs() >= 200, "4번 ÷ 동시 2 = 두 차례");
        assertEquals(4.0 / (r.elapsedMs() / 1000.0) * 60, r.perMinute(), 1e-9);
        assertEquals(R, r.first());
    }

    @Test
    void differentResultIsFailure() {
        AtomicInteger n = new AtomicInteger();
        ReplayVerifier v = json -> n.incrementAndGet() == 2 ? new ReplayVerifier.Result(1, 5, 0, 7, 1, 900) : R;
        VerifyResult r = new VerifyBench(v, "{}").run(1, 3);
        assertEquals(1, r.failures(), "결정론이 깨진 결과");
    }

    @Test
    void exceptionIsFailure() {
        ReplayVerifier v = json -> {
            throw new java.io.IOException("boom");
        };
        VerifyResult r = new VerifyBench(v, "{}").run(2, 3);
        assertEquals(3, r.failures());
        assertNull(r.first());
    }

    @Test
    void mismatchWithRecordingFinalHashIsFailure() {
        String rec = "{\"final_turn\": 12600, \"final_hash\": 5}";
        VerifyResult r = new VerifyBench(sleeping(1), rec).run(1, 2);
        assertEquals(2, r.failures(), "모두 같아도 녹화의 final_hash와 다르면 서버는 거절한다");
        VerifyResult ok = new VerifyBench(sleeping(1), "{\"final_turn\": 12600, \"final_hash\": 99}").run(1, 2);
        assertEquals(0, ok.failures());
    }

    @Test
    void failedRunsDoNotCountAsThroughput() {
        ReplayVerifier v = json -> {
            throw new java.io.IOException("boom");
        };
        VerifyResult r = new VerifyBench(v, "{}").run(2, 4);
        assertEquals(0.0, r.perMinute(), "실패한 검증은 처리량이 아니다");
        String s = Report.verifySummary(java.util.List.of(r), 12, 2);
        assertTrue(s.contains("실패"), s);
        assertFalse(s.contains("따라간다"), s);
    }
}
