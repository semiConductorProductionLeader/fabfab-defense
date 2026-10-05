package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.net.ServerSocket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** 258 §3: 실제 서버에 관리 포트를 열어 — /admin/**만, 페이지는 관리 포트에서만, 선택지·우편은 토큰까지 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:admin_port;DB_CLOSE_DELAY=-1", "admin.token=" + AdminPortHttpTest.TOKEN})
class AdminPortHttpTest {
    /** 관리 포트는 32자 이상 토큰이어야 열린다 (305 §6) */
    static final String TOKEN = "port-token-0123456789abcdef0123456789";
    static final int ADMIN_PORT = freePort();

    @DynamicPropertySource
    static void props(DynamicPropertyRegistry r) {
        r.add("admin.port", () -> ADMIN_PORT);
    }

    static int freePort() {
        try (ServerSocket s = new ServerSocket(0)) {
            return s.getLocalPort();
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    @LocalServerPort
    int port;

    static final HttpClient HTTP = HttpClient.newHttpClient();

    HttpResponse<String> call(int p, String method, String path, String token, String body) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + p + path))
                .method(method, body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        if (token != null) {
            b.header(AdminGuard.HEADER, token);
        }
        if (body != null) {
            b.header("Content-Type", "application/json");
        }
        return HTTP.send(b.build(), HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void pageOnlyOnAdminPort() throws Exception {
        var page = call(ADMIN_PORT, "GET", "/admin/", null, null);
        assertEquals(200, page.statusCode());
        assertTrue(page.body().contains("팹팹 디펜스 운영자"));
        assertTrue(page.headers().firstValue("Content-Type").orElse("").startsWith("text/html"));
        assertEquals("no-store", page.headers().firstValue("Cache-Control").orElse(""));
        assertTrue(page.headers().firstValue("Content-Security-Policy").orElse("").contains("script-src 'sha256-"));
        assertEquals(200, call(ADMIN_PORT, "GET", "/admin", null, null).statusCode());
        // 8080 쪽은 루프백·토큰이 있어도 페이지 없음
        assertEquals(404, call(port, "GET", "/admin/", TOKEN, null).statusCode());
        assertEquals(404, call(port, "GET", "/admin", null, null).statusCode());
    }

    @Test
    void adminPortServesOnlyAdminPaths() throws Exception {
        assertEquals(404, call(ADMIN_PORT, "GET", "/healthz", null, null).statusCode());
        assertEquals(404, call(ADMIN_PORT, "GET", "/readyz", null, null).statusCode());
        assertEquals(404, call(ADMIN_PORT, "GET", "/ws", null, null).statusCode());
        assertEquals(404, call(ADMIN_PORT, "GET", "/nope", null, null).statusCode());
        assertEquals(404, call(ADMIN_PORT, "GET", "/", null, null).statusCode());
        // 기본 포트는 그대로
        assertEquals(200, call(port, "GET", "/healthz", null, null).statusCode());
        // 관리 경로의 오류 답(405·400)은 오류 디스패치에서 404로 덮지 않는다 (최종 리뷰)
        assertEquals(405, call(ADMIN_PORT, "PUT", "/admin/mail", TOKEN, "{}").statusCode());
        assertEquals(400, call(ADMIN_PORT, "GET", "/admin/purchases", TOKEN, null).statusCode());
        var refunds = call(ADMIN_PORT, "GET", "/admin/purchases/refunds", TOKEN, null);
        assertEquals(200, refunds.statusCode(), "최근 회수 (268)");
        assertTrue(refunds.body().contains("\"purchases\""));
    }

    @Test
    void optionsNeedToken() throws Exception {
        assertEquals(403, call(ADMIN_PORT, "GET", "/admin/mail/options", null, null).statusCode());
        assertEquals(403, call(ADMIN_PORT, "GET", "/admin/mail/options", "wrong", null).statusCode());
        var o = call(ADMIN_PORT, "GET", "/admin/mail/options", TOKEN, null);
        assertEquals(200, o.statusCode(), o.body());
        assertTrue(o.body().contains("\"id\":\"normal\""), o.body());
        assertTrue(o.body().contains("일반 상자"), o.body());
        assertTrue(o.body().contains("\"max_items\":10"), o.body());
        assertEquals(7, o.body().split("\"id\":\"", -1).length - 1 - 3, "설비 7 (상자 3 빼고)");
        assertTrue(o.body().contains("{\"grade\":4,\"name\":\"전설\"}") || o.body().contains("\"name\":\"전설\",\"grade\":4"), o.body());
        // 보호는 포트와 상관없이 같다: 8080 + 루프백 + 토큰이면 된다
        assertEquals(200, call(port, "GET", "/admin/mail/options", TOKEN, null).statusCode());
    }

    /** 295: 진행 프리셋도 같은 보호 — 관리 포트 + 토큰. 클래스패스 presets.json을 읽어 6개 */
    @Test
    void progressPresetsOverAdminPort() throws Exception {
        assertEquals(403, call(ADMIN_PORT, "GET", "/admin/progress/presets", null, null).statusCode());
        var o = call(ADMIN_PORT, "GET", "/admin/progress/presets", TOKEN, null);
        assertEquals(200, o.statusCode(), o.body());
        assertTrue(o.body().contains("\"name\":\"payer_d90\""), o.body());
        assertEquals(404, call(ADMIN_PORT, "GET", "/admin/progress/ABCDEFGHJK", TOKEN, null).statusCode());
        assertEquals(400, call(ADMIN_PORT, "POST", "/admin/progress/ABCDEFGHJK/reset", TOKEN, "{}").statusCode());
    }

    @Test
    void sendListDeleteOverAdminPort() throws Exception {
        String body = "{\"to\":\"*\",\"title\":{\"ko\":\"관리 포트\"},\"body\":{\"ko\":\"b\"},"
                + "\"items\":[{\"kind\":\"box\",\"id\":\"rare\"}],\"days\":0}";
        assertEquals(403, call(ADMIN_PORT, "POST", "/admin/mail", null, body).statusCode());
        var sent = call(ADMIN_PORT, "POST", "/admin/mail", TOKEN, body);
        assertEquals(200, sent.statusCode(), sent.body());
        String id = sent.body().replaceAll(".*\"id\":\"(m\\d+)\".*", "$1");
        var list = call(ADMIN_PORT, "GET", "/admin/mail", TOKEN, null);
        assertTrue(list.body().contains(id), list.body());
        assertEquals(200, call(ADMIN_PORT, "DELETE", "/admin/mail/" + id, TOKEN, null).statusCode());
        assertEquals(404, call(ADMIN_PORT, "DELETE", "/admin/mail/" + id, TOKEN, null).statusCode());
        // 드레인 상태도 같은 보호로 된다
        assertEquals(200, call(ADMIN_PORT, "GET", "/admin/drain", TOKEN, null).statusCode());
    }
}
