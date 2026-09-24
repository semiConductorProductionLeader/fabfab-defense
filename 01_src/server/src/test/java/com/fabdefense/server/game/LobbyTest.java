package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.concurrent.CyclicBarrier;
import java.util.function.Consumer;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class LobbyTest {
    Lobby lobby;
    FakeTimers timers;
    FakeClient a;
    FakeClient b;

    @BeforeEach
    void setUp() {
        timers = new FakeTimers();
        lobby = new Lobby(new GameProperties(3, 15000, 60000), new Random(7), timers);
        a = new FakeClient();
        b = new FakeClient();
    }

    void helloBoth(String va, String vb) {
        lobby.handle(a, hello(va));
        lobby.handle(b, hello(vb));
    }

    @Test
    void helloIsWelcomed() {
        lobby.handle(a, hello("p1-1"));
        assertEquals(1, a.of("welcome").size());
    }

    @Test
    void requestBeforeHelloIsBadRequest() {
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        assertNull(a.last("matched"));
    }

    @Test
    void twoRandomPlayersAreMatched() {
        helloBoth("p1-1", "p1-1");
        lobby.handle(a, findRandom(1, meta(20, 4, 3)));
        assertNull(a.last("matched"), "혼자는 안 모인다");
        lobby.handle(b, findRandom(1, meta(4, 2, 5)));
        Map<String, Object> ma = a.last("matched");
        Map<String, Object> mb = b.last("matched");
        assertNotNull(ma);
        assertNotNull(mb);
        assertEquals(0, ma.get("player"), "먼저 온 쪽이 0");
        assertEquals(1, mb.get("player"));
        assertEquals(ma.get("match_id"), mb.get("match_id"));
        assertNotEquals(ma.get("token"), mb.get("token"));
        assertEquals(32, ((String) ma.get("token")).length());
        assertEquals(ma.get("config"), mb.get("config"));
        assertEquals(3, ma.get("delay"));
        @SuppressWarnings("unchecked")
        Map<String, Object> cfg = (Map<String, Object>) ma.get("config");
        assertEquals(1, cfg.get("difficulty"));
        assertEquals(false, cfg.get("solo"));
        assertEquals(List.of(20, 4), cfg.get("facility_bonus"));
        assertEquals(List.of(4, 2), cfg.get("max_speed"));
        assertEquals(List.of(Map.of("silicon", 3), Map.of("silicon", 5)), cfg.get("unit_meta_levels"));
        int seed = (Integer) cfg.get("seed_value");
        assertTrue(seed >= 1 && seed <= 2147483646);
    }

    @Test
    void differentDifficultyOrVersionDoNotMatch() {
        helloBoth("p1-1", "p1-1");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.handle(b, findRandom(1, meta(0, 2, 1)));
        assertNull(a.last("matched"));
        FakeClient c = new FakeClient();
        lobby.handle(c, hello("p1-2"));
        lobby.handle(c, findRandom(0, meta(0, 2, 1)));
        assertNull(a.last("matched"), "버전이 다르면 안 모인다");
        assertNull(c.last("matched"));
    }

    @Test
    void cancelledPlayerIsNotMatched() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.handle(a, j("{'t':'cancel'}"));
        lobby.handle(b, findRandom(0, meta(0, 2, 1)));
        assertNull(a.last("matched"));
        assertNull(b.last("matched"));
    }

    @Test
    void disconnectedWhileWaitingLeavesQueue() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.disconnected(a);
        lobby.handle(b, findRandom(0, meta(0, 2, 1)));
        assertNull(b.last("matched"));
    }

    @Test
    void repeatedFindRandomDoesNotMatchWithItself() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        assertNull(a.last("matched"), "같은 연결끼리 매칭되면 안 된다");
        lobby.handle(b, findRandom(0, meta(0, 2, 1)));
        assertEquals(1, a.of("matched").size());
        assertEquals(1, b.of("matched").size());
    }

    @Test
    void createRoomThenJoin() {
        helloBoth("v", "v");
        lobby.handle(a, createRoom(1, meta(8, 2, 1)));
        String code = (String) a.last("room_created").get("code");
        assertEquals(6, code.length());
        for (char ch : code.toCharArray()) {
            assertTrue(RoomCodes.CHARS.indexOf(ch) >= 0);
        }
        lobby.handle(b, joinRoom(code.toLowerCase(), meta(2, 4, 9)));
        assertEquals(0, a.last("matched").get("player"), "방을 만든 쪽이 0");
        assertEquals(1, b.last("matched").get("player"));
        @SuppressWarnings("unchecked")
        Map<String, Object> cfg = (Map<String, Object>) b.last("matched").get("config");
        assertEquals(1, cfg.get("difficulty"), "방 난이도");
        assertEquals(List.of(8, 2), cfg.get("facility_bonus"));
        FakeClient c = new FakeClient();
        lobby.handle(c, hello("v"));
        lobby.handle(c, joinRoom(code, meta(0, 2, 1)));
        assertEquals("ROOM_NOT_FOUND", c.last("error").get("code"), "찬 방은 닫힌다");
    }

    @Test
    void unknownRoomIsNotFound() {
        helloBoth("v", "v");
        lobby.handle(b, joinRoom("ABCDEF", meta(0, 2, 1)));
        assertEquals("ROOM_NOT_FOUND", b.last("error").get("code"));
    }

    @Test
    void roomWithOtherVersionIsMismatch() {
        helloBoth("v1", "v2");
        lobby.handle(a, createRoom(0, meta(0, 2, 1)));
        String code = (String) a.last("room_created").get("code");
        lobby.handle(b, joinRoom(code, meta(0, 2, 1)));
        assertEquals("VERSION_MISMATCH", b.last("error").get("code"));
        assertNull(a.last("matched"));
    }

    @Test
    void cancelledOrDisconnectedRoomIsGone() {
        helloBoth("v", "v");
        lobby.handle(a, createRoom(0, meta(0, 2, 1)));
        String code = (String) a.last("room_created").get("code");
        lobby.handle(a, j("{'t':'cancel'}"));
        lobby.handle(b, joinRoom(code, meta(0, 2, 1)));
        assertEquals("ROOM_NOT_FOUND", b.last("error").get("code"));

        lobby.handle(a, createRoom(0, meta(0, 2, 1)));
        String code2 = (String) a.last("room_created").get("code");
        lobby.disconnected(a);
        lobby.handle(b, joinRoom(code2, meta(0, 2, 1)));
        assertEquals(2, b.of("error").size());
    }

    @Test
    void waitingThenCreatingRoomLeavesQueue() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.handle(a, createRoom(0, meta(0, 2, 1)));
        lobby.handle(b, findRandom(0, meta(0, 2, 1)));
        assertNull(b.last("matched"), "방을 만들면 랜덤 대기에서 빠진다");
    }

    @Test
    void pingGetsPong() {
        lobby.handle(a, j("{'t':'ping'}"));
        assertEquals(1, a.of("pong").size());
    }

    @Test
    void matchedPlayersRelayThroughLobby() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.handle(b, findRandom(0, meta(0, 2, 1)));
        lobby.handle(b, j("{'t':'turn','n':4,'c':[1,1,0,0,0],'p':0}"));
        Map<String, Object> ta = a.last("turn");
        assertEquals(1, ta.get("p"), "p는 서버가 채운다");
        assertEquals(4, ta.get("n"));
        assertEquals(List.of(1, 1, 0, 0, 0), ta.get("c"));
        assertEquals(ta, b.last("turn"), "보낸 쪽에도 돌아온다");
        lobby.handle(a, j("{'t':'leave'}"));
        assertEquals(0, b.last("peer_left").get("player"));
        lobby.disconnected(b);
        assertEquals(0, lobby.matchCount(), "둘 다 떠나면 판을 지운다");
    }

    @Test
    void turnOutsideMatchIsBadRequest() {
        lobby.handle(a, hello("v"));
        lobby.handle(a, j("{'t':'turn','n':0,'c':[]}"));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
    }

    /**
     * 6a 최종 리뷰 중요 2: 끊김과 매칭이 동시에 오면 끊긴 쪽과 판이 생겨도
     * 동료가 peer_left를 받아야 한다 (유령 판 없음). 경쟁을 여러 번 반복한다.
     */
    void raceDisconnectWith(Consumer<FakeClient> waitAsA, java.util.function.BiConsumer<FakeClient, FakeClient> joinAsB)
            throws Exception {
        for (int i = 0; i < 3000; i++) {
            FakeClient x = new FakeClient();
            FakeClient y = new FakeClient();
            lobby.handle(x, hello("p1-1"));
            lobby.handle(y, hello("p1-1"));
            waitAsA.accept(x);
            CyclicBarrier go = new CyclicBarrier(2);
            Thread t1 = new Thread(() -> {
                await(go);
                lobby.disconnected(x);
            });
            Thread t2 = new Thread(() -> {
                await(go);
                joinAsB.accept(x, y);
            });
            t1.start();
            t2.start();
            t1.join();
            t2.join();
            if (y.last("matched") != null) {
                assertNotNull(y.last("peer_disconnected"), "끊긴 상대와 판이 생겼는데 알림 없음 (반복 " + i + ")");
            }
            lobby.disconnected(y);
            assertEquals(0, lobby.matchCount(), "남은 판 (반복 " + i + ")");
        }
    }

    static void await(CyclicBarrier b) {
        try {
            b.await();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    @Test
    void disconnectRacingFindRandomLeavesNoGhostMatch() throws Exception {
        raceDisconnectWith(x -> lobby.handle(x, findRandom(0, meta(0, 2, 1))),
                (x, y) -> lobby.handle(y, findRandom(0, meta(0, 2, 1))));
    }

    @Test
    void disconnectRacingJoinRoomLeavesNoGhostMatch() throws Exception {
        raceDisconnectWith(x -> lobby.handle(x, createRoom(0, meta(0, 2, 1))),
                (x, y) -> lobby.handle(y, joinRoom((String) x.last("room_created").get("code"), meta(0, 2, 1))));
    }

    // ── 6b-1 끊김 대기 (구현사항 27 §3) ──

    void matchAB() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0, meta(0, 2, 1)));
        lobby.handle(b, findRandom(0, meta(0, 2, 1)));
    }

    @Test
    void disconnectDuringMatchWaitsThenPeerLeft() {
        matchAB();
        lobby.disconnected(a);
        assertEquals(0, b.last("peer_disconnected").get("player"));
        assertNull(b.last("peer_left"), "끊김은 바로 나감이 아니다");
        assertEquals(1, lobby.matchCount());
        timers.fireAll();
        assertEquals(0, b.last("peer_left").get("player"), "마감 → peer_left");
        lobby.handle(b, j("{'t':'turn','n':0,'c':[]}"));
        assertNotNull(b.last("turn"), "남은 쪽은 계속 릴레이");
        lobby.disconnected(b);
        assertEquals(0, lobby.matchCount());
    }

    @Test
    void leaveIsStillImmediate() {
        matchAB();
        lobby.handle(a, j("{'t':'leave'}"));
        assertEquals(0, b.last("peer_left").get("player"));
        assertNull(b.last("peer_disconnected"));
    }

    @Test
    void matchedCarriesDifferentTokensPerSeat() {
        matchAB();
        assertNotEquals(a.last("matched").get("token"), b.last("matched").get("token"));
    }
}
