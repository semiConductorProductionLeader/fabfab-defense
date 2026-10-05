package com.fabdefense.server.admin;

import jakarta.servlet.http.HttpServletRequest;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

/**
 * 관리자 요청 보호 한 곳 (구현사항 258 §3-2, 179 §3을 바꿈). 우편·계정 삭제·결제·드레인·선택지가 같이 쓴다.
 * 1) 토큰 설정이 비면 404 2) 루프백에서 왔거나 관리 포트로 왔어야 한다 3) X-Admin-Token이 같아야 한다 (시간이 일정한 비교).
 * 2·3이 아니면 403.
 */
public final class AdminGuard {
    public static final String HEADER = "X-Admin-Token";

    private final byte[] token;
    private final int adminPort;

    public AdminGuard(AdminProperties props) {
        this.token = props.token() == null ? new byte[0] : props.token().getBytes(StandardCharsets.UTF_8);
        this.adminPort = props.port();
    }

    public boolean enabled() {
        return token.length > 0;
    }

    /** 관리 포트(켜져 있을 때)로 온 요청인가. 받은 소켓의 로컬 포트라 헤더로 바꿀 수 없다 */
    public boolean onAdminPort(HttpServletRequest req) {
        return adminPort > 0 && req.getLocalPort() == adminPort;
    }

    /** null = 통과 */
    public ResponseEntity<Map<String, Object>> deny(HttpServletRequest req) {
        if (!enabled()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).build();
        }
        return authorized(req) ? null : ResponseEntity.status(HttpStatus.FORBIDDEN).build();
    }

    /** 토큰이 켜져 있고, 루프백·관리 포트로 왔고, 토큰이 같은가 (deny가 null인 것과 같다 — 운영 기록 305 §3-2) */
    public boolean authorized(HttpServletRequest req) {
        if (!enabled()) {
            return false;
        }
        String given = req.getHeader(HEADER);
        boolean from = loopback(req.getRemoteAddr()) || onAdminPort(req);
        return from && given != null && MessageDigest.isEqual(token, given.getBytes(StandardCharsets.UTF_8));
    }

    /** 토큰 지문: SHA-256(토큰) 앞 12자 16진 (305 §3-1). 토큰이 비면 "" */
    public String fingerprint() {
        if (!enabled()) {
            return "";
        }
        try {
            byte[] h = MessageDigest.getInstance("SHA-256").digest(token);
            return HexFormat.of().formatHex(h).substring(0, 12);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    /**
     * 주의: server.forward-headers-strategy를 켜면(RemoteIpValve) 사설 대역 홉의 X-Forwarded-For로 getRemoteAddr가 127.0.0.1이 될 수 있다.
     * 지금은 끔 — 켜려면 이 검사를 다시 본다. 관리 포트 검사(getLocalPort)는 헤더로 바뀌지 않는다.
     */
    static boolean loopback(String addr) {
        if (addr == null || addr.isEmpty()) {
            return false;
        }
        try {
            // 숫자 주소만 (이름 조회를 하지 않는다)
            if (!addr.matches("[0-9a-fA-F:.%]+")) {
                return false;
            }
            return InetAddress.getByName(addr).isLoopbackAddress();
        } catch (UnknownHostException e) {
            return false;
        }
    }
}
