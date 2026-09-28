package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.admin.AdminMailController;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import tools.jackson.databind.JsonNode;

/** 여러 노드 모드 노드 (248 §4): /ws/n/<노드> 악수, welcome.node, /readyz, /admin/drain */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:cluster_it;DB_CLOSE_DELAY=-1", "admin.token=it-token",
                "cluster.node-id=n7"})
class ClusterHttpTest {
    @LocalServerPort
    int port;

    HttpResponse<String> http(String method, String path, String token) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + path))
                .method(method, HttpRequest.BodyPublishers.noBody());
        if (token != null) {
            b.header(AdminMailController.HEADER, token);
        }
        return HttpClient.newHttpClient().send(b.build(), HttpResponse.BodyHandlers.ofString());
    }

    GameSocketIntegrationTest.Conn connect(String path) throws Exception {
        GameSocketIntegrationTest.Conn c = new GameSocketIntegrationTest.Conn();
        c.session = new StandardWebSocketClient().execute(c, "ws://localhost:" + port + path).get(5, TimeUnit.SECONDS);
        return c;
    }

    @Test
    void nodePathAcceptsOnlyOwnNode() throws Exception {
        GameSocketIntegrationTest.Conn c = connect("/ws/n/n7");
        c.send("{'t':'hello','version':'it-1','route':1}");
        JsonNode w = c.next("welcome");
        assertEquals("n7", w.get("node").asString());
        c.session.close();
        GameSocketIntegrationTest.Conn plain = connect("/ws");
        plain.send("{'t':'hello','version':'it-1'}");
        assertEquals("n7", plain.next("welcome").get("node").asString());
        plain.session.close();
        assertThrows(ExecutionException.class, () -> connect("/ws/n/n8"), "다른 노드 이름은 악수 거절");
        assertThrows(ExecutionException.class, () -> connect("/ws/n/"));
    }

    @Test
    void drainFlipsReadinessAndIsGuarded() throws Exception {
        assertEquals(200, http("GET", "/readyz", null).statusCode());
        assertEquals("ready", http("GET", "/readyz", null).body());
        assertEquals(403, http("POST", "/admin/drain", "nope").statusCode());
        assertEquals(403, http("POST", "/admin/drain", null).statusCode());
        HttpResponse<String> r = http("POST", "/admin/drain", "it-token");
        assertEquals(200, r.statusCode(), r.body());
        assertTrue(r.body().contains("\"node\":\"n7\""), r.body());
        assertTrue(r.body().contains("\"draining\":true"), r.body());
        assertTrue(r.body().contains("\"open_results\":0"), r.body());
        assertEquals(503, http("GET", "/readyz", null).statusCode());
        assertEquals(200, http("GET", "/healthz", null).statusCode(), "살아 있음은 그대로");
        assertTrue(http("GET", "/admin/drain", "it-token").body().contains("\"draining\":true"));
        GameSocketIntegrationTest.Conn c = connect("/ws");
        c.send("{'t':'hello','version':'it-1','route':1}");
        assertTrue(c.next("welcome").get("draining").asBoolean());
        c.session.close();
        assertEquals(200, http("DELETE", "/admin/drain", "it-token").statusCode());
        assertEquals(200, http("GET", "/readyz", null).statusCode());
    }
}
