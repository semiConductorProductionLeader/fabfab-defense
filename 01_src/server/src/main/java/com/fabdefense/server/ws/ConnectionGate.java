package com.fabdefense.server.ws;

import com.fabdefense.server.ops.ClientIp;
import java.net.InetSocketAddress;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.web.socket.WebSocketHandler;
import org.springframework.web.socket.server.HandshakeInterceptor;

/**
 * 악수 앞 연결 수 검사 (287 §1-3): 사용자 IP(ClientIp.key)를 세션 속성에 싣고, 이미 꽉 찼으면 업그레이드하지 않는다
 * — IP 429, 전체 503. 진짜 세기는 GameSocketHandler.afterConnectionEstablished.
 */
public final class ConnectionGate implements HandshakeInterceptor {
    /** 세션 속성: 제한 열쇠 IP */
    public static final String IP = "ip";

    private final ConnectionLimiter limiter;

    public ConnectionGate(ConnectionLimiter limiter) {
        this.limiter = limiter;
    }

    static String ipOf(ServerHttpRequest request) {
        InetSocketAddress remote = request.getRemoteAddress();
        String addr = remote == null || remote.getAddress() == null ? null : remote.getAddress().getHostAddress();
        return ClientIp.key(addr, request.getHeaders().getFirst("X-Forwarded-For"));
    }

    @Override
    public boolean beforeHandshake(ServerHttpRequest request, ServerHttpResponse response, WebSocketHandler handler,
            Map<String, Object> attributes) {
        String ip = ipOf(request);
        attributes.put(IP, ip);
        switch (limiter.full(ip)) {
            case IP -> {
                response.setStatusCode(HttpStatus.TOO_MANY_REQUESTS);
                return false;
            }
            case TOTAL -> {
                response.setStatusCode(HttpStatus.SERVICE_UNAVAILABLE);
                return false;
            }
            default -> {
                return true;
            }
        }
    }

    @Override
    public void afterHandshake(ServerHttpRequest request, ServerHttpResponse response, WebSocketHandler handler,
            Exception exception) {
    }
}
