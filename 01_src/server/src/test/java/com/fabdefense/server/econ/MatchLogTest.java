package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

class MatchLogTest {
    @Test
    void keepsFirstNonEmptyTurnPerSeat() {
        MatchLog log = new MatchLog();
        log.add(0, 3, List.of());
        log.add(0, 4, List.of(1, 0, 0, 0, 0));
        log.add(0, 4, List.of(2, 0, 0, 0, 0));
        log.add(1, 4, List.of(3, 1, 0, 0, 0));
        MatchLog.View v = log.view();
        assertEquals(Map.of(4, List.of(1, 0, 0, 0, 0)), v.turns().get(0));
        assertEquals(Map.of(4, List.of(3, 1, 0, 0, 0)), v.turns().get(1));
        assertFalse(v.overflow());
    }

    @Test
    void droppedLeftAndOverflow() {
        MatchLog log = new MatchLog();
        log.dropped(1);
        log.left(0);
        MatchLog.View v = log.view();
        assertTrue(v.dropped()[0] && v.dropped()[1]);
        assertTrue(v.left()[0]);
        assertFalse(v.left()[1]);
        for (int t = 0; t < MatchLog.MAX_ROWS; t++) {
            log.add(1, t, List.of(1, 1, 0, 0, 0));
        }
        assertFalse(log.view().overflow());
        log.add(1, MatchLog.MAX_ROWS, List.of(1, 1, 0, 0, 0));
        assertTrue(log.view().overflow());
    }
}
