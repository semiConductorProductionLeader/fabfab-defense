package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.web.servlet.HandlerMapping;

/** 305 §3-2: 인터셉터 — 바꾸는 요청만, 토큰이 맞을 때만, 이름이 없으면 'METHOD 경로틀', 표 쓰기 실패는 삼킨다 */
class AdminActionInterceptorTest {
    static final String TOKEN = "interceptor-token-0123456789abcdef";
    static final int ADMIN = 18082;
    static int db;

    AdminActionLog store;
    AdminActionInterceptor it;

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:adminactionit" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        store = new AdminActionLog(h2);
        it = new AdminActionInterceptor(store, new AdminGuard(new AdminProperties(TOKEN, ADMIN)), "n1", () -> 777L);
    }

    static MockHttpServletRequest req(String method, String path, String addr, int localPort, String token) {
        MockHttpServletRequest r = new MockHttpServletRequest(method, path);
        r.setServletPath(path);
        r.setRemoteAddr(addr);
        r.setLocalPort(localPort);
        if (token != null) {
            r.addHeader(AdminGuard.HEADER, token);
        }
        return r;
    }

    static MockHttpServletResponse res(int status) {
        MockHttpServletResponse r = new MockHttpServletResponse();
        r.setStatus(status);
        return r;
    }

    static String fp(String token) throws Exception {
        byte[] h = MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8));
        return HexFormat.of().formatHex(h).substring(0, 12);
    }

    @Test
    void writesNotedActionWithFingerprint() throws Exception {
        MockHttpServletRequest r = req("DELETE", "/admin/accounts/ABCDEFGHJK", "127.0.0.1", 8080, TOKEN);
        AdminActions.note(r, "account.delete", "ABCDEFGHJK", "");
        it.afterCompletion(r, res(404), null, null);
        List<AdminActionLog.Row> rows = store.list(null, 10);
        assertEquals(1, rows.size());
        AdminActionLog.Row a = rows.get(0);
        assertEquals(777L, a.atMs());
        assertEquals("n1", a.node());
        assertEquals(fp(TOKEN), a.actor());
        assertEquals("local", a.via());
        assertEquals("127.0.0.1", a.ip());
        assertEquals("DELETE", a.method());
        assertEquals("/admin/accounts/ABCDEFGHJK", a.path());
        assertEquals("account.delete", a.action());
        assertEquals("ABCDEFGHJK", a.target());
        assertEquals(404, a.status());
    }

    @Test
    void fallbackActionIsMethodAndPattern() {
        MockHttpServletRequest r = req("POST", "/admin/new/42", "10.0.0.9", ADMIN, TOKEN);
        r.setAttribute(HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE, "/admin/new/{id}");
        it.afterCompletion(r, res(200), null, null);
        MockHttpServletRequest r2 = req("PUT", "/admin/other", "10.0.0.9", ADMIN, TOKEN);
        it.afterCompletion(r2, res(200), null, new IllegalStateException("x"));
        List<AdminActionLog.Row> rows = store.list(null, 10);
        assertEquals("PUT /admin/other", rows.get(0).action(), "경로틀이 없으면 경로");
        assertEquals(500, rows.get(0).status(), "처리 중 예외");
        assertEquals("POST /admin/new/{id}", rows.get(1).action());
        assertEquals("port", rows.get(1).via());
        assertEquals("", rows.get(1).target());
    }

    @Test
    void skipsReadsAndDenied() {
        it.afterCompletion(req("GET", "/admin/drain", "127.0.0.1", 8080, TOKEN), res(200), null, null);
        it.afterCompletion(req("POST", "/admin/drain", "127.0.0.1", 8080, "wrong"), res(403), null, null);
        it.afterCompletion(req("POST", "/admin/drain", "10.0.0.5", 8080, TOKEN), res(403), null, null);
        var off = new AdminActionInterceptor(store, new AdminGuard(new AdminProperties("")), "", () -> 1L);
        off.afterCompletion(req("POST", "/admin/drain", "127.0.0.1", 8080, TOKEN), res(404), null, null);
        assertTrue(store.list(null, 10).isEmpty());
    }

    @Test
    void storeFailureDoesNotThrow() {
        AdminActionLog broken = new AdminActionLog(h2()) {
            @Override
            public void write(Row r) {
                throw new IllegalStateException("db down");
            }
        };
        var bad = new AdminActionInterceptor(broken, new AdminGuard(new AdminProperties(TOKEN)), "", () -> 1L);
        MockHttpServletResponse res = res(200);
        assertDoesNotThrow(() -> bad.afterCompletion(req("POST", "/admin/drain", "127.0.0.1", 8080, TOKEN), res,
                null, null));
        assertEquals(200, res.getStatus(), "답은 그대로");
    }

    static JdbcDataSource h2() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:adminactionbroken" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        return h2;
    }
}
