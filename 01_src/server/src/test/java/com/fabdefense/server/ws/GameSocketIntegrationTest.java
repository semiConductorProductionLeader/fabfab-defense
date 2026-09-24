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

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class GameSocketIntegrationTest {
    static final ObjectMapper JSON = JsonMapper.builder().build();
    static final String META = "{'facility_bonus':0,'max_speed':2,'unit_meta_levels':{}}";

    @LocalServerPort
    int port;

    @Autowired
    Lobby lobby;

    static class Conn extends TextWebSocketHandler {
        final BlockingQueue<JsonNode> in = new LinkedBlockingQueue<>();
        WebSocketSession session;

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
        a.next("welcome");
        b.next("welcome");
        a.send("{'t':'find_random','difficulty':0,'meta':" + META + "}");
        Thread.sleep(100);
        b.send("{'t':'find_random','difficulty':0,'meta':" + META + "}");
        assertEquals(0, a.next("matched").get("player").asInt());
        lastMatchedB = b.next("matched");
        assertEquals(1, lastMatchedB.get("player").asInt());
        return new Conn[] {a, b};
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
        JsonNode first = q[0].in.poll(5, TimeUnit.SECONDS);
        assertNotNull(first);
        assertEquals("turn", first.get("t").asString());
        assertEquals(1, first.get("p").asInt());
        JsonNode second = q[0].in.poll(5, TimeUnit.SECONDS);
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
