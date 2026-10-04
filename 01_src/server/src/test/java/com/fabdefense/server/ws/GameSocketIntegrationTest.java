package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.*;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import jakarta.websocket.ContainerProvider;
import jakarta.websocket.WebSocketContainer;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.handler.TextWebSocketHandler;

import com.fabdefense.server.game.Lobby;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:it;DB_CLOSE_DELAY=-1", "game.hello-timeout-ms=1500"})
class GameSocketIntegrationTest {
    static final ObjectMapper JSON = JsonMapper.builder().build();

    @LocalServerPort
    int port;

    @Autowired
    Lobby lobby;

    static class Conn extends TextWebSocketHandler {
        final BlockingQueue<JsonNode> in = new LinkedBlockingQueue<>();
        final java.util.concurrent.CompletableFuture<CloseStatus> closed = new java.util.concurrent.CompletableFuture<>();
        WebSocketSession session;

        @Override
        public void afterConnectionClosed(WebSocketSession s, CloseStatus status) {
            closed.complete(status);
        }

        @Override
        protected void handleTextMessage(WebSocketSession s, TextMessage m) throws Exception {
            in.add(JSON.readTree(m.getPayload()));
        }

        void send(String json) throws Exception {
            session.sendMessage(new TextMessage(json.replace('\'', '"')));
        }

        JsonNode next(String type) throws Exception {
            while (true) {
                JsonNode m = in.poll(5, TimeUnit.SECONDS);
                assertNotNull(m, "메시지 기다림: " + type);
                if (m.get("t").asString().equals(type)) {
                    return m;
                }
            }
        }

        /** 다음 메시지 (매칭 성립 뒤 따로 오는 웨이퍼 profile은 건너뛴다, 119 §3) */
        JsonNode nextNonProfile() throws Exception {
            while (true) {
                JsonNode m = in.poll(5, TimeUnit.SECONDS);
                if (m == null || !m.get("t").asString().equals("profile")) {
                    return m;
                }
            }
        }
    }

    Conn connect() throws Exception {
        Conn c = new Conn();
        // 스냅샷(최대 1MB)을 받을 수 있게 테스트 클라이언트 버퍼도 키운다 (기본 8KB)
        WebSocketContainer container = ContainerProvider.getWebSocketContainer();
        container.setDefaultMaxTextMessageBufferSize(2 * 1024 * 1024);
        c.session = new StandardWebSocketClient(container).execute(c, "ws://localhost:" + port + "/ws").get(5, TimeUnit.SECONDS);
        return c;
    }

    JsonNode lastMatchedB;

    Conn[] matchedPair() throws Exception {
        Conn a = connect();
        Conn b = connect();
        a.send("{'t':'hello','version':'it-1'}");
        b.send("{'t':'hello','version':'it-1'}");
        a.send("{'t':'register'}");
        b.send("{'t':'register'}");
        a.next("registered");
        b.next("registered");
        a.send("{'t':'find_random','difficulty':0}");
        Thread.sleep(100);
        b.send("{'t':'find_random','difficulty':0}");
        assertEquals(0, a.next("matched").get("player").asInt());
        lastMatchedB = b.next("matched");
        assertEquals(1, lastMatchedB.get("player").asInt());
        return new Conn[] {a, b};
    }

    /** 29 §7: 등록 → 새 연결로 그 계정 로그인 → 프로필 왕복 (실제 DB) */
    @Test
    void registerLoginAndProfileRoundTrip() throws Exception {
        Conn a = connect();
        a.send("{'t':'hello','version':'it-1'}");
        a.send("{'t':'register'}");
        JsonNode r = a.next("registered");
        String id = r.get("account_id").asString();
        String secret = r.get("secret").asString();
        a.session.close();
        Conn c = connect();
        c.send("{'t':'hello','version':'it-1','account_id':'" + id + "','secret':'" + secret + "'}");
        c.next("welcome");
        // 37 §9: 시작 프로필 → meta box_open → meta_result (실제 DB)
        c.send("{'t':'profile_get'}");
        JsonNode p = c.next("profile");
        assertEquals(1, p.get("rev").asInt());
        assertEquals(100, p.get("data").get("diamonds").asInt());
        c.send("{'t':'meta','id':3,'op':'box_open','box':'normal','n':1}");
        JsonNode res = c.next("meta_result");
        assertEquals(3, res.get("id").asInt());
        assertTrue(res.get("ok").asBoolean());
        assertEquals(2, res.get("rev").asInt());
        assertEquals(40, res.get("data").get("diamonds").asInt());
        assertEquals(4, res.get("items").size()); // 골드 확정 1 + 뽑기 3
        c.send("{'t':'hello','version':'it-1','account_id':'" + id + "','secret':'" + "0".repeat(64) + "'}");
        assertEquals("AUTH_FAILED", c.next("error").get("code").asString());
        c.session.close();
    }

