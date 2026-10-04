package com.fabdefense.server.coupon;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.SplittableRandom;
import org.junit.jupiter.api.Test;

/** 280 §3-2 코드 정규화·자동 코드, §3-4 시도 제한 */
class CouponCodesLimiterTest {
    @Test
    void normalizes() {
        assertEquals("FABFAB2026", CouponCodes.normalize("fabfab-2026"));
        assertEquals("FABFAB2026", CouponCodes.normalize("  Fab Fab – 2026 "));
        assertEquals("ABCD1234", CouponCodes.normalize("ＡＢＣＤ－１２３４"), "전각");
        assertEquals("ABCD1234", CouponCodes.normalize("abcd_1234"));
        assertEquals("ABCD1234", CouponCodes.normalize("ab　cd\t12\n34"));
        assertNull(CouponCodes.normalize("abc"), "너무 짧다");
        assertNull(CouponCodes.normalize("A".repeat(21)), "너무 길다");
        assertNull(CouponCodes.normalize("한글쿠폰코드"));
        assertNull(CouponCodes.normalize("ABCD!234"));
        assertNull(CouponCodes.normalize(""));
        assertNull(CouponCodes.normalize(null));
        assertNull(CouponCodes.normalize("-".repeat(65)), "원문 64자까지");
    }

    @Test
    void generatesReadableCodes() {
        SplittableRandom rng = new SplittableRandom(1);
        for (int i = 0; i < 200; i++) {
            String c = CouponCodes.generate(rng);
            assertEquals(12, c.length());
            assertTrue(c.matches("[A-HJKMNP-Z2-9]{12}"), c);
            assertEquals(c, CouponCodes.normalize(CouponCodes.display(c)), "하이픈 넣은 모양도 같은 코드");
        }
        assertEquals("ABCD-EFGH-JKMN", CouponCodes.display("ABCDEFGHJKMN"));
        assertEquals("FABFAB2026", CouponCodes.display("FABFAB2026"), "운영자가 정한 코드는 그대로");
    }

    @Test
    void limiterBlocksAfterLimitUntilWindowEnds() {
        CouponLimiter l = new CouponLimiter(1000, 100);
        for (int i = 0; i < 3; i++) {
            assertFalse(l.blocked("a:X", 3, 10));
            l.count("a:X", 10 + i);
        }
        assertTrue(l.blocked("a:X", 3, 500));
        assertFalse(l.blocked("a:Y", 3, 500), "열쇠마다 따로");
        assertFalse(l.blocked("a:X", 3, 1010), "창이 끝나면 풀림");
        l.count("a:X", 1010);
        assertFalse(l.blocked("a:X", 3, 1020), "새 창은 0부터");
    }

    @Test
    void limiterKeepsKeyCountBounded() {
        CouponLimiter l = new CouponLimiter(1000, 50);
        for (int i = 0; i < 500; i++) {
            l.count("k" + i, i);
        }
        assertTrue(l.size() <= 50, String.valueOf(l.size()));
        assertTrue(l.blocked("k499", 1, 499), "새 것은 남는다");
    }

    @Test
    void limiterEvictsUnblockedKeysBeforeBlockedOnes() { // 287 §4: 넘쳐도 막힌 열쇠는 지킨다
        CouponLimiter l = new CouponLimiter(1_000_000, 50);
        for (int i = 0; i < CouponLimiter.ACCOUNT_FAILS; i++) {
            l.count("a:ATTACKER", i);
        }
        assertTrue(l.blocked("a:ATTACKER", CouponLimiter.ACCOUNT_FAILS, 100));
        for (int i = 0; i < 5000; i++) {
            l.count("r:spray" + i, 100 + i);
        }
        assertTrue(l.size() <= 50, String.valueOf(l.size()));
        assertTrue(l.blocked("a:ATTACKER", CouponLimiter.ACCOUNT_FAILS, 6000), "새 열쇠를 뿌려도 막힘이 풀리지 않는다");
    }
}
