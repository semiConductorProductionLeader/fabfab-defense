package com.fabdefense.loadtest;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.WebSocket;
import java.time.Duration;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionStage;
import java.util.function.Consumer;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 봇 연결 하나 (207 §2). JDK WebSocket은 보내기가 한 번에 하나라 앞 보내기에 이어 붙인다.
 * 서버의 ping 프레임에는 JDK가 pong을 돌려준다 (29 §3 핑 측정).
 */
final class BotClient implements WebSocket.Listener {
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final Consumer<JsonNode> onMessage;
    private final Runnable onClosed;
    private final StringBuilder part = new StringBuilder();
    private WebSocket ws;
    private CompletableFuture<?> sending = CompletableFuture.completedFuture(null);
    private volatile boolean closed;

    private BotClient(Consumer<JsonNode> onMessage, Runnable onClosed) {
        this.onMessage = onMessage;
        this.onClosed = onClosed;
    }

    static final Duration CONNECT_TIMEOUT = Duration.ofSeconds(10);

    /** 연결. 실패하면 예외로 끝나는 future */
    static CompletableFuture<BotClient> connect(HttpClient http, URI url, Consumer<JsonNode> onMessage, Runnable onClosed) {
        BotClient c = new BotClient(onMessage, onClosed);
        return http.newWebSocketBuilder().connectTimeout(CONNECT_TIMEOUT).buildAsync(url, c).thenApply(ws -> {
            c.ws = ws;
            return c;
        });
    }

    synchronized void send(Map<String, Object> msg) {
        if (closed) {
            return;
        }
        String text = JSON.writeValueAsString(msg);
        sending = sending.thenCompose(x -> ws.sendText(text, true)).exceptionally(e -> {
            markClosed();
            return null;
        });
    }

    boolean isClosed() {
        return closed;
    }

    /** 보내던 것을 마치고 닫는다 */
    synchronized void close() {
        if (ws == null) {
            return;
        }
        sending.thenCompose(x -> ws.sendClose(WebSocket.NORMAL_CLOSURE, "bye")).exceptionally(e -> null);
        closed = true;
    }

    /** 보내기·받기 모두 닫혔다 (서버가 닫기에 답했거나 abort) */
    boolean fullyClosed() {
        return ws != null && ws.isInputClosed() && ws.isOutputClosed();
    }

    /** 바로 끊는다 (제한 시간) */
    void abort() {
        closed = true;
        if (ws != null) {
            ws.abort();
        }
    }

    @Override
    public CompletionStage<?> onText(WebSocket w, CharSequence data, boolean last) {
        part.append(data);
        if (last) {
            String text = part.toString();
            part.setLength(0);
            onMessage.accept(JSON.readTree(text));
        }
        w.request(1);
        return null;
    }

    @Override
    public CompletionStage<?> onClose(WebSocket w, int status, String reason) {
        markClosed();
        return null;
    }

    @Override
    public void onError(WebSocket w, Throwable error) {
        markClosed();
    }

    private void markClosed() {
        boolean was = closed;
        closed = true;
        if (!was) {
            onClosed.run();
        }
    }
}
