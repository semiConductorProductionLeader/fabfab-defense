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
        assertTrue(r.lag().count() > 0, "스케줄러 지각을 계획 시각 기준으로 잰다");
        assertTrue(r.lag().p99() < RelayResult.LAG_LIMIT_MS);
    }

    /** 207 바뀜 1: 봇마다 로비 메타·텔레메트리·판 중 우편 목록·판 결과 (지급 + 재생 줄 한 트랜잭션) */
    @Test
    void metaScenarioSettlesEveryResult() {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:" + port + "/ws"),
                "load-test-meta", 40, 100, 1);
        RelayResult r = s.run(2);
        assertTrue(r.errors().isEmpty(), "메타·텔레메트리·판 결과 모두 ok: " + r.errors());
        assertEquals(4, r.result().count(), "판 결과 4개 모두 답");
        assertTrue(r.meta().count() >= 12, "로비 메타 3개 × 봇 4: " + r.meta().count());
        assertEquals(160, r.echoedTurns());
        assertEquals(0, r.unfinished());
        assertTrue(r.passes(), "판정 통과");
    }

    /** 248 §6: redirect의 노드 주소 */
    @Test
    void nodeUrlFollowsGatewayPath() {
        URI base = URI.create("wss://api.example.com/ws");
        assertEquals(URI.create("wss://api.example.com/ws/n/n2"), RelayScenario.nodeUrl(base, "n2"));
        assertEquals(URI.create("ws://h:1/ws/n/a"), RelayScenario.nodeUrl(URI.create("ws://h:1/ws/"), "a"));
        assertEquals(base, RelayScenario.nodeUrl(base, ""));
    }

    @Test
    void stageLeavesNoOpenConnection() {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:" + port + "/ws"),
                "load-test-it", 20, 100);
        s.run(1);
        assertEquals(2, s.lastClients().size());
        for (BotClient c : s.lastClients()) {
            assertTrue(c.fullyClosed(), "단계가 끝나면 연결이 남지 않는다");
        }
    }

    @Test
    void connectionAfterStageEndIsAborted() throws Exception {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:" + port + "/ws"),
                "load-test-it", 20, 100);
        RelayScenario.Level lv = s.new Level(1, "load-test-late");
        RelayScenario.Bot b = lv.bots.getFirst();
        lv.ended = true;
        BotClient c = BotClient.connect(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:" + port + "/ws"),
                m -> fail("끝난 단계의 늦은 연결은 등록하지 않는다: " + m), () -> {
                }).get();
        s.adopt(lv, b, c);
        assertTrue(c.fullyClosed(), "늦게 붙은 연결은 바로 끊는다");
        assertEquals(0, lv.connected.get());
        Thread.sleep(300);
    }

    @Test
    void eachStageUsesItsOwnMatchQueue() {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:1/ws"),
                "v", 20, 100);
        assertNotEquals(s.new Level(1, s.stageVersion(100)).version, s.new Level(1, s.stageVersion(100)).version,
                "앞 단계의 봇과 매칭되지 않게 단계마다 다른 버전 (Lobby 대기 키 = 버전|난이도)");
    }

    @Test
    void realAppVersionIsKeptAsIs() {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create("ws://127.0.0.1:1/ws"),
                "p7-123456", 20, 100);
        assertEquals("p7-123456", s.stageVersion(100), "운영 설정 서버는 모르는 판 버전을 UPDATE_REQUIRED로 거절한다 (289 §1-2)");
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
