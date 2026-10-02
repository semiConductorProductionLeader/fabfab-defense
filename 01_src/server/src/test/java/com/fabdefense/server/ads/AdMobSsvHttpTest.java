package com.fabdefense.server.ads;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.Economy;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/** 264 §7-6: 공개 주소 GET /ads/admob/ssv 가 열려 있고 서명 없는 요청은 403. 문이 Economy에 걸린다 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"spring.datasource.url=jdbc:h2:mem:ads_http;DB_CLOSE_DELAY=-1",
                "ads.ssv-keys-url=http://127.0.0.1:1/keys.json", "ads.ssv-mode=enforce",
                "ads.ssv-ad-units=ca-app-pub-1/2"})
class AdMobSsvHttpTest {
    @LocalServerPort
    int port;

    @Autowired
    AdViewGate gate;

    @Autowired
    Economy economy;

    int get(String query) throws Exception {
        HttpRequest r = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + AdMobSsvController.PATH + query))
                .GET().build();
        return HttpClient.newHttpClient().send(r, HttpResponse.BodyHandlers.ofString()).statusCode();
    }

    @Test
    void endpointRejectsUnsigned() throws Exception {
        assertEquals(403, get(""));
        assertEquals(403, get("?ad_unit=x&user_id=A"));
        assertEquals(403, get("?ad_unit=x&signature=AAAA&key_id=1"), "키를 받지 못함");
    }

    @Test
    void gateUsesConfiguredMode() {
        assertEquals(AdsProperties.Mode.ENFORCE, gate.mode());
        assertTrue(economy != null);
        assertEquals("AD_UNVERIFIED", gate.check("A", "gold", null));
    }
}
