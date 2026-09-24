package com.fabdefense.server.game;

import static org.junit.jupiter.api.Assertions.*;

import org.junit.jupiter.api.Test;

/** 29 §3 D = clamp(⌈(rttA + rttB) / 2 / 50⌉ + 1, min, max) */
class InputDelayTest {
    static int d(int a, int b) {
        return InputDelay.turns(a, b, 3, 10);
    }

    @Test
    void examplesFromSpec() {
        assertEquals(3, d(40, 40), "둘 다 서울");
        assertEquals(3, d(20, 180), "서울 + 미국");
        assertEquals(5, d(180, 180), "둘 다 미국");
    }

    @Test
    void unknownSideTakesKnownSide() {
        assertEquals(5, d(-1, 180));
        assertEquals(5, d(180, -1));
        assertEquals(3, d(-1, -1), "둘 다 모르면 min");
    }

    @Test
    void clampsToMinAndMax() {
        assertEquals(3, d(0, 0));
        assertEquals(4, d(101, 101), "⌈2.02⌉ + 1");
        assertEquals(10, d(2000, 2000));
        assertEquals(10, d(450, 450), "⌈9⌉ + 1 = 10");
        assertEquals(10, d(460, 460), "⌈9.2⌉ + 1 = 11 → 10");
    }
}
