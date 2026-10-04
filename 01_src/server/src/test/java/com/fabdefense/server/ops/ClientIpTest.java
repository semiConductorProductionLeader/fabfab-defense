package com.fabdefense.server.ops;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

/** 287 §1-3·§4: 믿을 수 있는 프록시만 XFF, IPv6 /64, 등록 제한 창 */
class ClientIpTest {
    @Test
    void trustsForwardedOnlyFromLocalProxy() {
        assertEquals("198.51.100.7", ClientIp.resolve("10.0.0.5", "1.1.1.1, 198.51.100.7"));
        assertEquals("198.51.100.7", ClientIp.resolve("127.0.0.1", "198.51.100.7"));
        assertEquals("198.51.100.9", ClientIp.resolve("198.51.100.9", "1.2.3.4"), "밖에서 온 머리글은 믿지 않는다");
        assertEquals("127.0.0.1", ClientIp.resolve("127.0.0.1", "not-an-ip"));
        assertEquals("127.0.0.1", ClientIp.resolve("127.0.0.1", null));
        assertEquals("?", ClientIp.resolve(null, "1.2.3.4"));
    }

    @Test
    void bucketsIpv6By64() {
        assertEquals("2001:db8:1:2::/64", ClientIp.bucket("2001:db8:1:2:aaaa:bbbb:cccc:dddd"));
        assertEquals(ClientIp.bucket("2001:db8:1:2::1"), ClientIp.bucket("2001:db8:1:2:ffff::9"), "같은 /64");
        assertNotEquals(ClientIp.bucket("2001:db8:1:2::1"), ClientIp.bucket("2001:db8:1:3::1"));
        assertEquals("203.0.113.4", ClientIp.bucket("203.0.113.4"));
        assertEquals("203.0.113.4", ClientIp.bucket("::ffff:203.0.113.4"), "IPv4 사상 주소");
        assertEquals("2001:db8:1:2::/64", ClientIp.key("10.0.0.1", "2001:db8:1:2::77"));
    }

    @Test
    void windowLimiterTryCount() {
        WindowLimiter w = new WindowLimiter(1000, 100, 2);
        assertTrue(w.tryCount("k", 2, 0));
        assertTrue(w.tryCount("k", 2, 1));
        assertFalse(w.tryCount("k", 2, 2), "한도");
        assertTrue(w.tryCount("k", 2, 1000), "창이 끝나면 다시");
    }
}
