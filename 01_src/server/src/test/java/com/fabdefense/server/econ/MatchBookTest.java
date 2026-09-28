package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/** 드레인이 세는 끝나지 않은 판 보상 (248 §4-5) */
class MatchBookTest {
    long now = 1_000_000L;
    final MatchBook book = new MatchBook(() -> now, 10_800_000L, 3);

    @Test
    void coopCountsUntilGraceAfterEnd() {
        book.add("c1", "v", Map.of(), false, 0, new MatchLog(), List.of("A", "B"));
        assertEquals(1, book.openCount(3_600_000, 120_000, Long.MAX_VALUE), "진행 중");
        now += 60_000;
        book.ended("c1");
        now += 119_000;
        assertEquals(1, book.openCount(3_600_000, 120_000, Long.MAX_VALUE), "끝나고 잠깐은 결과를 기다린다");
        now += 1_000;
        assertEquals(0, book.openCount(3_600_000, 120_000, Long.MAX_VALUE), "버려진 판은 더 기다리지 않는다");
    }

    @Test
    void soloCountsOnlyIfStartedBeforeDrain() {
        book.add("s1", "v", Map.of(), true, 0, null, List.of("A"));
        long drainAt = now + 1;
        now += 10;
        book.add("s2", "v", Map.of(), true, 0, null, List.of("B"));
        assertEquals(2, book.openCount(3_600_000, 120_000, Long.MAX_VALUE));
        assertEquals(1, book.openCount(3_600_000, 120_000, drainAt), "드레인 뒤 시작한 혼자 하기는 세지 않는다");
        now += 3_600_000;
        assertEquals(0, book.openCount(3_600_000, 120_000, drainAt), "창 밖");
    }
}
