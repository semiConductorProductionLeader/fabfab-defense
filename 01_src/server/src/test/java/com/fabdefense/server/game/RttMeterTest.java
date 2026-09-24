package com.fabdefense.server.game;

import static org.junit.jupiter.api.Assertions.*;

import org.junit.jupiter.api.Test;

/** 29 §3 핑: 첫 표본 그대로, 이후 srtt = 7/8 이전 + 1/8 표본 */
class RttMeterTest {
    static final long MS = 1_000_000L;

    @Test
    void unknownUntilFirstPong() {
        RttMeter m = new RttMeter();
        assertEquals(-1, m.rttMs());
        m.ping(0);
        assertEquals(-1, m.rttMs());
    }

    @Test
    void firstSampleThenSmoothed() {
        RttMeter m = new RttMeter();
        byte[] p1 = m.ping(1000 * MS);
        m.pong(p1, 1080 * MS);
        assertEquals(80, m.rttMs());
        byte[] p2 = m.ping(3000 * MS);
        m.pong(p2, 3160 * MS);
        assertEquals(90, m.rttMs(), "80 × 7/8 + 160 / 8");
    }

    @Test
    void unknownOrRepeatedPongIsIgnored() {
        RttMeter m = new RttMeter();
        m.pong(new byte[] {1, 2, 3}, 100 * MS);
        m.pong(new byte[8], 100 * MS);
        assertEquals(-1, m.rttMs(), "보내지 않은 ping의 pong");
        byte[] p = m.ping(0);
        m.pong(p, 50 * MS);
        m.pong(p, 900 * MS);
        assertEquals(50, m.rttMs(), "같은 pong 두 번은 한 번만");
    }

    @Test
    void outOfOrderPongsBothCount() {
        RttMeter m = new RttMeter();
        byte[] p1 = m.ping(0);
        byte[] p2 = m.ping(10 * MS);
        m.pong(p2, 50 * MS);
        m.pong(p1, 40 * MS);
        assertEquals(40, m.rttMs(), "40 × 7/8 + 40 / 8");
    }
}
