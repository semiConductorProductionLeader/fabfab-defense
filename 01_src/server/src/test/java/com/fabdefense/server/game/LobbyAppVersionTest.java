package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.appver.AppVersionProperties;
import com.fabdefense.server.appver.AppVersions;
import com.fabdefense.server.econ.TestEcon;
import java.util.Map;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 291 §3·§4-3: welcome·hello AUTH_FAILED에 앱 버전 정책 app */
class LobbyAppVersionTest {
    Lobby lobby;
    FakeClient c;

    @BeforeEach
    void setUp() {
        MemoryAccountStore store = new MemoryAccountStore();
        Accounts accounts = new Accounts(store, new Random(3), () -> 1000L, TestProps.props());
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> 1000L));
        c = new FakeClient();
    }

    static AppVersions versions(String minIos, String latestIos, String minAndroid, String latestAndroid) {
        return new AppVersions(new AppVersionProperties(minIos, latestIos, minAndroid, latestAndroid, 30000), null,
                () -> 0L);
    }

    @Test
    void withoutPolicyWelcomeIsUnchanged() {
        lobby.handle(c, hello("p6-1"));
        assertFalse(c.last("welcome").containsKey("app"), "setAppVersions 없음");
        lobby.setAppVersions(versions("", "", "", ""));
        FakeClient d = new FakeClient();
        lobby.handle(d, hello("p6-1"));
        assertFalse(d.last("welcome").containsKey("app"), "정책이 비면 필드 없음");
    }

    @Test
    void welcomeCarriesBothPlatforms() {
        lobby.setAppVersions(versions("1.0.0", "1.0.2", "", "1.0.3"));
        lobby.handle(c, hello("p6-1"));
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.2"), "android", Map.of("latest", "1.0.3")),
                c.last("welcome").get("app"));
    }

    @Test
    void authFailedAlsoCarriesPolicy() {
        lobby.setAppVersions(versions("1.0.1", "", "1.0.1", ""));
        lobby.handle(c, helloAs("p6-1", "NOPE", "bad"));
        Map<String, Object> e = c.last("error");
        assertEquals("AUTH_FAILED", e.get("code"));
        assertEquals(Map.of("ios", Map.of("min", "1.0.1"), "android", Map.of("min", "1.0.1")), e.get("app"));
        assertTrue(c.of("welcome").isEmpty());
        // 다른 오류에는 싣지 않는다
        FakeClient d = new FakeClient();
        lobby.handle(d, profileGet());
        lobby.handle(d, hello("p6-1"));
        lobby.handle(d, profileGet());
        assertFalse(d.last("error").containsKey("app"), d.last("error").toString());
    }
}
