package com.fabdefense.server.econ;

import java.nio.file.Path;
import java.util.random.RandomGenerator;
import java.util.SplittableRandom;

/** 테스트 도우미: 실제 클라이언트 데이터(../client/data)와 고정 씨앗 난수 */
final class TestEcon {
    static final MetaData DATA = MetaData.load(Path.of("../client/data"));

    private TestEcon() {
    }

    static RandomGenerator rng() {
        return new SplittableRandom(7);
    }

    static EconProperties props() {
        return new EconProperties("../client/data", "godot", "../client", 120000, 2, 45, 10_800_000L, true, 540);
    }
}
