package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;

/** 오늘의 도전 날짜 식 (340 §2·§3, 342 §2-1) */
class DailyChallengeTest {

    @Test
    void pairsAreGoodTimesBadWithoutClashes() {
        assertEquals(22, DailyChallenge.PAIRS.size(), "4 × 6 − 2");
        assertEquals(22, new HashSet<>(DailyChallenge.PAIRS).size());
        for (List<String> p : DailyChallenge.PAIRS) {
            assertTrue(DailyChallenge.GOOD.contains(p.get(0)), p.toString());
            assertTrue(DailyChallenge.BAD.contains(p.get(1)), p.toString());
        }
        assertFalse(DailyChallenge.PAIRS.contains(List.of("cheap_slots", "pricey_slots")));
        assertFalse(DailyChallenge.PAIRS.contains(List.of("fat_bounty", "thin_bounty")));
    }

    /** 22일 한 바퀴마다 모든 짝이 한 번, 이어진 이틀이 같은 짝인 날이 없다. 같은 날은 늘 같은 값 */
    @Test
    void modifiersCycleThroughAllPairsWithoutRepeats() {
        long first = 20000;
        for (long cycle = first / 22; cycle < first / 22 + 100; cycle++) {
            Set<List<String>> seen = new HashSet<>();
            for (long d = cycle * 22; d < cycle * 22 + 22; d++) {
                seen.add(DailyChallenge.modifiers(d));
            }
            assertEquals(22, seen.size(), "바퀴 " + cycle);
        }
        for (long d = first; d < first + 2200; d++) {
            assertNotEquals(DailyChallenge.modifiers(d), DailyChallenge.modifiers(d + 1), "날 " + d);
            assertEquals(DailyChallenge.modifiers(d), DailyChallenge.modifiers(d));
        }
    }

    @Test
    void seedIsInRangeAndChangesDaily() {
        Set<Long> seeds = new HashSet<>();
        for (long d = 20000; d < 20365; d++) {
            long s = DailyChallenge.seed(d);
            assertTrue(s >= 1 && s <= 2147483646, String.valueOf(s));
            seeds.add(s);
        }
        assertEquals(365, seeds.size());
        assertEquals(DailyChallenge.seed(20406), DailyChallenge.seed(20406));
    }

    /** 다음 KST 0시 */
    @Test
    void endsAtNextKstMidnight() {
        long off = 540 * 60;
        long day = MetaRules.dailyIndex(1_790_000_000L, off);
        long end = DailyChallenge.endsAtMs(day, off);
        assertEquals(day + 1, MetaRules.dailyIndex(end / 1000, off));
        assertEquals(day, MetaRules.dailyIndex(end / 1000 - 1, off));
    }

    @Test
    @SuppressWarnings("unchecked")
    void configUsesFixedLevelsAndNoFacilities() {
        Map<String, Object> c = DailyChallenge.config(20406, TestEcon.DATA, 4);
        assertEquals(DailyChallenge.seed(20406), c.get("seed_value"));
        assertEquals(List.of(4L, (long) TestEcon.DATA.freeMaxSpeed()), c.get("max_speed"));
        assertEquals(DailyChallenge.modifiers(20406), c.get("modifiers"));
        Map<String, Long> lv = (Map<String, Long>) ((List<Object>) c.get("unit_meta_levels")).get(0);
        int units = 0;
        for (int g = 0; g < 5; g++) {
            units += TestEcon.DATA.unitsOfGrade(g).size();
        }
        assertEquals(units, lv.size(), "모든 유닛");
        assertTrue(lv.values().stream().allMatch(v -> v >= 2 && v <= 6));
    }
}
