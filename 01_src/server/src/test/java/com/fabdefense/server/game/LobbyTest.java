package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.TestEcon;
import java.util.List;
import tools.jackson.databind.JsonNode;
import java.util.Map;
import java.util.Random;
import java.util.concurrent.CyclicBarrier;
import java.util.function.Consumer;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class LobbyTest {
    Lobby lobby;
    MemoryAccountStore store;
    Accounts accounts;
    Economy economy;
    long now = 1_000_000_000L;
    FakeTimers timers;
    FakeClient a;
    FakeClient b;

    @BeforeEach
    void setUp() {
        timers = new FakeTimers();
        store = new MemoryAccountStore();
        accounts = new Accounts(store, new Random(11), () -> now, TestProps.props());
        lobby = newLobby(new Random(7), timers);
        a = new FakeClient();
        b = new FakeClient();
    }

    Lobby newLobby(Random rng, FakeTimers t) {
        economy = TestEcon.economy(store, () -> now);
        return new Lobby(TestProps.props(), rng, t, accounts, economy);
    }

    /** hello + register (29 §5: 매칭 요청에 로그인이 필요하다) */
    void enter(FakeClient c, String version) {
        enter(lobby, c, version);
    }

    static void enter(Lobby l, FakeClient c, String version) {
        l.handle(c, hello(version));
        l.handle(c, register());
    }

    static String accountOf(FakeClient c) {
        return (String) c.last("registered").get("account_id");
    }

    void helloBoth(String va, String vb) {
        enter(a, va);
        enter(b, vb);
    }

    @Test
    void helloIsWelcomed() {
        lobby.handle(a, hello("p1-1"));
        assertEquals(1, a.of("welcome").size());
    }

    @Test
    void requestBeforeHelloIsBadRequest() {
        lobby.handle(a, findRandom(0));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        assertNull(a.last("matched"));
    }

    @Test
    void twoRandomPlayersAreMatched() {
        helloBoth("p1-1", "p1-1");
        lobby.handle(a, findRandom(1));
        assertNull(a.last("matched"), "혼자는 안 모인다");
        lobby.handle(b, findRandom(1));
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
        // 판 값은 서버 프로필에서 (37 §4): 새 계정은 설비 0·배속 2·레벨 없음
        assertEquals(List.of(0, 0), cfg.get("facility_bonus"));
        assertEquals(List.of(2, 2), cfg.get("max_speed"));
        assertEquals(List.of(Map.of(), Map.of()), cfg.get("unit_meta_levels"));
        assertEquals(List.of(Map.of(), Map.of()), cfg.get("relic_levels")); // 151 §3
        assertFalse(cfg.containsKey("t"));
        int seed = (Integer) cfg.get("seed_value");
        assertTrue(seed >= 1 && seed <= 2147483646);
    }

    @Test
    void differentDifficultyOrVersionDoNotMatch() {
        helloBoth("p1-1", "p1-1");
        lobby.handle(a, findRandom(0));
        lobby.handle(b, findRandom(1));
        assertNull(a.last("matched"));
        FakeClient c = new FakeClient();
        enter(c, "p1-2");
        lobby.handle(c, findRandom(0));
        assertNull(a.last("matched"), "버전이 다르면 안 모인다");
        assertNull(c.last("matched"));
    }

    @Test
    void cancelledPlayerIsNotMatched() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0));
        lobby.handle(a, j("{'t':'cancel'}"));
        lobby.handle(b, findRandom(0));
        assertNull(a.last("matched"));
        assertNull(b.last("matched"));
    }

    @Test
    void disconnectedWhileWaitingLeavesQueue() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0));
        lobby.disconnected(a);
        lobby.handle(b, findRandom(0));
        assertNull(b.last("matched"));
    }

    @Test
    void repeatedFindRandomDoesNotMatchWithItself() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0));
        lobby.handle(a, findRandom(0));
        assertNull(a.last("matched"), "같은 연결끼리 매칭되면 안 된다");
        lobby.handle(b, findRandom(0));
        assertEquals(1, a.of("matched").size());
        assertEquals(1, b.of("matched").size());
    }

    @Test
    void createRoomThenJoin() {
        helloBoth("v", "v");
        lobby.handle(a, createRoom(1));
        String code = (String) a.last("room_created").get("code");
        assertEquals(6, code.length());
        for (char ch : code.toCharArray()) {
            assertTrue(RoomCodes.CHARS.indexOf(ch) >= 0);
        }
        lobby.handle(b, joinRoom(code.toLowerCase()));
        assertEquals(0, a.last("matched").get("player"), "방을 만든 쪽이 0");
        assertEquals(1, b.last("matched").get("player"));
        @SuppressWarnings("unchecked")
        Map<String, Object> cfg = (Map<String, Object>) b.last("matched").get("config");
        assertEquals(1, cfg.get("difficulty"), "방 난이도");
        assertEquals(List.of(0, 0), cfg.get("facility_bonus"));
        FakeClient c = new FakeClient();
        enter(c, "v");
        lobby.handle(c, joinRoom(code));
        assertEquals("ROOM_NOT_FOUND", c.last("error").get("code"), "찬 방은 닫힌다");
    }

    @Test
    void unknownRoomIsNotFound() {
        helloBoth("v", "v");
        lobby.handle(b, joinRoom("ABCDEF"));
        assertEquals("ROOM_NOT_FOUND", b.last("error").get("code"));
    }

    @Test
    void roomWithOtherVersionIsMismatch() {
        helloBoth("v1", "v2");
        lobby.handle(a, createRoom(0));
        String code = (String) a.last("room_created").get("code");
        lobby.handle(b, joinRoom(code));
        assertEquals("VERSION_MISMATCH", b.last("error").get("code"));
        assertNull(a.last("matched"));
    }

    @Test
    void cancelledOrDisconnectedRoomIsGone() {
        helloBoth("v", "v");
        lobby.handle(a, createRoom(0));
        String code = (String) a.last("room_created").get("code");
        lobby.handle(a, j("{'t':'cancel'}"));
        lobby.handle(b, joinRoom(code));
        assertEquals("ROOM_NOT_FOUND", b.last("error").get("code"));

        lobby.handle(a, createRoom(0));
        String code2 = (String) a.last("room_created").get("code");
        lobby.disconnected(a);
        lobby.handle(b, joinRoom(code2));
        assertEquals(2, b.of("error").size());
    }

    @Test
    void waitingThenCreatingRoomLeavesQueue() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0));
        lobby.handle(a, createRoom(0));
        lobby.handle(b, findRandom(0));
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
        lobby.handle(a, findRandom(0));
        lobby.handle(b, findRandom(0));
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
            enter(x, "p1-1");
            enter(y, "p1-1");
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
        raceDisconnectWith(x -> lobby.handle(x, findRandom(0)),
                (x, y) -> lobby.handle(y, findRandom(0)));
    }

    @Test
    void disconnectRacingJoinRoomLeavesNoGhostMatch() throws Exception {
        raceDisconnectWith(x -> lobby.handle(x, createRoom(0)),
                (x, y) -> lobby.handle(y, joinRoom((String) x.last("room_created").get("code"))));
    }

    // ── 6b-1 끊김 대기 (구현사항 27 §3) ──

    void matchAB() {
        helloBoth("v", "v");
        lobby.handle(a, findRandom(0));
        lobby.handle(b, findRandom(0));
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

    /** 272 §3-3: 두 자리의 닉네임을 자리 순서로 (config 밖), 친구 방도, 돌아올 때도 */
    @SuppressWarnings("unchecked")
    Object nickOf(FakeClient c) {
        return ((Map<String, Object>) economy.profile(accountOf(c)).get("data")).get("nickname");
    }

    @Test
    @SuppressWarnings("unchecked")
    void matchedCarriesNamesOutsideConfig() {
        matchAB();
        List<Object> names = (List<Object>) a.last("matched").get("names");
        assertEquals(List.of(nickOf(a), nickOf(b)), names);
        assertNotNull(names.get(0));
        assertEquals(names, b.last("matched").get("names"));
        Map<String, Object> cfg = (Map<String, Object>) a.last("matched").get("config");
        assertFalse(cfg.containsKey("names"));
        assertFalse(cfg.toString().contains("num="), "config에 닉네임이 없다");
        // 돌아온 쪽도 같은 names
        Map<String, Object> mb = b.last("matched");
        lobby.disconnected(b);
        FakeClient b2 = new FakeClient();
        enter(b2, "v");
        lobby.handle(b2, rejoin(mb));
        lobby.handle(a, j("{'t':'snapshot','n':1,'data':{'resume_turn':3}}"));
        assertEquals(names, b2.last("rejoined").get("names"));
    }

    @Test
    @SuppressWarnings("unchecked")
    void roomMatchedCarriesNames() {
        helloBoth("v", "v");
        lobby.handle(a, createRoom(0));
        lobby.handle(b, joinRoom((String) a.last("room_created").get("code")));
        assertEquals(List.of(nickOf(a), nickOf(b)), b.last("matched").get("names"));
    }

    @Test
    void matchedCarriesDifferentTokensPerSeat() {
        matchAB();
        assertNotEquals(a.last("matched").get("token"), b.last("matched").get("token"));
    }

    // ── 6b-1 재접속 (구현사항 27 §3) ──

    static tools.jackson.databind.JsonNode rejoin(Map<String, Object> matched) {
        return j("{'t':'rejoin','match_id':'" + matched.get("match_id") + "','token':'" + matched.get("token") + "'}");
    }

    @Test
    void rejoinFlowThroughLobby() {
        matchAB();
        Map<String, Object> mb = b.last("matched");
        lobby.disconnected(b);
        FakeClient b2 = new FakeClient();
        enter(b2, "v");
        lobby.handle(b2, rejoin(mb));
        assertEquals(1, a.last("peer_reconnected").get("player"));
        lobby.handle(a, j("{'t':'snapshot','n':1,'data':{'resume_turn':12}}"));
        Map<String, Object> r = b2.last("rejoined");
        assertEquals(1, r.get("player"));
        assertEquals(12, ((tools.jackson.databind.JsonNode) r.get("snapshot")).get("resume_turn").asInt());
        lobby.handle(b2, j("{'t':'turn','n':12,'c':[]}"));
        assertEquals(1, a.last("turn").get("p"));
        timers.fireAll();
        assertNull(a.last("peer_left"), "돌아왔으니 마감 없음");
    }

    @Test
    void rejoinFailures() {
        matchAB();
        Map<String, Object> mb = b.last("matched");
        lobby.disconnected(b);
        FakeClient x = new FakeClient();
        lobby.handle(x, rejoin(mb));
        assertEquals("BAD_REQUEST", x.last("error").get("code"), "hello 먼저");
        enter(x, "v");
        lobby.handle(x, j("{'t':'rejoin','match_id':'nope','token':'" + mb.get("token") + "'}"));
        assertEquals("REJOIN_FAILED", x.last("error").get("code"));
        lobby.handle(x, j("{'t':'rejoin','match_id':'" + mb.get("match_id") + "','token':'bad'}"));
        assertEquals(2, x.of("error").stream().filter(e -> "REJOIN_FAILED".equals(e.get("code"))).count());
        FakeClient y = new FakeClient();
        enter(y, "w");
        lobby.handle(y, rejoin(mb));
        assertEquals("REJOIN_FAILED", y.last("error").get("code"), "버전 다름");
        assertNull(a.last("peer_reconnected"));
    }

    @Test
    void rejoinLeavesQueue() {
        matchAB();
        Map<String, Object> mb = b.last("matched");
        lobby.disconnected(b);
        FakeClient b2 = new FakeClient();
        enter(b2, "v");
        lobby.handle(b2, findRandom(0));
        lobby.handle(b2, rejoin(mb));
        FakeClient c = new FakeClient();
        enter(c, "v");
        lobby.handle(c, findRandom(0));
        assertNull(c.last("matched"), "rejoin한 연결은 대기열에서 빠진다");
    }

    /** 리뷰 포인트 1: 마감과 스냅샷이 동시에 와도 rejoined와 peer_left 중 하나만. */
    @Test
    void deadlineRacingSnapshotPicksOne() throws Exception {
        for (int i = 0; i < 2000; i++) {
            FakeTimers t = new FakeTimers();
            Lobby l = newLobby(new Random(i), t);
            FakeClient x = new FakeClient();
            FakeClient y = new FakeClient();
            enter(l, x, "v");
            enter(l, y, "v");
            l.handle(x, findRandom(0));
            l.handle(y, findRandom(0));
            Map<String, Object> my = y.last("matched");
            l.disconnected(y);
            FakeClient y2 = new FakeClient();
            enter(l, y2, "v");
            l.handle(y2, rejoin(my));
            CyclicBarrier go = new CyclicBarrier(2);
            Thread t1 = new Thread(() -> {
                await(go);
                t.fireAll();
            });
            Thread t2 = new Thread(() -> {
                await(go);
                l.handle(x, j("{'t':'snapshot','n':1,'data':{}}"));
            });
            t1.start();
            t2.start();
            t1.join();
            t2.join();
            boolean rejoined = y2.last("rejoined") != null;
            boolean left = x.last("peer_left") != null;
            assertTrue(rejoined ^ left, "하나만 (반복 " + i + "): rejoined=" + rejoined + " left=" + left);
        }
    }

    // ---- 29 계정 ----

    @Test
    void registerLogsInAndNextRequestWorks() {
        lobby.handle(a, hello("v"));
        lobby.handle(a, register());
        Map<String, Object> r = a.last("registered");
        assertEquals(10, ((String) r.get("account_id")).length());
        assertEquals(64, ((String) r.get("secret")).length());
        lobby.handle(a, findRandom(0));
        assertNull(a.last("error"), "등록 뒤 이어서 보낸 매칭 요청은 로그인된 상태로");
    }

    @Test
    void helloWithAccountLogsIn() {
        enter(a, "v");
        Map<String, Object> r = a.last("registered");
        FakeClient c = new FakeClient();
        lobby.handle(c, helloAs("v", (String) r.get("account_id"), (String) r.get("secret")));
        assertEquals(1, c.of("welcome").size());
        enter(b, "v");
        lobby.handle(c, findRandom(0));
        lobby.handle(b, findRandom(0));
        assertNotNull(c.last("matched"));
    }

    @Test
    void wrongSecretFailsButRegisterStillWorks() {
        enter(a, "v");
        FakeClient c = new FakeClient();
        lobby.handle(c, helloAs("v", accountOf(a), "0".repeat(64)));
        assertEquals("AUTH_FAILED", c.last("error").get("code"));
        assertTrue(c.of("welcome").isEmpty());
        lobby.handle(c, findRandom(0));
        assertEquals("AUTH_REQUIRED", c.last("error").get("code"));
        lobby.handle(c, register());
        assertNotNull(c.last("registered"), "버전은 받아 두었으므로 등록할 수 있다");
    }

    @Test
    void requestsWithoutLoginAreAuthRequired() {
        lobby.handle(a, hello("v"));
        List<JsonNode> reqs = List.of(findRandom(0), createRoom(0),
                joinRoom("ABCDEF"), profileGet(),
                meta(1, "'op':'box_open','box':'normal','n':1"));
        for (JsonNode m : reqs) {
            int before = a.of("error").size();
            lobby.handle(a, m);
            assertEquals(before + 1, a.of("error").size(), m.toString());
            assertEquals("AUTH_REQUIRED", a.last("error").get("code"), m.toString());
        }
        assertFalse(a.closed, "연결은 둔다");
    }

    @Test
    void helloAgainWithoutAccountLogsOut() {
        enter(a, "v");
        lobby.handle(a, hello("v"));
        lobby.handle(a, findRandom(0));
        assertEquals("AUTH_REQUIRED", a.last("error").get("code"));
    }

    @Test
    void registerNeedsHelloAndNoLogin() {
        lobby.handle(a, register());
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        assertNull(a.last("registered"));
        enter(b, "v");
        lobby.handle(b, register());
        assertEquals("BAD_REQUEST", b.last("error").get("code"));
        assertEquals(1, b.of("registered").size());
    }

    @Test
    void profileGetCreatesStartProfileAndMetaChangesIt() {
        enter(a, "v");
        lobby.handle(a, profileGet());
        assertEquals(1L, a.last("profile").get("rev"));
        assertEquals(500L, data(a.last("profile")).get("gold"));
        lobby.handle(a, meta(4, "'op':'box_open','box':'normal','n':1"));
        Map<String, Object> r = a.last("meta_result");
        assertEquals(4L, r.get("id"));
        assertEquals(true, r.get("ok"));
        assertEquals(2L, r.get("rev"));
        assertEquals(40L, data(r).get("diamonds"));
        enter(b, "v");
        lobby.handle(b, profileGet());
        assertEquals(100L, data(b.last("profile")).get("diamonds"), "남의 프로필은 따로");
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> data(Map<String, Object> m) {
        return (Map<String, Object>) m.get("data");
    }

    @Test
    void profilePutIsGoneAndMetaIsChecked() {
        enter(a, "v");
        lobby.handle(a, j("{'t':'profile_put','rev':5,'data':{'gold':99999}}"));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        lobby.handle(a, meta(1, "'op':'box_open','box':'normal','n':3"));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        assertNull(a.last("meta_result"));
    }

    @Test
    void matchValuesComeFromServerProfile() {
        enter(a, "v");
        enter(b, "v");
        store.putProfile(accountOf(a), 1,
                "{\"facility_levels\":{\"cleanroom_filter\":3},\"unit_levels\":{\"silicon\":2}}", 0);
        lobby.handle(a, createRoom(0));
        lobby.handle(b, joinRoom((String) a.last("room_created").get("code")));
        @SuppressWarnings("unchecked")
        Map<String, Object> cfg = (Map<String, Object>) b.last("matched").get("config");
        assertEquals(List.of(1, 0), cfg.get("facility_bonus")); // 151: ceil(3 / 5)
        assertEquals(List.of(Map.of("silicon", 2), Map.of()), cfg.get("unit_meta_levels"));
        assertEquals(List.of(Map.of("cleanroom_filter", 3), Map.of()), cfg.get("relic_levels"));
    }

    @Test
    void matchIsBookedWithSeatsAndLog() {
        matchedPair();
        String id = (String) a.last("matched").get("match_id");
        var e = economy.book().get(id);
        assertNotNull(e);
        assertEquals(0, e.seatOf(accountOf(a)));
        assertEquals(1, e.seatOf(accountOf(b)));
        assertFalse(e.solo);
        assertEquals(a.last("matched").get("config"), e.config);
        lobby.handle(b, j("{'t':'turn','n':4,'c':[1,1,0,0,0]}"));
        assertEquals(List.of(1, 1, 0, 0, 0), e.log.view().turns().get(1).get(4));
    }

    @Test
    void turnFromOtherSenderIsDropped() {
        matchedPair();
        int before = b.of("turn").size();
        lobby.handle(a, j("{'t':'turn','n':1,'c':[1,1,0,0,0]}"));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        lobby.handle(a, j("{'t':'turn','n':1,'c':[1,0,0,0,0,100,-1,1,0,0]}"));
        assertEquals(2, a.of("error").size());
        assertEquals(before, b.of("turn").size(), "릴레이 안 함");
        lobby.handle(a, j("{'t':'turn','n':1,'c':[1,0,0,0,0]}"));
        assertEquals(before + 1, b.of("turn").size());
    }

    FakeClient[] matchedPair() {
        enter(a, "v");
        enter(b, "v");
        lobby.handle(a, findRandom(0));
        lobby.handle(b, findRandom(0));
        assertNotNull(a.last("matched"));
        return new FakeClient[] {a, b};
    }

    @Test
    void leaveAfterTurnWithPartnerIsRecorded() {
        matchedPair();
        lobby.handle(a, turn(0));
        lobby.handle(a, leave());
        assertEquals(1, store.leavesSince(accountOf(a), 0).size());
        assertEquals(0, store.leavesSince(accountOf(b), 0).size());
        lobby.handle(b, leave());
        assertEquals(0, store.leavesSince(accountOf(b), 0).size(), "동료가 떠난 판은 안 센다");
    }

    @Test
    void leaveWithoutTurnIsNotRecorded() {
        matchedPair();
        lobby.handle(a, leave());
        assertEquals(0, store.leavesSince(accountOf(a), 0).size(), "늦게 잡힌 판에서 바로 나가기");
    }

    @Test
    void newRequestDuringMatchCountsAsLeave() {
        matchedPair();
        lobby.handle(a, turn(0));
        lobby.handle(a, createRoom(0));
        assertEquals(1, store.leavesSince(accountOf(a), 0).size(), "leave 대신 새 요청으로 피하지 못한다");
    }

    @Test
    void disconnectIsNotRecorded() {
        matchedPair();
        lobby.handle(a, turn(0));
        lobby.disconnected(a);
        assertEquals(0, store.leavesSince(accountOf(a), 0).size());
    }

    @Test
    void restrictedFindRandomButRoomsWork() {
        enter(a, "v");
        String id = accountOf(a);
        for (int i = 0; i < 3; i++) {
            accounts.recordLeave(id);
        }
        now += 60_000;
        lobby.handle(a, findRandom(0));
        assertEquals("MATCH_RESTRICTED", a.last("error").get("code"));
        assertEquals(240L, ((Number) a.last("error").get("seconds")).longValue());
        enter(b, "v");
        lobby.handle(b, findRandom(0));
        assertNull(b.last("matched"), "제한된 쪽은 대기열에 없다");
        lobby.handle(a, createRoom(0));
        assertNotNull(a.last("room_created"), "친구 방은 막지 않는다");
        now += 4 * 60_000;
        lobby.handle(a, findRandom(0));
        assertNotNull(a.last("matched"), "제한이 끝나면 된다");
    }

    // ---- 29 핑 입력 지연 ----

    int matchedDelay(int rttA, int rttB) {
        a.rtt = rttA;
        b.rtt = rttB;
        matchedPair();
        int da = ((Number) a.last("matched").get("delay")).intValue();
        assertEquals(da, ((Number) b.last("matched").get("delay")).intValue(), "두 자리 같은 D");
        return da;
    }

    @Test
    void matchedDelayFromBothRtts() {
        assertEquals(5, matchedDelay(180, 180));
    }

    @Test
    void matchedDelayWithOneUnknown() {
        assertEquals(5, matchedDelay(-1, 180));
    }

    @Test
    void matchedDelayBothUnknownIsMin() {
        assertEquals(3, matchedDelay(-1, -1));
    }

    // ---- 웨이퍼 (119 §3) ----

    void setWafers(FakeClient c, long wafers) {
        String acc = accountOf(c);
        economy.profile(acc);
        String data = store.profiles.get(acc).data().replace("\"wafers\":-1,\"wafer_at\":0",
                "\"wafers\":" + wafers + ",\"wafer_at\":" + now / 1000);
        store.profiles.put(acc, new AccountStore.StoredProfile(1, data));
    }

    @Test
    void shortOfWafersCannotQueueOrRoom() {
        helloBoth("v", "v");
        setWafers(a, 4);
        lobby.handle(a, findRandom(0));
        assertEquals("NO_WAFERS", a.last("error").get("code"));
        lobby.handle(b, findRandom(0));
        assertNull(b.last("matched"), "a는 큐에 없다");
        lobby.handle(a, createRoom(0));
        assertEquals(2, a.of("error").size());
        assertNull(a.last("room_created"));
        lobby.handle(b, j("{'t':'cancel'}"));
        lobby.handle(b, createRoom(0));
        lobby.handle(a, joinRoom((String) b.last("room_created").get("code")));
        assertEquals(3, a.of("error").size());
        assertEquals("NO_WAFERS", a.last("error").get("code"));
        assertNull(b.last("matched"));
    }

    @Test
    @SuppressWarnings("unchecked")
    void matchSpendsWafersOfBothAndPushesProfile() {
        matchedPair();
        assertEquals(25L, ((Map<String, Object>) a.last("profile").get("data")).get("wafers"));
        assertEquals(25L, ((Map<String, Object>) b.last("profile").get("data")).get("wafers"));
    }
}
