package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.TestEcon;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 287 §2: 연결마다 토큰 통, register 연결당 한 번·IP당 한도, 닉네임 5초, hello·믿음 상태 */
class LobbyLimitsTest {
    Lobby lobby;
    MemoryAccountStore store;
    Accounts accounts;
    Economy economy;
    long now = 1_000_000_000L;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        accounts = new Accounts(store, new Random(11), () -> now, TestProps.props());
        economy = TestEcon.economy(store, () -> now);
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts, economy);
        lobby.setClock(() -> now);
    }

    /** 세는 메시지: 로그인 없이 보내는 프로필 요청 (AUTH_REQUIRED로 답한다) */
    static final String COUNTED = "{'t':'profile_get'}";

    @Test
    void requestBucketEmptiesThenRateLimitedAndClosed() {
        FakeClient a = new FakeClient();
        lobby.handle(a, hello("v"));
        for (int i = 1; i < 60; i++) {
            lobby.handle(a, j(COUNTED));
        }
        assertEquals(59, a.of("error").size());
        assertFalse(a.closed);
        lobby.handle(a, j(COUNTED));
        assertEquals("RATE_LIMITED", a.last("error").get("code"));
        assertTrue(a.closed);
        assertEquals(1008, a.closeCode);
        assertEquals(60, a.of("error").size(), "넘친 메시지는 처리하지 않는다 (RATE_LIMITED 하나만 더)");
    }

    @Test
    void pingIsNotCounted() { // 287 §2-1: 앱 살려 두기는 메타 통을 깎지 않는다
        FakeClient a = new FakeClient();
        for (int i = 0; i < 500; i++) {
            lobby.handle(a, j("{'t':'ping'}"));
        }
        assertFalse(a.closed);
        assertEquals(500, a.of("pong").size());
    }

    @Test
    void bucketRefillsOverTime() {
        FakeClient a = new FakeClient();
        for (int i = 0; i < 60; i++) {
            lobby.handle(a, j(COUNTED));
        }
        now += 1000; // 초당 10
        for (int i = 0; i < 10; i++) {
            lobby.handle(a, j(COUNTED));
        }
        assertFalse(a.closed);
        lobby.handle(a, j(COUNTED));
        assertTrue(a.closed);
    }

    @Test
    void invalidMessagesCountToo() {
        FakeClient a = new FakeClient();
        for (int i = 0; i < 60; i++) {
            lobby.handleInvalid(a);
        }
        assertEquals(60, a.of("error").size());
        assertFalse(a.closed);
        lobby.handleInvalid(a);
        assertEquals("RATE_LIMITED", a.last("error").get("code"));
        assertTrue(a.closed);
    }

    @Test
    void relayHasItsOwnLargerBucket() {
        FakeClient a = new FakeClient();
        for (int i = 0; i < 400; i++) {
            lobby.handle(a, turn(i)); // 판이 없어도 통은 쓴다
        }
        assertFalse(a.closed, "릴레이 통 400");
        lobby.handle(a, j(COUNTED));
        assertEquals("BAD_REQUEST", a.last("error").get("code"), "그 밖 통은 따로 (hello 전이라 BAD_REQUEST)");
        assertFalse(a.closed);
        lobby.handle(a, turn(400));
        assertTrue(a.closed);
    }

    @Test
    void zeroRateDisablesBucket() {
        Lobby open = new Lobby(TestProps.unlimited(), new Random(7), new FakeTimers(), accounts, economy);
        open.setClock(() -> now);
        FakeClient a = new FakeClient();
        for (int i = 0; i < 500; i++) {
            open.handle(a, j(COUNTED));
        }
        assertFalse(a.closed);
    }

    @Test
    void registerOncePerConnectionEvenAfterHello() {
        FakeClient a = new FakeClient();
        lobby.handle(a, hello("v"));
        lobby.handle(a, register());
        assertEquals(1, a.of("registered").size());
        lobby.handle(a, hello("v")); // 로그인 비우기
        lobby.handle(a, register());
        assertEquals(1, a.of("registered").size());
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
    }

    @Test
    void registerLimitedPerIp() {
        for (int i = 0; i < 300; i++) {
            FakeClient c = new FakeClient();
            c.ip = "203.0.113.9";
            lobby.handle(c, hello("v"));
            lobby.handle(c, register());
            assertEquals(1, c.of("registered").size(), "등록 " + i);
        }
        FakeClient over = new FakeClient();
        over.ip = "203.0.113.9";
        lobby.handle(over, hello("v"));
        lobby.handle(over, register());
        assertEquals(0, over.of("registered").size());
        assertEquals("RATE_LIMITED", over.last("error").get("code"));
        assertTrue(over.closed);
        FakeClient other = new FakeClient();
        other.ip = "203.0.113.10";
        lobby.handle(other, hello("v"));
        lobby.handle(other, register());
        assertEquals(1, other.of("registered").size(), "다른 IP는 따로");
        now += Lobby.REGISTER_WINDOW_MS;
        FakeClient later = new FakeClient();
        later.ip = "203.0.113.9";
        lobby.handle(later, hello("v"));
        lobby.handle(later, register());
        assertEquals(1, later.of("registered").size(), "한 시간 뒤 다시");
    }

    @Test
    void nicknameCooldown() {
        FakeClient a = new FakeClient();
        lobby.handle(a, hello("v"));
        lobby.handle(a, register());
        lobby.handle(a, j("{'t':'meta','id':1,'op':'nickname','adj':0,'noun':0}"));
        assertNotEquals("TOO_SOON", a.last("meta_result").get("code"));
        lobby.handle(a, j("{'t':'meta','id':2,'op':'nickname','adj':1,'noun':1}"));
        assertEquals(2L, ((Number) a.last("meta_result").get("id")).longValue());
        assertEquals(false, a.last("meta_result").get("ok"));
        assertEquals("TOO_SOON", a.last("meta_result").get("code"));
        now += 5000;
        lobby.handle(a, j("{'t':'meta','id':3,'op':'nickname','adj':1,'noun':1}"));
        assertNotEquals("TOO_SOON", a.last("meta_result").get("code"));
    }

    @Test
    void greetedAndTrusted() {
        FakeClient a = new FakeClient();
        assertFalse(lobby.greeted(a));
        assertFalse(lobby.trusted(a));
        lobby.handle(a, hello("v"));
        assertTrue(lobby.greeted(a));
        assertFalse(lobby.trusted(a), "로그인 전");
        lobby.handle(a, register());
        assertTrue(lobby.trusted(a));
        lobby.disconnected(a);
        assertFalse(lobby.greeted(a));
    }
}
