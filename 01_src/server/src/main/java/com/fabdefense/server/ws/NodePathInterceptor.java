package com.fabdefense.server.ws;

import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.web.socket.WebSocketHandler;
import org.springframework.web.socket.server.HandshakeInterceptor;

/**
 * /ws/n/<노드> 악수 검사 (구현사항 248 §4-2): 자기 노드 이름이 아니면 404로 거절한다
 * (게이트웨이 설정이 틀려 다른 노드로 오면 곧바로 드러나게). 한 대 모드(nodeId null)는 /ws/n/* 를 모두 거절. /ws는 그대로.
 */
public final class NodePathInterceptor implements HandshakeInterceptor {
    static final String PREFIX = "/ws/n/";
    private final String nodeId;

    public NodePathInterceptor(String nodeId) {
        this.nodeId = nodeId;
    }

    /** 이 경로로 온 악수를 받나 */
    boolean accepts(String path) {
        if (path == null || !path.startsWith(PREFIX)) {
            return true;
        }
        return nodeId != null && path.substring(PREFIX.length()).equals(nodeId);
    }

    @Override
    public boolean beforeHandshake(ServerHttpRequest request, ServerHttpResponse response, WebSocketHandler handler,
            Map<String, Object> attributes) {
        if (accepts(request.getURI().getPath())) {
            return true;
        }
        response.setStatusCode(HttpStatus.NOT_FOUND);
        return false;
    }

    @Override
    public void afterHandshake(ServerHttpRequest request, ServerHttpResponse response, WebSocketHandler handler,
            Exception exception) {
    }
}
