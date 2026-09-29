package com.fabdefense.server.admin;

import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Base64;
import org.springframework.core.io.ClassPathResource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 운영자 페이지 (구현사항 258 §3-4): 관리 포트로 온 요청이고 토큰이 설정되어 있을 때만 준다 (아니면 404, 8080은 루프백이어도 404).
 * 주소 열기는 헤더를 실을 수 없어 토큰을 묻지 않는다 — 페이지에는 비밀이 없고 데이터는 토큰이 필요한 API로 받는다.
 * CSP는 인라인 스크립트 하나의 해시만 받는다 (파일을 읽을 때 계산).
 */
@RestController
public class AdminPageController {
    static final String RESOURCE = "admin/index.html";

    private final AdminGuard guard;
    private final String html;
    private final String csp;

    public AdminPageController(AdminProperties props) {
        this.guard = new AdminGuard(props);
        this.html = read();
        this.csp = "default-src 'none'; script-src '" + scriptHash(html) + "'; style-src 'unsafe-inline'; "
                + "connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
    }

    @GetMapping({"/admin", "/admin/"})
    public ResponseEntity<String> page(HttpServletRequest req) {
        if (!guard.enabled() || !guard.onAdminPort(req)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).build();
        }
        return ResponseEntity.ok()
                .contentType(new MediaType(MediaType.TEXT_HTML, StandardCharsets.UTF_8))
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .header("X-Content-Type-Options", "nosniff")
                .header("Referrer-Policy", "no-referrer")
                .header("X-Frame-Options", "DENY")
                .header("Content-Security-Policy", csp)
                .body(html);
    }

    String csp() {
        return csp;
    }

    private static String read() {
        try (InputStream in = new ClassPathResource(RESOURCE).getInputStream()) {
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** 페이지의 인라인 스크립트(하나) 내용의 'sha256-…' */
    static String scriptHash(String html) {
        int open = html.indexOf("<script>");
        int close = html.indexOf("</script>", open);
        if (open < 0 || close < 0 || html.indexOf("<script", open + 1) >= 0) {
            throw new IllegalStateException("admin page needs exactly one inline <script>");
        }
        String body = html.substring(open + "<script>".length(), close);
        try {
            byte[] d = MessageDigest.getInstance("SHA-256").digest(body.getBytes(StandardCharsets.UTF_8));
            return "sha256-" + Base64.getEncoder().encodeToString(d);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
