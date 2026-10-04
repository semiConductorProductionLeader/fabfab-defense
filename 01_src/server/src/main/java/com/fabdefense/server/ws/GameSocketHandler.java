package com.fabdefense.server.ws;

import com.fabdefense.server.game.Client;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.RttMeter;
import com.fabdefense.server.game.Timers;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.PingMessage;
import org.springframework.web.socket.PongMessage;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.ConcurrentWebSocketSessionDecorator;
import org.springframework.web.socket.handler.TextWebSocketHandler;

/**
 * WebSocket 세션 ↔ Client. 텍스트 프레임 하나 = JSON 메시지 하나 (구현사항 25 §4).
 * 287 §1: 연결 수 세기(ConnectionLimiter), hello 5초, ping은 hello 뒤, 믿지 않는 연결은 16K까지, 노드 모으기 몫.
 */
public class GameSocketHandler extends TextWebSocketHandler {
    private static final Logger log = LoggerFactory.getLogger(GameSocketHandler.class);
    private static final String CLIENT = "client";
    private static final String PARTS = "parts";
    /** 연결 수를 셌나 (닫힐 때 하나 뺀다) */
    private static final String COUNTED = "counted";
    /** 느린 상대에게 보내기가 쌓일 수 있는 한도 */
    private static final int SEND_TIME_LIMIT_MS = 5000;
    /** 스냅샷(최대 1MB) + 모아 둔 릴레이가 한 번에 쌓일 수 있다 (27 §3) */
    private static final int SEND_BUFFER_BYTES = 2 * 1024 * 1024;

    private final Lobby lobby;
    private final ObjectMapper json;
    private final Timers timers;
    private final long pingMs;
    private final long helloTimeoutMs;
    private final ConnectionLimiter limiter;
    private final MessageAssembler.Budget budget;

    /** pingMs마다 ping 프레임으로 핑을 잰다 (29 §3). 연결 제한 없음, hello 10초 */
    public GameSocketHandler(Lobby lobby, ObjectMapper json, Timers timers, long pingMs) {
        this(lobby, json, timers, pingMs, 10_000, new ConnectionLimiter(0, 0), WsConfig.ASSEMBLY_BUDGET_CHARS);
    }

    /** helloTimeoutMs 0이면 hello를 기다리지 않는다 */
    public GameSocketHandler(Lobby lobby, ObjectMapper json, Timers timers, long pingMs, long helloTimeoutMs,
            ConnectionLimiter limiter, long assemblyBudgetChars) {
        this.lobby = lobby;
        this.json = json;
        this.timers = timers;
        this.pingMs = pingMs;
        this.helloTimeoutMs = helloTimeoutMs;
        this.limiter = limiter;
        this.budget = new MessageAssembler.Budget(assemblyBudgetChars);
    }

    private final class SocketClient implements Client {
        private final WebSocketSession session;
        final RttMeter rtt = new RttMeter();
        private final String ip;
        /** ping 고리를 시작했나 (hello 뒤, 287 §1-2) */
        volatile boolean pinging;

        SocketClient(WebSocketSession raw, String ip) {
            this.session = new ConcurrentWebSocketSessionDecorator(raw, SEND_TIME_LIMIT_MS, SEND_BUFFER_BYTES);
            this.ip = ip;
        }

        @Override
        public String ip() {
            return ip;
        }

        @Override
        public void close(int code, String reason) {
            closeWith(new CloseStatus(code, reason));
        }

        @Override
        public void send(Map<String, Object> msg) {
            if (!session.isOpen()) {
                return;
            }
            try {
                session.sendMessage(new TextMessage(json.writeValueAsString(msg)));
            } catch (IOException | RuntimeException e) {
                // 느리거나 망가진 세션은 닫는다: 보낸 쪽(멀쩡한 세션)으로 예외가 번지지 않게 (25 §2)
                log.debug("send failed: {}", e.toString());
                closeWith(CloseStatus.SESSION_NOT_RELIABLE);
            }
        }

        private void closeWith(CloseStatus status) {
            try {
                session.close(status);
            } catch (IOException | RuntimeException e) {
                log.debug("close failed: {}", e.toString());
            }
        }

        @Override
        public int rttMs() {
            return rtt.rttMs();
        }

