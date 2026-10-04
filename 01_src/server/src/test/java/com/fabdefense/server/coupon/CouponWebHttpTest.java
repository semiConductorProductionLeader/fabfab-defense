package com.fabdefense.server.coupon;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.AccountStore;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.mock.web.MockHttpServletRequest;

/** 280 §3-6: 웹 쿠폰 쪽 POST /coupon/redeem — 우편함 지급, CORS, IP 시도 제한, 몸 크기, 끄기 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:coupon_http;DB_CLOSE_DELAY=-1",
                "coupon.web-origins=https://factoryjamgames.com"})
class CouponWebHttpTest {
    static final String ORIGIN = "https://factoryjamgames.com";

    @LocalServerPort
    int port;

    @Autowired
    Coupons coupons;

    @Autowired
    AccountStore accounts;

    HttpResponse<String> post(String body, String xff, String origin) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + CouponWebController.PATH))
                .header("Content-Type", "application/json").POST(HttpRequest.BodyPublishers.ofString(body));
        if (xff != null) {
            b.header("X-Forwarded-For", xff);
        }
        if (origin != null) {
            b.header("Origin", origin);
        }
        return HttpClient.newHttpClient().send(b.build(), HttpResponse.BodyHandlers.ofString());
    }

    static String j(String s) {
        return s.replace('\'', '"');
    }

    @Test
    void redeemsToMailboxWithCors() throws Exception {
        long now = System.currentTimeMillis() / 1000;
        accounts.createAccount("WEB0001", "h", now);
        coupons.store().create("WEBCODE1", "", "[{\"kind\":\"gold\",\"min\":10,\"max\":10}]", now - 5, 0, 0, now);
        var r = post(j("{'account':' web0001 ','code':'webc-ode1'}"), "203.0.113.1", ORIGIN); // 소문자 계정 ID도 찾는다
        assertEquals(200, r.statusCode(), r.body());
        assertTrue(r.body().contains("\"ok\":true"), r.body());
        assertEquals(ORIGIN, r.headers().firstValue("Access-Control-Allow-Origin").orElse(null));
        assertEquals(1, accounts.mailsFor("WEB0001", now).size());
        var again = post(j("{'account':'WEB0001','code':'WEBCODE1'}"), "203.0.113.1", ORIGIN);
        assertTrue(again.body().contains("\"code\":\"USED\""), again.body());
        var none = post(j("{'account':'NOBODY01','code':'WEBCODE1'}"), "203.0.113.1", ORIGIN);
        assertTrue(none.body().contains("\"code\":\"NOT_FOUND\""), "없는 계정도 NOT_FOUND (287 §4): " + none.body());

        var evil = post(j("{'account':'WEB0001','code':'WEBCODE1'}"), "203.0.113.1", "https://evil.example");
        assertEquals(403, evil.statusCode(), "허용하지 않은 출처");
        HttpRequest pre = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + CouponWebController.PATH))
                .method("OPTIONS", HttpRequest.BodyPublishers.noBody()).header("Origin", ORIGIN)
                .header("Access-Control-Request-Method", "POST")
                .header("Access-Control-Request-Headers", "content-type").build();
        var p = HttpClient.newHttpClient().send(pre, HttpResponse.BodyHandlers.ofString());
        assertEquals(200, p.statusCode());
        assertEquals(ORIGIN, p.headers().firstValue("Access-Control-Allow-Origin").orElse(null));
        assertNull(p.headers().firstValue("Access-Control-Allow-Credentials").orElse(null), "쿠키 없음");
    }

    @Test
    void badBodiesAndIpLimit() throws Exception {
        assertEquals(400, post("nope", "203.0.113.2", null).statusCode());
        assertEquals(400, post(j("{'account':'bad id!','code':'ABCD1234'}"), "203.0.113.2", null).statusCode());
        assertEquals(400, post(j("{'account':'A1','code':5}"), "203.0.113.2", null).statusCode());
        assertEquals(413, post(j("{'account':'A1','code':'" + "x".repeat(1100) + "'}"), "203.0.113.2", null)
                .statusCode());
        // 없는 계정·코드 실패를 IP마다 센다 (계정을 바꿔 가며 찔러도)
        for (int i = 0; i < CouponLimiter.IP_FAILS; i++) {
            var r = post(j("{'account':'X" + i + "','code':'ZZZZ" + i + "QQ'}"), "203.0.113.3", null);
            assertEquals(200, r.statusCode(), r.body());
        }
        var blocked = post(j("{'account':'Y1','code':'ZZZZQQQQ'}"), "203.0.113.3", null);
        assertEquals(429, blocked.statusCode());
        assertTrue(blocked.body().contains("TOO_MANY"));
        assertEquals(200, post(j("{'account':'Y1','code':'ZZZZQQQQ'}"), "203.0.113.4", null).statusCode(),
                "다른 IP는 따로");
    }

    @Test
    void clientIpTrustsOnlyLocalProxy() {
        MockHttpServletRequest r = new MockHttpServletRequest();
        r.setRemoteAddr("10.0.0.5");
        r.addHeader("X-Forwarded-For", "1.1.1.1, 198.51.100.7");
        assertEquals("198.51.100.7", CouponWebController.clientIp(r), "게이트웨이가 붙인 마지막 값");
        MockHttpServletRequest direct = new MockHttpServletRequest();
        direct.setRemoteAddr("198.51.100.9");
        direct.addHeader("X-Forwarded-For", "1.2.3.4");
        assertEquals("198.51.100.9", CouponWebController.clientIp(direct), "밖에서 온 머리글은 믿지 않는다");
        MockHttpServletRequest junk = new MockHttpServletRequest();
        junk.setRemoteAddr("127.0.0.1");
        junk.addHeader("X-Forwarded-For", "<script>");
        assertEquals("127.0.0.1", CouponWebController.clientIp(junk));
    }

    @Test
    void disabledIs404() {
        var off = new CouponWebController(coupons, new CouponProperties(false, ""));
        MockHttpServletRequest r = new MockHttpServletRequest("POST", CouponWebController.PATH);
        r.setContent(j("{'account':'A1','code':'ABCD1234'}").getBytes(StandardCharsets.UTF_8));
        assertEquals(404, off.redeem(r).getStatusCode().value());
    }
}
