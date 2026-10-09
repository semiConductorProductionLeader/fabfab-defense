package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/** 179 §3: 실제 서버에서 운영자 우편 주소가 열리고 토큰을 본다 (테스트 토큰은 이 테스트에만) */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:admin_it;DB_CLOSE_DELAY=-1", "admin.token=it-token"})
class AdminMailHttpTest {
    @LocalServerPort
    int port;

    HttpResponse<String> post(String token, String body) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/admin/mail"))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(body));
        if (token != null) {
            b.header(AdminMailController.HEADER, token);
        }
        return HttpClient.newHttpClient().send(b.build(), HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void sendsOverHttpWithToken() throws Exception {
        String body = "{\"to\":\"*\",\"title\":{\"ko\":\"t\"},\"body\":{\"ko\":\"b\"},"
                + "\"items\":[{\"kind\":\"gold\",\"amount\":5}],\"days\":1}";
        assertEquals(403, post("nope", body).statusCode());
        HttpResponse<String> r = post("it-token", body);
        assertEquals(200, r.statusCode(), r.body());
        assertTrue(r.body().contains("\"id\":\"m"), r.body());
        assertEquals(400, post("it-token", "{\"to\":\"*\"}").statusCode());
        String id = r.body().replaceAll(".*\"id\":\"(m\\d+)\".*", "$1");
        HttpRequest patch = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/admin/mail/" + id))
                .header("Content-Type", "application/json").header(AdminMailController.HEADER, "it-token")
                .method("PATCH", HttpRequest.BodyPublishers.ofString("{\"days\":0}")).build();
        HttpResponse<String> p = HttpClient.newHttpClient().send(patch, HttpResponse.BodyHandlers.ofString());
        assertEquals(200, p.statusCode(), p.body());
        assertTrue(p.body().contains("\"expires\":0"), p.body());
    }
}
