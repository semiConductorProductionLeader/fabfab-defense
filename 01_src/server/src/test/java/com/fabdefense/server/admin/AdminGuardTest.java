package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.MetaData;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

/** 258 §3-2: 보호 한 곳 — 루프백 또는 관리 포트, 그리고 토큰. §3-1 커넥터 설정, §3-3 경로, §3-4 CSP 해시, §3-5 선택지 */
class AdminGuardTest {
    static final String TOKEN = "guard-token";
    static final int ADMIN = 18081;

    static MockHttpServletRequest req(String addr, int localPort, String token) {
        MockHttpServletRequest r = new MockHttpServletRequest();
        r.setRemoteAddr(addr);
        r.setLocalPort(localPort);
        if (token != null) {
            r.addHeader(AdminGuard.HEADER, token);
        }
        return r;
    }

    static Integer status(AdminGuard g, MockHttpServletRequest r) {
        var d = g.deny(r);
        return d == null ? null : d.getStatusCode().value();
    }

    @Test
    void noTokenConfiguredIs404Everywhere() {
        AdminGuard g = new AdminGuard(new AdminProperties("", ADMIN));
        assertEquals(404, status(g, req("127.0.0.1", 8080, "x")));
        assertEquals(404, status(g, req("172.17.0.1", ADMIN, "")));
    }

    @Test
    void loopbackStillNeedsToken() {
        AdminGuard g = new AdminGuard(new AdminProperties(TOKEN, ADMIN));
        assertNull(status(g, req("127.0.0.1", 8080, TOKEN)));
        assertNull(status(g, req("::1", 8080, TOKEN)));
        assertEquals(403, status(g, req("127.0.0.1", 8080, "wrong")));
        assertEquals(403, status(g, req("127.0.0.1", 8080, null)));
    }

    @Test
    void notLoopbackOnMainPortIsRejected() {
        AdminGuard g = new AdminGuard(new AdminProperties(TOKEN, ADMIN));
        // 게이트웨이(사설 IP)·도커 브리지에서 8080으로
        assertEquals(403, status(g, req("172.17.0.1", 8080, TOKEN)));
        assertEquals(403, status(g, req("10.0.0.5", 8080, TOKEN)));
    }

    @Test
    void adminPortAcceptsBridgeAddressWithToken() {
        AdminGuard g = new AdminGuard(new AdminProperties(TOKEN, ADMIN));
        // SSH 터널 → 호스트 127.0.0.1:8081 → 도커 공개 → 컨테이너가 보는 주소는 브리지 게이트웨이
        assertNull(status(g, req("172.17.0.1", ADMIN, TOKEN)));
        assertEquals(403, status(g, req("172.17.0.1", ADMIN, null)));
        assertEquals(403, status(g, req("172.17.0.1", ADMIN, "wrong")));
        assertTrue(g.onAdminPort(req("172.17.0.1", ADMIN, null)));
    }

    @Test
    void adminPortOffMeansLoopbackOnly() {
        AdminGuard g = new AdminGuard(new AdminProperties(TOKEN));
        assertFalse(g.onAdminPort(req("172.17.0.1", 0, TOKEN)), "끔(0)이면 받은 포트가 0이어도 관리 포트가 아니다");
        assertEquals(403, status(g, req("172.17.0.1", 0, TOKEN)));
        assertNull(status(g, req("127.0.0.1", 0, TOKEN)));
    }

    @Test
    void connectorSettings() {
        assertNull(AdminConnectorConfig.connector(0, 8080, LONG_TOKEN));
        assertEquals(8081, AdminConnectorConfig.connector(8081, 8080, LONG_TOKEN).getPort());
        assertThrows(IllegalStateException.class, () -> AdminConnectorConfig.connector(8080, 8080, LONG_TOKEN));
        assertThrows(IllegalStateException.class, () -> AdminConnectorConfig.connector(70000, 8080, LONG_TOKEN));
        assertThrows(IllegalStateException.class, () -> AdminConnectorConfig.connector(-1, 8080, LONG_TOKEN));
    }

    static final String LONG_TOKEN = "0123456789abcdef0123456789abcdef"; // 32자

