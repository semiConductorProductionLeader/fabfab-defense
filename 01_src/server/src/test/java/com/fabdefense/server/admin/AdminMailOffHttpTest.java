package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/** 최종 리뷰 I-1: 토큰 설정이 없으면 몸이 비었거나 커도 주소가 없는 것처럼 404 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:admin_off;DB_CLOSE_DELAY=-1", "admin.token="})
class AdminMailOffHttpTest {
    @LocalServerPort
    int port;

    int post(String body) throws Exception {
        HttpRequest r = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/admin/mail"))
                .POST(HttpRequest.BodyPublishers.ofString(body)).build();
        return HttpClient.newHttpClient().send(r, HttpResponse.BodyHandlers.ofString()).statusCode();
    }

    @Test
    void hiddenWithoutToken() throws Exception {
        assertEquals(404, post(""));
        assertEquals(404, post("x".repeat(200_000)));
    }
}
