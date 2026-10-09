package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;

class MatchLogTest {
    /** 287 §3-2: 같은 (자리, 턴)은 처음 메시지만 — 빈 입력도 처음 것이면 그 턴의 입력 */
    @Test
    void firstMessagePerTurnWinsEvenIfEmpty() {
        MatchLog log = new MatchLog();
        assertEquals(MatchLog.Add.EMPTY, log.add(0, 3, List.of()));
        assertEquals(MatchLog.Add.REJECT, log.add(0, 3, List.of(1, 0, 0, 0, 0)), "빈 것 뒤의 진짜 명령");
        assertEquals(MatchLog.Add.KEEP, log.add(0, 4, List.of(1, 0, 0, 0, 0)));
        assertEquals(MatchLog.Add.REJECT, log.add(0, 4, List.of(2, 0, 0, 0, 0)));
        assertEquals(MatchLog.Add.KEEP, log.add(1, 4, List.of(3, 1, 0, 0, 0)), "자리마다 따로");
        MatchLog.View v = log.view();
        assertNull(v.at(0, 3));
        assertArrayEquals(new int[] {1, 0, 0, 0, 0}, v.at(0, 4));
        assertArrayEquals(new int[] {3, 1, 0, 0, 0}, v.at(1, 4));
        List<Integer> ts = new ArrayList<>();
        v.turnsOf(0).forEach(ts::add);
        assertEquals(List.of(4), ts);
    }

    /** 287 §3-1·§3-3: 턴 절대 상한, 자리마다 정수 한도를 넘으면 TRUNCATED(빈 입력으로 나름)·기록 없음, overflow 없음 */
    @Test
    void turnBoundAndIntBudget() {
        MatchLog log = new MatchLog();
        assertEquals(MatchLog.Add.REJECT, log.add(0, -1, List.of(1, 0, 0, 0, 0)));
        assertEquals(MatchLog.Add.REJECT, log.add(0, MatchLog.MAX_TURN + 1, List.of(1, 0, 0, 0, 0)));
        assertEquals(MatchLog.Add.KEEP, log.add(0, MatchLog.MAX_TURN, List.of(1, 0, 0, 0, 0)));
        int per = 160;
        List<Integer> big = new ArrayList<>();
        for (int i = 0; i < per; i++) {
            big.add(i % 5 == 1 ? 1 : 0);
        }
        int t = 0;
        while (log.add(1, t, big) == MatchLog.Add.KEEP) {
            t++;
        }
        assertEquals(MatchLog.MAX_INTS_PER_SEAT / per, t, "한도까지 적는다");
        assertNull(log.view().at(1, t), "넘는 턴은 적지 않는다");
        assertEquals(MatchLog.Add.TRUNCATED, log.add(1, t + 1, List.of(1, 1, 0, 0, 0)));
        assertEquals(MatchLog.Add.EMPTY, log.add(1, t + 2, List.of()), "빈 입력은 그대로");
        assertEquals(MatchLog.Add.REJECT, log.add(1, t, List.of()), "넘은 턴도 받은 턴");
        assertEquals(MatchLog.Add.KEEP, log.add(0, 5, List.of(1, 0, 0, 0, 0)), "다른 자리는 그대로");
    }

    @Test
    void droppedAndLeft() {
        MatchLog log = new MatchLog();
        log.dropped(1);
        log.left(0);
        MatchLog.View v = log.view();
        assertTrue(v.dropped()[0] && v.dropped()[1]);
        assertTrue(v.left()[0]);
        assertFalse(v.left()[1]);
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
        assertEquals(MatchLog.Add.REJECT, log.add(1, 500, List.of()), "옛 턴을 다시 보내도 구간은 닫히지 않는다");
        assertEquals(List.of(new MatchLog.Window(from, Integer.MAX_VALUE)), log.view().windows().get(1));
        log.add(1, 700, List.of()); // 돌아와 다시 보냄
        v = log.view();
        assertEquals(List.of(new MatchLog.Window(from, 700 + MatchLog.DROP_SLACK_TURNS)), v.windows().get(1));
        assertFalse(v.droppedAt(1, 700 + MatchLog.DROP_SLACK_TURNS));
        assertTrue(log.view().dropped()[1], "끊긴 적 있음");
    }

    /** 317 §4-1: toJson/fromJson 왕복 — 턴·끊김 구간(열린 것 포함)·떠남·해시·어긋남 수가 그대로, 되살린 뒤 옛 턴은 거절 */
    @Test
    void jsonRoundTrip() {
        MatchLog log = new MatchLog();
        log.add(0, 3, List.of(1, 0, 0, 0, 0));
        log.add(0, 7, List.of());
        log.add(1, 4, List.of(3, 1, 0, 0, 0));
        log.add(1, 500, List.of());
        log.dropped(1);
        log.add(1, 700, List.of(2, 0, 0, 0, 0)); // 닫힌 구간
        log.add(1, 900, List.of());
        log.dropped(1); // 열린 구간
        log.left(0);
        log.hash(0, 19, 5);
        log.hash(1, 19, 5);
        log.hash(0, 39, 8);
        log.hash(1, 39, 7);
        String json = log.toJson();
        MatchLog back = MatchLog.fromJson(json);
        MatchLog.View a = log.view();
        MatchLog.View b = back.view();
        for (int s = 0; s < 2; s++) {
            assertEquals(a.windows().get(s), b.windows().get(s), "구간 " + s);
            assertEquals(a.dropped()[s], b.dropped()[s]);
            assertEquals(a.left()[s], b.left()[s]);
            for (int turn : a.turnsOf(s)) {
                assertArrayEquals(a.at(s, turn), b.at(s, turn), "턴 " + s + "/" + turn);
            }
        }
        assertArrayEquals(new int[] {1, 0, 0, 0, 0}, b.at(0, 3));
        assertNull(b.at(0, 7), "빈 턴은 적지 않는다 (원래도)");
        assertNull(b.at(0, 4));
        assertTrue(b.droppedAt(1, 950), "열린 구간");
        assertEquals(5L, back.hashAt(0, 19));
        assertEquals(7L, back.hashAt(1, 39));
        assertEquals(1, back.hashMismatches());
        assertEquals(2, back.hashesCompared());
        assertEquals(MatchLog.Add.REJECT, back.add(0, 3, List.of(9, 0, 0, 0, 0)), "받은 턴은 다시 받지 않는다");
        assertEquals(MatchLog.Add.KEEP, back.add(0, 8, List.of(9, 0, 0, 0, 0)));
        assertEquals(json, MatchLog.fromJson(json).toJson(), "두 번 왕복해도 같다");
    }

    /** 224 §3-4: 자리별 해시, 턴마다 처음 것 (두 번째는 나르지 않는다, 287 §3-2), 두 자리가 다 보낸 턴의 어긋남 수 */
    @Test
    void hashesPerSeatAndMismatches() {
        MatchLog log = new MatchLog();
        assertTrue(log.hash(0, 19, 5));
        assertFalse(log.hash(0, 19, 6));
        assertFalse(log.hash(0, MatchLog.MAX_TURN + 1, 6));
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