    /** 305 §6: 토큰이 비거나 32자보다 짧으면 관리 포트를 열지 않는다 (서버는 켜짐 — 예외 없음) */
    @Test
    void connectorNeedsLongToken() {
        assertEquals(32, LONG_TOKEN.length());
        assertEquals(8081, AdminConnectorConfig.connector(8081, 8080, LONG_TOKEN).getPort(), "32자면 연다");
        assertNull(AdminConnectorConfig.connector(8081, 8080, LONG_TOKEN.substring(1)), "31자");
        assertNull(AdminConnectorConfig.connector(8081, 8080, "dev-token"));
        assertNull(AdminConnectorConfig.connector(8081, 8080, ""));
        assertNull(AdminConnectorConfig.connector(8081, 8080, null));
        assertThrows(IllegalStateException.class, () -> AdminConnectorConfig.connector(8080, 8080, ""),
                "틀린 포트는 토큰과 상관없이 설정 오류");
    }

    @Test
    void authorizedMatchesDenyAndFingerprint() {
        AdminGuard g = new AdminGuard(new AdminProperties(TOKEN));
        assertTrue(g.authorized(req("127.0.0.1", 0, TOKEN)));
        assertFalse(g.authorized(req("127.0.0.1", 0, "nope")));
        assertFalse(g.authorized(req("10.0.0.5", 0, TOKEN)));
        assertFalse(new AdminGuard(new AdminProperties("")).authorized(req("127.0.0.1", 0, "")));
        // SHA-256("guard-token") 앞 12자
        assertEquals(12, g.fingerprint().length());
        assertTrue(g.fingerprint().matches("[0-9a-f]{12}"));
        assertEquals("", new AdminGuard(new AdminProperties("")).fingerprint());
    }

    @Test
    void adminPathUsesNormalizedServletPath() {
        MockHttpServletRequest r = new MockHttpServletRequest();
        r.setServletPath("/admin/mail");
        assertTrue(AdminPortFilter.adminPath(r));
        r.setServletPath("/admin");
        assertTrue(AdminPortFilter.adminPath(r));
        r.setServletPath("/administrator");
        assertFalse(AdminPortFilter.adminPath(r));
        r.setServletPath("/ws");
        r.setRequestURI("/admin/../ws");
        assertFalse(AdminPortFilter.adminPath(r), "원문 URI가 아니라 정리된 경로");
    }

    @Test
    void scriptHashNeedsExactlyOneInlineScript() {
        String h = AdminPageController.scriptHash("<p></p><script>alert(1)</script>");
        assertTrue(h.startsWith("sha256-"));
        assertThrows(IllegalStateException.class, () -> AdminPageController.scriptHash("<p></p>"));
        assertThrows(IllegalStateException.class,
                () -> AdminPageController.scriptHash("<script>a</script><script src=x></script>"));
        assertTrue(new AdminPageController(new AdminProperties(TOKEN, ADMIN)).csp().contains("script-src 'sha256-"));
    }

    @Test
    void csvCells() {
        assertEquals(List.of("K", "a,b", "c\"d", ""), AdminNames.cells("K,\"a,b\",\"c\"\"d\","));
    }

    @Test
    @SuppressWarnings("unchecked")
    void optionsComeFromData() {
        MetaData data = MetaData.load(Path.of("../client/data"));
        var names = AdminNames.load(Path.of("../client/assets/i18n/strings.csv"));
        Map<String, Object> o = AdminMailOptionsController.build(data, names);
        var boxes = (List<Map<String, Object>>) o.get("boxes");
        assertEquals(Map.of("id", "normal", "name", "일반 상자"), boxes.get(0));
        assertEquals(3, boxes.size());
        var fac = (List<Map<String, Object>>) o.get("facilities");
        assertEquals(7, fac.size());
        assertTrue(fac.contains(Map.of("id", "cleanroom_filter", "name", "클린룸 필터")));
        var grades = (List<Map<String, Object>>) o.get("grades");
        assertEquals(5, grades.size());
        assertEquals(Map.of("grade", 4, "name", "전설"), grades.get(4));
        assertEquals(6, ((List<?>) o.get("kinds")).size());
        assertEquals(1_000_000L, ((Map<String, Object>) o.get("limits")).get("max_amount"));
        // 글자 파일이 없으면 id
        var bare = AdminMailOptionsController.build(data, AdminNames.load(Path.of("no/such.csv")));
        assertEquals(Map.of("id", "normal", "name", "normal"), ((List<Map<String, Object>>) bare.get("boxes")).get(0));
    }
}
