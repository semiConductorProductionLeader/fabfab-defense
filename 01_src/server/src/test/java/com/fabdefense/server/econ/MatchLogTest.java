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

    @Test
    void dropWindowFromLastTurnUntilBack() {
        MatchLog log = new MatchLog();
        log.add(1, 500, List.of());
        log.dropped(1);
        log.dropped(1); // 겹친 끊김은 구간 하나
        MatchLog.View v = log.view();
        int from = 501 - MatchLog.DROP_SLACK_TURNS;
        assertEquals(List.of(new MatchLog.Window(from, Integer.MAX_VALUE)), v.windows().get(1));
        assertFalse(v.droppedAt(1, from - 1));
        assertTrue(v.droppedAt(1, 900));
        assertFalse(v.droppedAt(0, 900));
        log.add(1, 700, List.of()); // 돌아와 다시 보냄
        v = log.view();
        assertEquals(List.of(new MatchLog.Window(from, 700 + MatchLog.DROP_SLACK_TURNS)), v.windows().get(1));
        assertFalse(v.droppedAt(1, 700 + MatchLog.DROP_SLACK_TURNS));
        assertTrue(log.view().dropped()[1], "끊긴 적 있음");
    }

    /** 224 §3-4: 자리별 해시, 턴마다 처음 것, 두 자리가 다 보낸 턴의 어긋남 수 */
    @Test
    void hashesPerSeatAndMismatches() {
        MatchLog log = new MatchLog();
        log.hash(0, 19, 5);
        log.hash(0, 19, 6);
        assertEquals(5L, log.hashAt(0, 19));
        assertEquals(null, log.hashAt(1, 19));
        assertEquals(0, log.hashesCompared());
        log.hash(1, 19, 5);
        log.hash(1, 39, 7);
        log.hash(0, 39, 8);
        assertEquals(2, log.hashesCompared());
        assertEquals(1, log.hashMismatches());
    }
}
