package com.fabdefense.loadtest;

import com.fabdefense.server.econ.ReplayVerifier;

/** 검증 한 단계 결과 (207 §4). first = 처음 성공한 결과 (없으면 null) */
public record VerifyResult(int threads, int count, Stats each, long elapsedMs, double perMinute, int failures,
        ReplayVerifier.Result first) {
}
