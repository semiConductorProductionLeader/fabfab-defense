package com.fabdefense.loadtest;

import java.util.Arrays;

/** 지연 표본(ms) 모음 (207 §2). 스레드 안전. 백분위는 가장 가까운 순위 (정렬 뒤 ⌈p × n⌉번째) */
public final class Stats {
    private double[] samples = new double[64];
    private int n;

    public synchronized void add(double ms) {
        if (n == samples.length) {
            samples = Arrays.copyOf(samples, n * 2);
        }
        samples[n++] = ms;
    }

    public synchronized int count() {
        return n;
    }

    public synchronized double percentile(double p) {
        if (n == 0) {
            return 0;
        }
        double[] sorted = Arrays.copyOf(samples, n);
        Arrays.sort(sorted);
        int rank = (int) Math.ceil(p * n);
        return sorted[Math.clamp(rank - 1, 0, n - 1)];
    }

    public double p50() {
        return percentile(0.50);
    }

    public double p95() {
        return percentile(0.95);
    }

    public double p99() {
        return percentile(0.99);
    }

    public synchronized double max() {
        double m = 0;
        for (int i = 0; i < n; i++) {
            m = Math.max(m, samples[i]);
        }
        return m;
    }

    public synchronized double mean() {
        if (n == 0) {
            return 0;
        }
        double sum = 0;
        for (int i = 0; i < n; i++) {
            sum += samples[i];
        }
        return sum / n;
    }
}
