package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.AccountStore;
import java.io.IOException;
import java.net.ServerSocket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** 305 §3: 실제 서버 — 운영자 바꾸는 요청이 admin_audit에 남고, GET·틀린 토큰은 안 남고, /admin/actions로 읽는다 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:admin_actions_it;DB_CLOSE_DELAY=-1",
                "admin.token=" + AdminActionHttpTest.TOKEN})
class AdminActionHttpTest {
    static final String TOKEN = "actions-token-0123456789abcdef0123456789";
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
    @Autowired
    AdminActionLog log;
    @Autowired
    AccountStore accounts;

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

    static String fp(String token) throws Exception {
        byte[] h = MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8));
        return HexFormat.of().formatHex(h).substring(0, 12);
    }

    List<AdminActionLog.Row> newest(int n) {
        return log.list(null, n);
    }

    /** 처리한 뒤(afterCompletion)에 쓰므로 답을 받은 직후엔 아직일 수 있다 — 잠깐 기다린다 */
    long waitCount(long want) throws InterruptedException {
        long n = 0;
        for (int i = 0; i < 100; i++) {
            n = log.list(null, AdminActionLog.MAX_LIST).size();
            if (n >= want) {
                return n;
            }
            Thread.sleep(20);
        }
        return n;
    }

    @Test
    void writesAreRecordedReadsAndDeniedAreNot() throws Exception {
        long before = log.list(null, AdminActionLog.MAX_LIST).size();
        String mail = "{\"to\":\"*\",\"title\":{\"ko\":\"점검 보상\"},\"body\":{\"ko\":\"b\"},"
                + "\"items\":[{\"kind\":\"gold\",\"amount\":5},{\"kind\":\"box\",\"id\":\"rare\"}],\"days\":3}";
        // 틀린 토큰·GET은 남지 않는다
        assertEquals(403, call(ADMIN_PORT, "POST", "/admin/mail", "wrong", mail).statusCode());
        assertEquals(403, call(port, "POST", "/admin/drain", null, null).statusCode());
        assertEquals(200, call(port, "GET", "/admin/drain", TOKEN, null).statusCode());
        assertEquals(200, call(ADMIN_PORT, "GET", "/admin/mail", TOKEN, null).statusCode());
        Thread.sleep(100);
        assertEquals(before, log.list(null, AdminActionLog.MAX_LIST).size(), "GET·거부는 안 남음");

        // 우편 보내기 (관리 포트)
        var sent = call(ADMIN_PORT, "POST", "/admin/mail", TOKEN, mail);
        assertEquals(200, sent.statusCode(), sent.body());
        waitCount(before + 1);
        AdminActionLog.Row m = newest(1).get(0);
        assertEquals("mail.send", m.action());
        assertEquals("all", m.target());
        assertEquals(200, m.status());
        assertEquals("port", m.via());
        assertEquals("127.0.0.1", m.ip());
        assertEquals("POST", m.method());
        assertEquals("/admin/mail", m.path());
        assertEquals(fp(TOKEN), m.actor());
        assertTrue(m.detail().contains("title=점검 보상"), m.detail());
        assertTrue(m.detail().contains("gold×5") && m.detail().contains("box rare"), m.detail());
        assertTrue(m.detail().contains("days=3"), m.detail());
        assertTrue(!m.detail().contains(TOKEN), "토큰은 적지 않는다");

        // 없는 계정 지우기 (루프백) → 404도 남는다
        assertEquals(404, call(port, "DELETE", "/admin/accounts/ABCDEFGHJK", TOKEN, null).statusCode());
        waitCount(before + 2);
        AdminActionLog.Row d = newest(1).get(0);
        assertEquals("account.delete", d.action());
        assertEquals("ABCDEFGHJK", d.target());
        assertEquals(404, d.status());
        assertEquals("local", d.via());
        assertEquals(fp(TOKEN), d.actor());

        // 있는 계정 지우기 → 200
        accounts.createAccount("BCDEFGHJKM", "h", 1);
        assertEquals(200, call(port, "DELETE", "/admin/accounts/BCDEFGHJKM", TOKEN, null).statusCode());
        waitCount(before + 3);
        assertEquals("BCDEFGHJKM", newest(1).get(0).target());
        assertEquals(200, newest(1).get(0).status());

        // 드레인 시작·끝
        assertEquals(200, call(port, "POST", "/admin/drain", TOKEN, null).statusCode());
        assertEquals(200, call(port, "DELETE", "/admin/drain", TOKEN, null).statusCode());
        waitCount(before + 5);
        List<AdminActionLog.Row> two = newest(2);
        assertEquals("drain.stop", two.get(0).action());
        assertEquals("drain.start", two.get(1).action());
        assertEquals(200, two.get(1).status());
        assertEquals(before + 5, log.list(null, AdminActionLog.MAX_LIST).size());
    }

    @Test
    void actionsListPagesAndNeedsToken() throws Exception {
        assertEquals(403, call(port, "GET", "/admin/actions", null, null).statusCode());
        assertEquals(403, call(ADMIN_PORT, "GET", "/admin/actions", "wrong", null).statusCode());
        for (int i = 1; i <= 3; i++) {
            log.write(new AdminActionLog.Row(0, 5000 + i, "n1", "abc", "port", "127.0.0.1", "POST", "/admin/x",
                    "page." + i, "t" + i, "d" + i, 200));
        }
        var r = call(ADMIN_PORT, "GET", "/admin/actions?limit=2", TOKEN, null);
        assertEquals(200, r.statusCode(), r.body());
        JsonNode j = JsonMapper.builder().build().readTree(r.body());
        assertEquals(2, j.get("rows").size());
        JsonNode top = j.get("rows").get(0);
        assertEquals("page.3", top.get("action").asString());
        for (String k : List.of("id", "at_ms", "node", "actor", "via", "ip", "method", "path", "action", "target",
                "detail", "status")) {
            assertTrue(top.has(k), k);
        }
        assertEquals(5003, top.get("at_ms").asLong());
        long next = j.get("next_before").asLong();
        assertEquals(j.get("rows").get(1).get("id").asLong(), next);
        var r2 = call(port, "GET", "/admin/actions?limit=2&before=" + next, TOKEN, null);
        JsonNode j2 = JsonMapper.builder().build().readTree(r2.body());
        assertEquals("page.1", j2.get("rows").get(0).get("action").asString());
        // 끝 쪽: 덜 차면 next_before null
        var all = call(port, "GET", "/admin/actions?limit=200", TOKEN, null);
        JsonNode ja = JsonMapper.builder().build().readTree(all.body());
        assertTrue(ja.get("rows").size() < 200);
        assertTrue(ja.get("next_before").isNull());
    }
}
