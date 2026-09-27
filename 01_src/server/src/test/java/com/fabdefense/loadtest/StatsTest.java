package com.fabdefense.loadtest;

import static org.junit.jupiter.api.Assertions.*;

import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;

/** 207 §2: 지연 표본과 백분위 (가장 가까운 순위) */
class StatsTest {
    @Test
    void percentilesByNearestRank() {
        Stats s = new Stats();
        for (int i = 100; i >= 1; i--) {
            s.add(i);
        }
        assertEquals(100, s.count());
        assertEquals(50, s.p50());
        assertEquals(95, s.p95());
        assertEquals(99, s.p99());
        assertEquals(100, s.max());
        assertEquals(50.5, s.mean(), 1e-9);
    }

    @Test
    void singleSample() {
        Stats s = new Stats();
        s.add(7.5);
        assertEquals(7.5, s.p50());
        assertEquals(7.5, s.p99());
        assertEquals(7.5, s.max());
    }

    @Test
    void emptyIsZero() {
        Stats s = new Stats();
        assertEquals(0, s.count());
        assertEquals(0, s.p50());
        assertEquals(0, s.p99());
        assertEquals(0, s.max());
        assertEquals(0, s.mean());
    }

    @Test
    void threadSafeAdd() throws Exception {
        Stats s = new Stats();
        List<Thread> ts = new ArrayList<>();
        for (int t = 0; t < 8; t++) {
            Thread th = new Thread(() -> {
                for (int i = 0; i < 1000; i++) {
                    s.add(i);
                }
            });
            ts.add(th);
            th.start();
        }
        for (Thread th : ts) {
            th.join();
        }
        assertEquals(8000, s.count());
    }
}
