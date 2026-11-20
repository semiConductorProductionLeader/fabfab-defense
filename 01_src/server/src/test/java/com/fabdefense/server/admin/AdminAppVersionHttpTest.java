package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.TestMsgs;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/** 291 §4: 실제 서버 — 환경 값이 welcome에, 운영자 POST가 바로 welcome에, DELETE로 환경 값 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:appver_it;DB_CLOSE_DELAY=-1", "admin.token=it-token",
                "app-version.latest-android=1.0.1"})
class AdminAppVersionHttpTest {
    @LocalServerPort
    int port;
    @Autowired
    Lobby lobby;

    HttpResponse<String> send(String method, String body) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/admin/app-versions"))
                .header("Content-Type", "application/json").header(AdminGuard.HEADER, "it-token")
                .method(method, body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        return HttpClient.newHttpClient().send(b.build(), HttpResponse.BodyHandlers.ofString());
    }

    Object welcomeApp() {
        FakeClient c = new FakeClient();
        lobby.handle(c, TestMsgs.hello("p7-1"));
        return c.last("welcome").get("app");
    }

    @Test
    void policyFlowsToWelcome() throws Exception {
        assertEquals(Map.of("android", Map.of("latest", "1.0.1")), welcomeApp(), "환경 값");
        HttpResponse<String> r = send("POST",
                "{\"ios\":{\"min\":\"1.0.0\",\"latest\":\"1.0.2\"},\"android\":{\"min\":\"\",\"latest\":\"1.0.2\"}}");
        assertEquals(200, r.statusCode(), r.body());
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.2"), "android", Map.of("latest", "1.0.2")),
                welcomeApp(), "바로");
        assertTrue(send("GET", null).body().contains("\"updated_at\""));
        assertEquals(400, send("POST", "{}").statusCode());
        assertEquals(200, send("DELETE", null).statusCode());
        assertEquals(Map.of("android", Map.of("latest", "1.0.1")), welcomeApp(), "환경 값으로");
    }
}