        /** ping 한 번 보내고 다음을 건다. 닫힌 세션이면 멈춘다. */
        void pingLoop() {
            if (!session.isOpen()) {
                return;
            }
            try {
                session.sendMessage(new PingMessage(ByteBuffer.wrap(rtt.ping(System.nanoTime()))));
            } catch (IOException | RuntimeException e) {
                log.debug("ping failed: {}", e.toString());
                closeWith(CloseStatus.SESSION_NOT_RELIABLE);
                return;
            }
            timers.schedule(this::pingLoop, pingMs);
        }

        @Override
        public void close() {
            try {
                session.close();
            } catch (IOException e) {
                log.debug("close failed: {}", e.toString());
            }
        }
    }

    /** 받기 버퍼(64KB)보다 큰 메시지는 조각으로 받아 잇는다 (209 §2) */
    @Override
    public boolean supportsPartialMessages() {
        return true;
    }

    @Override
    public void afterConnectionEstablished(WebSocketSession session) {
        String ip = (String) session.getAttributes().get(ConnectionGate.IP);
        if (!limiter.acquire(ip)) {
            close(session, CloseStatus.SERVICE_OVERLOAD); // 악수 뒤 사이에 꽉 참 (1013)
            return;
        }
        session.getAttributes().put(COUNTED, Boolean.TRUE);
        SocketClient c = new SocketClient(session, ip);
        session.getAttributes().put(CLIENT, c);
        session.getAttributes().put(PARTS, new MessageAssembler(budget));
        if (helloTimeoutMs > 0) {
            timers.schedule(() -> {
                if (session.isOpen() && !lobby.greeted(c)) {
                    c.close(CloseStatus.POLICY_VIOLATION.getCode(), "hello timeout"); // 287 §1-2
                }
            }, helloTimeoutMs);
        }
    }

    @Override
    protected void handlePongMessage(WebSocketSession session, PongMessage message) {
        if (session.getAttributes().get(CLIENT) instanceof SocketClient c) {
            ByteBuffer b = message.getPayload().duplicate();
            byte[] bytes = new byte[b.remaining()];
            b.get(bytes);
            c.rtt.pong(bytes, System.nanoTime());
        }
    }

    @Override
    protected void handleTextMessage(WebSocketSession session, TextMessage message) {
        // 서버가 닫은 연결(1009·보내기 실패)도 Tomcat은 상대 닫기 프레임까지 계속 읽는다.
        // 그 메시지가 로비에 가면 disconnected 뒤라 연결이 다시 등록돼 남는다 (209 최종 리뷰 I1)
        if (!session.isOpen()) {
            return;
        }
        if (!(session.getAttributes().get(CLIENT) instanceof SocketClient c)) {
            return;
        }
        String text;
        try {
            int max = lobby.trusted(c) ? WsConfig.MAX_MESSAGE_BYTES : WsConfig.SMALL_MESSAGE_CHARS; // 287 §1-1
            text = ((MessageAssembler) session.getAttributes().get(PARTS)).add(message.getPayload(), message.isLast(),
                    max);
        } catch (MessageAssembler.TooBig e) {
            close(session, CloseStatus.TOO_BIG_TO_PROCESS);
            return;
        } catch (MessageAssembler.Busy e) {
            log.warn("assembly budget exhausted, connection closed");
            close(session, CloseStatus.SERVICE_OVERLOAD);
            return;
        }
        if (text == null) {
            return;
        }
        JsonNode m;
        try {
            m = json.readTree(text);
        } catch (JacksonException e) {
            lobby.handleInvalid(c); // 그 밖 통에서 센다 (287 §2-1)
            return;
        }
        lobby.handle(c, m);
        if (!c.pinging && lobby.greeted(c)) {
            c.pinging = true;
            c.pingLoop(); // hello 뒤에 시작 (287 §1-2)
        }
    }

    private static void close(WebSocketSession session, CloseStatus status) {
        try {
            session.close(status);
        } catch (IOException | RuntimeException e) {
            log.debug("close failed: {}", e.toString());
        }
    }

    @Override
    public void afterConnectionClosed(WebSocketSession session, CloseStatus status) {
        if (session.getAttributes().remove(COUNTED) != null) {
            limiter.release((String) session.getAttributes().get(ConnectionGate.IP));
        }
        if (session.getAttributes().get(PARTS) instanceof MessageAssembler a) {
            a.release();
        }
        Client c = (Client) session.getAttributes().get(CLIENT);
        if (c != null) {
            lobby.disconnected(c);
        }
    }

    /** 모으기 몫 남은 글자 (테스트) */
    long assemblyLeft() {
        return budget.left();
    }

    ConnectionLimiter limiter() {
        return limiter;
    }
}
