package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.TokenBucket;
import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.server.ServletServerHttpRequest;
import org.springframework.http.server.ServletServerHttpResponse;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

/** 287 §1-3: IP당·전체 연결 수, 악수 앞 거절 (429·503), 287 §2-1 토큰 통 */
class ConnectionLimiterTest {
    @Test
    void perIpAndTotal() {
        ConnectionLimiter l = new ConnectionLimiter(2, 3);
        assertTrue(l.acquire("a"));
        assertTrue(l.acquire("a"));
        assertEquals(ConnectionLimiter.Full.IP, l.full("a"));
        assertFalse(l.acquire("a"));
        assertEquals(2, l.count("a"));
        assertTrue(l.acquire("b"));
        assertEquals(ConnectionLimiter.Full.TOTAL, l.full("c"));
        assertFalse(l.acquire("c"));
        assertEquals(3, l.count());
        l.release("a");
        assertEquals(ConnectionLimiter.Full.NO, l.full("a"));
        assertTrue(l.acquire("c"));
        l.release("b");
        assertEquals(0, l.count("b"), "0이면 열쇠를 지운다");
    }

    @Test
    void zeroDisables() {
        ConnectionLimiter l = new ConnectionLimiter(0, 0);
        for (int i = 0; i < 100; i++) {
            assertTrue(l.acquire("a"));
        }
        assertEquals(ConnectionLimiter.Full.NO, l.full("a"));
    }

    static ServletServerHttpRequest req(String remote, String xff) {
        MockHttpServletRequest r = new MockHttpServletRequest("GET", "/ws");
        r.setRemoteAddr(remote);
        if (xff != null) {
            r.addHeader("X-Forwarded-For", xff);
        }
        return new ServletServerHttpRequest(r);
    }

    @Test
    void gateRejectsBeforeUpgrade() throws Exception {
        ConnectionLimiter l = new ConnectionLimiter(1, 2);
        ConnectionGate g = new ConnectionGate(l);
        Map<String, Object> attrs = new HashMap<>();
        MockHttpServletResponse raw = new MockHttpServletResponse();
        assertTrue(g.beforeHandshake(req("127.0.0.1", "198.51.100.7"), new ServletServerHttpResponse(raw), null, attrs));
        assertEquals("198.51.100.7", attrs.get(ConnectionGate.IP), "사설 프록시 뒤 사용자 IP");
        l.acquire("198.51.100.7");
        MockHttpServletResponse raw2 = new MockHttpServletResponse();
        ServletServerHttpResponse res2 = new ServletServerHttpResponse(raw2);
        assertFalse(g.beforeHandshake(req("127.0.0.1", "198.51.100.7"), res2, null, new HashMap<>()));
        res2.flush();
        assertEquals(HttpStatus.TOO_MANY_REQUESTS.value(), raw2.getStatus());
        l.acquire("198.51.100.8");
        MockHttpServletResponse raw3 = new MockHttpServletResponse();
        ServletServerHttpResponse res3 = new ServletServerHttpResponse(raw3);
        assertFalse(g.beforeHandshake(req("203.0.113.1", "198.51.100.9"), res3, null, new HashMap<>()));
        res3.flush();
        assertEquals(HttpStatus.SERVICE_UNAVAILABLE.value(), raw3.getStatus());
        Map<String, Object> a6 = new HashMap<>();
        g.beforeHandshake(req("2001:db8:1:2::5", "1.2.3.4"), new ServletServerHttpResponse(new MockHttpServletResponse()),
                null, a6);
        assertEquals("2001:db8:1:2::/64", a6.get(ConnectionGate.IP), "밖 주소는 머리글을 믿지 않고 /64로 묶는다");
    }

    @Test
    void tokenBucket() {
        TokenBucket b = new TokenBucket(5, 3, 0);
        assertTrue(b.take(0));
        assertTrue(b.take(0));
        assertTrue(b.take(0));
        assertFalse(b.take(0));
        assertFalse(b.take(100), "0.5개");
        assertTrue(b.take(200));
        assertFalse(b.take(200));
        assertTrue(b.take(100_000));
        assertTrue(b.take(100_000));
        assertTrue(b.take(100_000));
        assertFalse(b.take(100_000), "통 크기까지만 찬다");
    }
}