    @Test
    void matchAndRelayTurns() throws Exception {
        Conn[] p = matchedPair();
        p[1].send("{'t':'turn','n':3,'c':[1,1,0,0,0]}");
        JsonNode ta = p[0].next("turn");
        assertEquals(1, ta.get("p").asInt());
        assertEquals(3, ta.get("n").asInt());
        assertEquals(1, ta.get("c").get(1).asInt());
        assertEquals(ta, p[1].next("turn"), "보낸 쪽에도 돌아온다");
        p[0].send("{'t':'hash','n':19,'h':3000000000}");
        assertEquals(3000000000L, p[1].next("hash").get("h").asLong());
    }

    @Test
    void leaveAndCloseTellPartner() throws Exception {
        Conn[] p = matchedPair();
        p[0].send("{'t':'turn','n':0,'c':[]}");
        p[0].send("{'t':'leave'}");
        p[1].next("turn");
        assertEquals(0, p[1].next("peer_left").get("player").asInt());

        // 순서 약속 (11 §3): 끊긴 쪽이 마지막으로 보낸 turn이 peer_disconnected보다 먼저 온다 (27 §3 재접속 대기)
        Conn[] q = matchedPair();
        q[1].send("{'t':'turn','n':0,'c':[]}");
        q[1].session.close(CloseStatus.NORMAL);
        JsonNode first = q[0].nextNonProfile();
        assertNotNull(first);
        assertEquals("turn", first.get("t").asString());
        assertEquals(1, first.get("p").asInt());
        JsonNode second = q[0].nextNonProfile();
        assertNotNull(second);
        assertEquals("peer_disconnected", second.get("t").asString());
        assertEquals(1, second.get("player").asInt());
    }

    @Test
    void brokenJsonIsBadRequest() throws Exception {
        Conn a = connect();
        a.send("not json");
        assertEquals("BAD_REQUEST", a.next("error").get("code").asString());
        a.send("{'t':'ping'}");
        a.next("pong");
    }

    @Autowired
    org.springframework.web.context.WebApplicationContext web;

    /** 209 §2·287 §1-1: 받기 버퍼는 8K 글자 (연결마다 미리 잡힌다) */
    @Test
    void receiveBufferIs8k() {
        jakarta.websocket.server.ServerContainer sc = (jakarta.websocket.server.ServerContainer) web.getServletContext()
                .getAttribute("jakarta.websocket.server.ServerContainer");
        assertEquals(8192, sc.getDefaultMaxTextMessageBufferSize());
        assertEquals(8192, WsConfig.RECEIVE_BUFFER_BYTES);
    }

    /** 287 §1-1: 로그인 전 연결은 16K를 넘으면 1009, 로그인 뒤에는 큰 메시지도 받는다 */
    @Test
    void untrustedConnectionsGetSmallLimit() throws Exception {
        Conn a = connect();
        a.send("{'t':'hello','version':'it-1','pad':'" + "x".repeat(20 * 1024) + "'}");
        assertEquals(CloseStatus.TOO_BIG_TO_PROCESS.getCode(), a.closed.get(5, TimeUnit.SECONDS).getCode());
        Conn b = connect();
        b.send("{'t':'hello','version':'it-1'}");
        b.send("{'t':'register'}");
        b.next("registered");
        b.send("{'t':'ping','pad':'" + "x".repeat(200 * 1024) + "'}");
        b.next("pong");
    }

