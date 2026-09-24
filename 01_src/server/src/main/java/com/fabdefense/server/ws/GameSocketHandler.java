package com.fabdefense.server.ws;

import com.fabdefense.server.game.Client;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.Messages;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.socket.CloseStatus;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.ConcurrentWebSocketSessionDecorator;
import org.springframework.web.socket.handler.TextWebSocketHandler;

/** WebSocket 세션 ↔ Client. 텍스트 프레임 하나 = JSON 메시지 하나 (구현사항 25 §4). */
public class GameSocketHandler extends TextWebSocketHandler {
    private static final Logger log = LoggerFactory.getLogger(GameSocketHandler.class);
    private static final String CLIENT = "client";
    /** 느린 상대에게 보내기가 쌓일 수 있는 한도 */
    private static final int SEND_TIME_LIMIT_MS = 5000;
    /** 스냅샷(최대 1MB) + 모아 둔 릴레이가 한 번에 쌓일 수 있다 (27 §3) */
    private static final int SEND_BUFFER_BYTES = 2 * 1024 * 1024;

    private final Lobby lobby;
    private final ObjectMapper json;

    public GameSocketHandler(Lobby lobby, ObjectMapper json) {
        this.lobby = lobby;
        this.json = json;
    }

    private final class SocketClient implements Client {
        private final WebSocketSession session;

        SocketClient(WebSocketSession raw) {
            this.session = new ConcurrentWebSocketSessionDecorator(raw, SEND_TIME_LIMIT_MS, SEND_BUFFER_BYTES);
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
        public void close() {
            try {
                session.close();
            } catch (IOException e) {
                log.debug("close failed: {}", e.toString());
            }
        }
    }

    @Override
    public void afterConnectionEstablished(WebSocketSession session) {
        session.getAttributes().put(CLIENT, new SocketClient(session));
    }

    @Override
    protected void handleTextMessage(WebSocketSession session, TextMessage message) {
        Client c = (Client) session.getAttributes().get(CLIENT);
        JsonNode m;
        try {
            m = json.readTree(message.getPayload());
        } catch (JacksonException e) {
            c.send(Messages.error("BAD_REQUEST"));
            return;
        }
        lobby.handle(c, m);
    }

    @Override
    public void afterConnectionClosed(WebSocketSession session, CloseStatus status) {
        Client c = (Client) session.getAttributes().get(CLIENT);
        if (c != null) {
            lobby.disconnected(c);
        }
    }
}
