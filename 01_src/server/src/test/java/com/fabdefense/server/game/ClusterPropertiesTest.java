package com.fabdefense.server.game;

import static org.junit.jupiter.api.Assertions.*;

import org.junit.jupiter.api.Test;

/** 248 §4-1: 노드 이름 모양 */
class ClusterPropertiesTest {
    static ClusterProperties of(String id) {
        return new ClusterProperties(id, 5000, 15000, 60000, 2, 3_600_000);
    }

    @Test
    void emptyIsSingleNode() {
        assertFalse(of("").enabled());
        assertFalse(of(null).enabled());
        assertTrue(of("n1").enabled());
        assertTrue(of("node-2").enabled());
    }

    @Test
    void badNodeIdRefusesToStart() {
        for (String bad : new String[] {"N1", "-n", "n/1", "n 1", "a".repeat(33), "../x"}) {
            assertThrows(IllegalArgumentException.class, () -> of(bad), bad);
        }
        assertThrows(IllegalArgumentException.class, () -> new ClusterProperties("n1", 30_000, 15000, 60000, 2, 1));
    }
}
