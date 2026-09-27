package com.fabdefense.loadtest;

import static org.junit.jupiter.api.Assertions.*;

import java.net.URI;
import java.net.http.HttpClient;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/** 207 §3: 실제 서버(빈 포트·메모리 DB)에 봇 판 2개 × 40턴 */
@SpringBootTest(classes = com.fabdefense.server.ServerApplication.class,
        webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = "spring.datasource.url=jdbc:h2:mem:loadtest;DB_CLOSE_DELAY=-1")
class RelayScenarioTest {
    @LocalServerPort
    int port;

    @Test
    void twoPairsRelayAllTurns() {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:" + port + "/ws"),
                "load-test-it", 40, 100);
        RelayResult r = s.run(2);
        assertEquals(2, r.pairs());
        assertEquals(4, r.connected());
        assertEquals(0, r.connectFailed());
        assertEquals(4, r.register().count());
        assertEquals(4, r.match().count(), "봇 4개 모두 matched");
        assertTrue(r.delay().p50() >= 3, "입력 지연 최소 3턴");
        assertEquals(160, r.sentTurns());
        assertEquals(160, r.echoedTurns());
        assertEquals(160, r.partnerTurns());
        assertEquals(160, r.turn().count());
        assertTrue(r.errors().isEmpty(), r.errors().toString());
        assertEquals(0, r.closedMidway());
        assertEquals(0, r.unfinished());
        assertTrue(r.passes(), "판정 통과");
    }

    @Test
    void unreachableServerCountsConnectFailures() {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:1/ws"),
                "load-test-it", 40, 100);
        long t0 = System.currentTimeMillis();
        RelayResult r = s.run(2);
        assertEquals(4, r.connectFailed());
        assertEquals(0, r.connected());
        assertFalse(r.passes());
        assertTrue(System.currentTimeMillis() - t0 < 20000, "연결이 모두 실패하면 기다리지 않는다");
    }
}