    /** 287 §1-2: hello 없이 열어만 둔 연결은 닫힌다 (1008) */
    @Test
    void connectionWithoutHelloIsClosed() throws Exception {
        Conn a = connect();
        assertEquals(CloseStatus.POLICY_VIOLATION.getCode(), a.closed.get(5, TimeUnit.SECONDS).getCode());
        Conn b = connect();
        b.send("{'t':'hello','version':'it-1'}");
        b.next("welcome");
        Thread.sleep(2000);
        assertTrue(b.session.isOpen(), "hello 한 연결은 그대로");
    }

    /** 209 §2: 모은 메시지가 1MB를 넘으면 1009로 닫는다 */
    @Test
    void overMaxMessageClosesTooBig() throws Exception {
        Conn a = connect();
        try {
            a.session.sendMessage(new TextMessage("{\"t\":\"ping\",\"pad\":\"" + "x".repeat(WsConfig.MAX_MESSAGE_BYTES) + "\"}"));
        } catch (Exception e) {
            // 서버가 보내는 도중에 닫을 수 있다
        }
        assertEquals(CloseStatus.TOO_BIG_TO_PROCESS.getCode(), a.closed.get(5, TimeUnit.SECONDS).getCode());
    }

    /** 209 최종 리뷰 I1: 서버가 닫은 연결에 뒤이어 온 메시지는 로비로 가지 않는다 (죽은 연결이 다시 등록·매칭되지 않게) */
    @Test
    void messagesAfterServerCloseAreIgnored() throws Exception {
        Thread.sleep(300);
        int before = lobby.clientCount();
        Conn a = connect();
        try {
            a.session.sendMessage(new TextMessage("{\"t\":\"ping\",\"pad\":\"" + "x".repeat(WsConfig.MAX_MESSAGE_BYTES) + "\"}"));
            for (int i = 0; i < 20; i++) {
                a.send("{'t':'hello','version':'it-1'}");
            }
        } catch (Exception e) {
            // 서버가 닫은 뒤 보내기는 실패할 수 있다
        }
        a.closed.get(5, TimeUnit.SECONDS);
        Thread.sleep(500);
        assertEquals(before, lobby.clientCount(), "닫힌 연결이 로비에 다시 들어가면 안 된다");
    }

    /** 209 §2: 받기 버퍼(8K)를 조금 넘는 한글 메시지도 한 메시지로 처리된다 (로그인 전 한도 16K 안) */
    @Test
    void messageJustOverBufferIsHandled() throws Exception {
        Conn a = connect();
        a.send("{'t':'hello','version':'it-1','pad':'" + "가".repeat(10 * 1024) + "'}");
        a.next("welcome");
        a.send("{'t':'ping'}");
        a.next("pong");
    }

    /** 27 §8: 실제 소켓으로 끊김 → 재접속 → 스냅샷(1MB 가까이) → 이어서 릴레이. */
    @Test
    void rejoinWithLargeSnapshot() throws Exception {
        Conn[] p = matchedPair();
        JsonNode mb = lastMatchedB;
        p[1].session.close(CloseStatus.NORMAL);
        assertEquals(1, p[0].next("peer_disconnected").get("player").asInt());
        Conn b2 = connect();
        b2.send("{'t':'hello','version':'it-1'}");
        b2.next("welcome");
        b2.send("{'t':'rejoin','match_id':'" + mb.get("match_id").asString() + "','token':'"
                + mb.get("token").asString() + "'}");
        assertEquals(1, p[0].next("peer_reconnected").get("player").asInt());
        p[0].send("{'t':'turn','n':50,'c':[]}");
        String big = "x".repeat(900 * 1024);
        p[0].session.sendMessage(new TextMessage("{\"t\":\"snapshot\",\"n\":1,\"data\":{\"resume_turn\":48,\"pad\":\"" + big + "\"}}"));
        JsonNode r = b2.next("rejoined");
        assertEquals(1, r.get("player").asInt());
        assertEquals(48, r.get("snapshot").get("resume_turn").asInt());
        assertEquals(big.length(), r.get("snapshot").get("pad").asString().length());
        assertEquals(50, b2.next("turn").get("n").asInt(), "모아 둔 릴레이가 스냅샷 뒤에");
        b2.send("{'t':'turn','n':51,'c':[]}");
        JsonNode t = p[0].next("turn");
        while (t.get("n").asInt() != 51) {
            t = p[0].next("turn");
        }
        assertEquals(1, t.get("p").asInt());
    }
}
