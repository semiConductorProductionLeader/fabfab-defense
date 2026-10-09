package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.TestEcon;
import java.util.Map;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/** 여러 노드 매칭·드레인 (구현사항 248 §5·§8): Lobby 둘(n1·n2)이 메모리 ClusterStore 하나를 나눠 쓴다. */
class ClusterLobbyTest {
    static final String V = "p6-1";
    MemoryAccountStore accountsStore;
    Accounts accounts;
    MemoryClusterStore store;
    long now = 1_000_000_000L;
    Lobby n1;
    Lobby n2;

    @BeforeEach
    void setUp() {
        accountsStore = new MemoryAccountStore();
        accounts = new Accounts(accountsStore, new Random(11), () -> now, TestProps.props());
        store = new MemoryClusterStore(60_000);
        n1 = node("n1");
        n2 = node("n2");
    }

    Lobby node(String id) {
        return new Lobby(TestProps.props(), new Random(id.hashCode()), new FakeTimers(), accounts,
                TestEcon.economy(accountsStore, () -> now), null, new Cluster(id, store, 2, 15_000, () -> now));
    }

    static JsonNode helloRoute(String account, String secret) {
        String creds = account == null ? "" : ",'account_id':'" + account + "','secret':'" + secret + "'";
        return j("{'t':'hello','version':'" + V + "','route':1" + creds + "}");
    }

    static JsonNode find(int difficulty, String ticket, int hop) {
        String t = ticket == null ? "" : ",'ticket':'" + ticket + "'";
        return j("{'t':'find_random','difficulty':" + difficulty + t + ",'hop':" + hop + "}");
    }

    /** 새 계정으로 들어온 연결 (route = redirect를 안다) */
    static final class Player {
        FakeClient c = new FakeClient();
        String account;
        String secret;
    }

    Player enter(Lobby l, boolean route) {
        Player p = new Player();
        l.handle(p.c, route ? helloRoute(null, null) : hello(V));
        l.handle(p.c, register());
        Map<String, Object> r = p.c.last("registered");
        p.account = (String) r.get("account_id");
        p.secret = (String) r.get("secret");
        return p;
    }

    /** redirect를 받은 쪽이 그 노드에 새로 붙는다 */
    FakeClient reconnect(Lobby l, Player p) {
        p.c = new FakeClient();
        l.handle(p.c, helloRoute(p.account, p.secret));
        return p.c;
    }

    @Test
    void welcomeCarriesNode() {
        Player a = enter(n1, true);
        assertEquals("n1", a.c.last("welcome").get("node"));
        assertNull(a.c.last("welcome").get("draining"));
    }

    @Test
    void sameNodePlayersPairLocally() {
        Player a = enter(n1, true);
        Player b = enter(n1, true);
        n1.handle(a.c, findRandom(0));
        assertEquals(1, store.tickets(), "기다리는 표 하나");
        n1.handle(b.c, findRandom(0));
        assertEquals(0, a.c.last("matched").get("player"));
        assertEquals("n1", a.c.last("matched").get("node"));
        assertEquals("n1", b.c.last("matched").get("node"));
        assertEquals(0, store.tickets(), "짝이 되면 표를 지운다");
    }

    @Test
    void playerOnOtherNodeIsRedirectedToWaiter() {
        Player a = enter(n1, true);
        Player b = enter(n2, true);
        n1.handle(a.c, findRandom(1));
        n2.handle(b.c, findRandom(1));
        Map<String, Object> r = b.c.last("redirect");
        assertNotNull(r);
        assertEquals("n1", r.get("node"));
        String ticket = (String) r.get("ticket");
        assertNotNull(ticket);
        assertNull(b.c.last("matched"));
        assertEquals(0, n2.drainStatus(0).waiting(), "옮겨 간 쪽은 n2에서 기다리지 않는다");

        FakeClient b2 = reconnect(n1, b);
        n1.handle(b2, find(1, ticket, 1));
        Map<String, Object> ma = a.c.last("matched");
        Map<String, Object> mb = b2.last("matched");
        assertNotNull(ma);
        assertNotNull(mb);
        assertEquals(0, ma.get("player"), "먼저 기다린 쪽이 자리 0");
        assertEquals(1, mb.get("player"));
        assertEquals(ma.get("match_id"), mb.get("match_id"));
        assertEquals("n1", mb.get("node"));
        assertEquals(0, store.tickets());
        assertEquals(1, n1.matchCount());
        assertEquals(0, n2.matchCount());
    }

    @Test
    void waiterLeftBeforeRedirectedPlayerArrives() {
        Player a = enter(n1, true);
        Player b = enter(n2, true);
        n1.handle(a.c, findRandom(0));
        n2.handle(b.c, findRandom(0));
        String ticket = (String) b.c.last("redirect").get("ticket");
        n1.handle(a.c, j("{'t':'cancel'}"));
        assertEquals(0, store.tickets());
        FakeClient b2 = reconnect(n1, b);
        n1.handle(b2, find(0, ticket, 1));
        assertNull(b2.last("matched"));
        assertNull(b2.last("redirect"));
        assertEquals(1, n1.drainStatus(0).waiting(), "옮겨 온 쪽이 기다린다");
        assertEquals(1, store.tickets());
    }

    @Test
    void clientWithoutRouteStaysOnItsNode() {
        Player a = enter(n1, false);
        Player b = enter(n2, false);
        n1.handle(a.c, findRandom(0));
        n2.handle(b.c, findRandom(0));
        assertNull(b.c.last("redirect"), "옛 클라이언트에게 redirect를 보내지 않는다");
        assertEquals(2, store.tickets());
        n2.sweep();
        assertNull(b.c.last("redirect"), "sweep도 옛 클라이언트를 옮기지 않는다");
        // 새 클라이언트: 같은 노드에서 기다리는 사람이 먼저, 그다음은 다른 노드의 표로 옮겨 간다
        Player c = enter(n2, true);
        n2.handle(c.c, findRandom(0));
        assertNotNull(b.c.last("matched"));
        Player d = enter(n2, true);
        n2.handle(d.c, findRandom(0));
        assertEquals("n1", d.c.last("redirect").get("node"));
    }

    @Test
    void hopLimitKeepsRequestOnNode() {
        Player a = enter(n1, true);
        Player b = enter(n2, true);
        n1.handle(a.c, findRandom(0));
        n2.handle(b.c, find(0, null, 2));
        assertNull(b.c.last("redirect"), "hop 한도면 더 옮기지 않는다");
        assertEquals(1, n2.drainStatus(0).waiting());
    }

    @Test
    void roomOnOtherNodeRedirectsJoiner() {
        Player host = enter(n1, true);
        Player guest = enter(n2, true);
        n1.handle(host.c, createRoom(1));
        String code = (String) host.c.last("room_created").get("code");
        assertEquals("n1", store.roomNode(code, now));
        n2.handle(guest.c, joinRoom(code));
        assertEquals("n1", guest.c.last("redirect").get("node"));
        FakeClient g2 = reconnect(n1, guest);
        n1.handle(g2, j("{'t':'join_room','code':'" + code + "','hop':1}"));
        assertEquals("n1", g2.last("matched").get("node"));
        assertEquals(0, host.c.last("matched").get("player"));
        assertNull(store.roomNode(code, now), "짝이 되면 코드를 푼다");
    }

    @Test
    void unknownRoomAndOldClientGetNotFound() {
        Player host = enter(n1, true);
        n1.handle(host.c, createRoom(0));
        String code = (String) host.c.last("room_created").get("code");
        Player old = enter(n2, false);
        n2.handle(old.c, joinRoom(code));
        assertEquals("ROOM_NOT_FOUND", old.c.last("error").get("code"), "옛 클라이언트는 다른 노드 방에 못 간다");
        Player x = enter(n2, true);
        n2.handle(x.c, joinRoom("ZZZZZZ"));
        assertEquals("ROOM_NOT_FOUND", x.c.last("error").get("code"));
    }

    @Test
    void roomCodeReleasedOnCancelAndDisconnect() {
        Player host = enter(n1, true);
        n1.handle(host.c, createRoom(0));
        String code = (String) host.c.last("room_created").get("code");
        n1.handle(host.c, j("{'t':'cancel'}"));
        assertNull(store.roomNode(code, now));
        n1.handle(host.c, createRoom(0));
        String code2 = (String) host.c.last("room_created").get("code");
        n1.disconnected(host.c);
        assertNull(store.roomNode(code2, now));
        Player a = enter(n1, true);
        n1.handle(a.c, findRandom(0));
        n1.disconnected(a.c);
        assertEquals(0, store.tickets(), "끊기면 표를 지운다");
    }

    @Test
    void claimedTicketReopensWhenClaimerNeverArrives() {
        Player a = enter(n1, true);
        Player b = enter(n2, true);
        n1.handle(a.c, findRandom(0));
        n2.handle(b.c, findRandom(0));
        String ticket = (String) b.c.last("redirect").get("ticket");
        assertTrue(store.isClaimed(ticket));
        now += 16_000;
        n1.sweep();
        assertFalse(store.isClaimed(ticket), "잡아 간 쪽이 안 오면 다시 연다");
        Player c = enter(n2, true);
        n2.handle(c.c, findRandom(0));
        assertEquals(ticket, c.c.last("redirect").get("ticket"));
    }

    @Test
    void staleNodeTicketsAreIgnored() {
        Player a = enter(n1, true);
        n1.handle(a.c, findRandom(0));
        now += 61_000; // n1이 살려 두지 않았다 (꺼짐)
        Player c = enter(n2, true);
        n2.handle(c.c, findRandom(0));
        assertNull(c.c.last("redirect"));
        assertEquals(1, n2.drainStatus(0).waiting());
    }

    @Test
    void sweepMovesLaterWaiterToOlderTicketOnOtherNode() {
        Player a = enter(n1, true);
        Player x = enter(n2, true);
        Player b = enter(n2, true);
        n1.handle(a.c, findRandom(0));
        n2.handle(x.c, findRandom(0)); // a의 표를 잡고 오지 않는다
        now += 1000;
        n2.handle(b.c, findRandom(0)); // a는 잡혀 있어 b는 n2에서 기다린다
        assertEquals(1, n2.drainStatus(0).waiting());
        now += 16_000;
        n1.sweep(); // a 다시 열림
        n2.sweep(); // b(늦게 옴)가 a로 옮겨 간다
        Map<String, Object> r = b.c.last("redirect");
        assertNotNull(r);
        assertEquals("n1", r.get("node"));
        assertEquals(0, n2.drainStatus(0).waiting());
        FakeClient b2 = reconnect(n1, b);
        n1.handle(b2, find(0, (String) r.get("ticket"), 1));
        assertNotNull(b2.last("matched"));
        assertNotNull(a.c.last("matched"));
        n1.sweep();
        assertNull(a.c.last("redirect"), "먼저 온 쪽은 옮기지 않는다");
    }

    @Test
    void sweepKeepsLiveRowsAndDropsOrphans() {
        Player a = enter(n1, true);
        n1.handle(a.c, findRandom(0));
        Player h = enter(n1, true);
        n1.handle(h.c, createRoom(0));
        String code = (String) h.c.last("room_created").get("code");
        store.takeOrPut("orphan|0", "orphan", "n1", true, ClusterStore.Scope.SELF, now); // n1이 모르는 줄
        for (int i = 0; i < 20; i++) {
            now += 5000;
            n1.sweep();
        }
        assertEquals(1, store.tickets(), "기다리는 a의 표만 남는다");
        assertEquals("n1", store.roomNode(code, now));
    }

    @Test
    void drainMovesWaitersAndRefusesNewMatches() {
        Player a = enter(n1, true);
        Player old = enter(n1, false);
        Player idle = enter(n1, true);
        n1.handle(a.c, findRandom(0));
        n1.handle(old.c, findRandom(1));
        Lobby.DrainStatus s = n1.startDrain(3_600_000);
        assertTrue(s.draining());
        assertEquals(0, s.waiting());
        assertEquals("", a.c.last("redirect").get("node"), "다른 노드 표가 없으면 게이트웨이로");
        assertEquals("DRAINING", old.c.last("error").get("code"));
        assertEquals("n1", idle.c.last("draining").get("node"));
        assertNull(a.c.last("draining"), "옮긴 사람에게는 draining을 따로 보내지 않는다");
        assertEquals(0, store.tickets());
        assertTrue(n1.draining());

        Player late = enter(n1, true);
        assertEquals(true, late.c.last("welcome").get("draining"));
        n1.handle(late.c, findRandom(0));
        assertEquals("", late.c.last("redirect").get("node"));
        n1.handle(late.c, createRoom(0));
        assertEquals(2, late.c.of("redirect").size());
        assertEquals(0, n1.drainStatus(0).rooms());

        n1.stopDrain(0);
        assertFalse(n1.draining());
        n1.handle(late.c, findRandom(0));
        assertEquals(1, n1.drainStatus(0).waiting());
    }

    @Test
    void drainingNodeSendsNewPlayerToWaiterElsewhere() {
        Player b = enter(n2, true);
        n2.handle(b.c, findRandom(0));
        n1.startDrain(0);
        Player c = enter(n1, true);
        n1.handle(c.c, findRandom(0));
        Map<String, Object> r = c.c.last("redirect");
        assertEquals("n2", r.get("node"));
        assertNotNull(r.get("ticket"));
        Player old = enter(n1, false);
        n1.handle(old.c, findRandom(0));
        assertEquals("DRAINING", old.c.last("error").get("code"));
    }

    @Test
    void drainClosesRoomsAndTellsHost() {
        Player host = enter(n1, true);
        n1.handle(host.c, createRoom(0));
        String code = (String) host.c.last("room_created").get("code");
        n1.startDrain(3_600_000);
        assertEquals("ROOM_CLOSED", host.c.last("error").get("code"), "방장은 방을 다시 만든다");
        assertNull(host.c.last("draining"));
        assertEquals(0, n1.drainStatus(3_600_000).rooms());
        assertNull(store.roomNode(code, now), "코드를 푼다");
        Player g = enter(n1, true);
        n1.handle(g.c, joinRoom(code));
        assertEquals("ROOM_NOT_FOUND", g.c.last("error").get("code"), "드레인 중에는 들어가지 않는다");
        n1.handle(host.c, createRoom(0));
        assertEquals("", host.c.last("redirect").get("node"), "다른 노드에서 다시 만든다");
    }

    @Test
    void drainingNodeCountsRunningMatches() {
        Player host = enter(n1, true);
        n1.handle(host.c, createRoom(0));
        String code = (String) host.c.last("room_created").get("code");
        Player g = enter(n1, true);
        n1.handle(g.c, joinRoom(code));
        assertNotNull(g.c.last("matched"));
        n1.startDrain(3_600_000);
        Lobby.DrainStatus s = n1.drainStatus(3_600_000);
        assertEquals(1, s.matches());
        assertEquals(0, s.openResults(), "317 §4-4: 장부가 DB라 이 노드에서만 받을 결과가 없다 — 늘 0");
    }

    @Test
    void lastReadyNodeDrainingRefusesWithoutHops() {
        n2.startDrain(0); // n2도 드레인 중: 받을 노드가 없다
        Player a = enter(n1, true);
        n1.handle(a.c, findRandom(0));
        n1.startDrain(0);
        assertEquals("DRAINING", a.c.last("error").get("code"), "헛걸음 redirect 없이");
        assertNull(a.c.last("redirect"));
        Player b = enter(n1, true);
        n1.handle(b.c, findRandom(0));
        assertEquals("DRAINING", b.c.last("error").get("code"));
        n1.handle(b.c, createRoom(0));
        assertNull(b.c.last("redirect"));
        n2.stopDrain(0);
        n1.sweep();
        n1.handle(b.c, findRandom(0));
        assertEquals("", b.c.last("redirect").get("node"), "받을 노드가 생기면 다시 옮긴다");
    }

    @Test
    void sweepMovesNewClientToOldClientThatCannotMove() {
        Player a = enter(n1, true);
        n1.handle(a.c, findRandom(0)); // 먼저 온 새 클라이언트
        now += 1000;
        Player old = enter(n2, false);
        n2.handle(old.c, findRandom(0)); // 늦게 온 옛 클라이언트: n2에서만 기다린다
        assertEquals(1, n2.drainStatus(0).waiting());
        n1.sweep();
        assertNull(a.c.last("redirect"), "첫 sweep은 늦게 온 쪽을 기다린다");
        n2.sweep();
        n1.sweep();
        Map<String, Object> r = a.c.last("redirect");
        assertNotNull(r, "상대가 못 옮기면 먼저 온 쪽이 옮긴다");
        assertEquals("n2", r.get("node"));
        FakeClient a2 = reconnect(n2, a);
        n2.handle(a2, find(0, (String) r.get("ticket"), 1));
        assertNotNull(a2.last("matched"));
        assertNotNull(old.c.last("matched"));
    }

    @Test
    void singleNodeModeIsUnchangedAndDrainRefuses() {
        Lobby one = new Lobby(TestProps.props(), new Random(3), new FakeTimers(), accounts,
                TestEcon.economy(accountsStore, () -> now));
        FakeClient a = new FakeClient();
        one.handle(a, helloRoute(null, null));
        one.handle(a, register());
        assertEquals(Map.of("t", "welcome"), a.last("welcome"), "한 대 모드는 welcome이 그대로");
        FakeClient b = new FakeClient();
        one.handle(b, hello(V));
        one.handle(b, register());
        one.handle(a, findRandom(0));
        one.handle(b, findRandom(0));
        assertNull(a.last("matched").get("node"));
        FakeClient c = new FakeClient();
        one.handle(c, hello(V));
        one.handle(c, register());
        one.handle(c, findRandom(1));
        one.startDrain(0);
        assertEquals("DRAINING", c.last("error").get("code"));
        assertNull(c.last("draining"));
        one.handle(c, createRoom(0));
        assertEquals(2, c.of("error").size());
        assertNull(one.drainStatus(0).node());
    }

    @Test
    void badRouteFieldsAreBadRequests() {
        FakeClient a = new FakeClient();
        n1.handle(a, j("{'t':'hello','version':'v','route':2}"));
        assertEquals("BAD_REQUEST", a.last("error").get("code"));
        Player p = enter(n1, true);
        n1.handle(p.c, j("{'t':'find_random','difficulty':0,'hop':10}"));
        assertEquals("BAD_REQUEST", p.c.last("error").get("code"));
        n1.handle(p.c, j("{'t':'find_random','difficulty':0,'ticket':'" + "x".repeat(33) + "'}"));
        assertEquals(2, p.c.of("error").size());
    }

    // ---- 노드 사이 사건 (317 §3) ----

    /** 317 §3: n2에서 계정을 지우면 n1에 붙은 같은 계정의 연결도 다음 sweep에 로그아웃 (AUTH_REQUIRED) */
    @Test
    void deleteOnOtherNodeLogsOutHere() {
        Player a = enter(n1, true);
        n1.handle(a.c, profileGet());
        assertNotNull(a.c.last("profile"));
        Player b = enter(n1, true);
        assertTrue(n2.deleteAccount(a.account));
        assertEquals(1, accountsStore.nodeEvents.size());
        assertEquals("logout", accountsStore.nodeEvents.get(0).kind());
        assertEquals("n2", accountsStore.nodeEvents.get(0).node());
        n2.sweep();
        n1.sweep();
        n1.handle(a.c, profileGet());
        assertEquals("AUTH_REQUIRED", a.c.last("error").get("code"), "다른 노드의 logout 사건");
        n1.handle(b.c, profileGet());
        assertNotNull(b.c.last("profile"), "다른 계정은 그대로");
        n1.sweep();
        assertEquals(1, b.c.of("profile").size(), "사건은 한 번만 처리");
    }

    /** 317 §3: logout 사건이 오기 전에 지운 계정의 요청이 오면 DB가 막는다 (29 §3) → 로그인을 풀고 AUTH_REQUIRED, 연결은 산다 */
    @Test
    void deletedElsewhereBeforeSweepIsLoggedOutOnRequest() {
        Player a = enter(n1, true);
        assertTrue(n2.deleteAccount(a.account));
        n1.handle(a.c, profileGet());
        assertEquals("AUTH_REQUIRED", a.c.last("error").get("code"));
        assertNull(a.c.last("profile"));
        a.c.sent.clear();
        n1.handle(a.c, profileGet());
        assertEquals("AUTH_REQUIRED", a.c.last("error").get("code"), "로그인이 풀렸다");
        int before = n1.clientCount();
        n1.sweep();
        n1.handle(a.c, j("{'t':'ping'}"));
        assertEquals(before, n1.clientCount(), "연결은 산다 (앱이 다시 로그인한다)");
    }

    /** 317 §3: profile 사건 — 그 계정의 연결이 있는 노드만 새 프로필을 보낸다, 자기 사건은 다시 읽지 않는다 */
    @Test
    void profileEventPushesToOtherNodeConnections() {
        Player a = enter(n1, true);
        Player b = enter(n1, true);
        a.c.sent.clear();
        n2.pushProfile(a.account, Map.of("t", "profile", "rev", 9L));
        assertEquals(1, accountsStore.nodeEvents.size());
        assertEquals("profile", accountsStore.nodeEvents.get(0).kind());
        n2.sweep();
        n1.sweep();
        Map<String, Object> got = a.c.last("profile");
        assertNotNull(got, "n1의 연결이 받는다");
        assertNotEquals(9L, got.get("rev"), "DB에서 읽은 지금 프로필 (다른 노드의 메시지 그대로가 아니다)");
        assertNull(b.c.last("profile"));
        assertEquals(1, accountsStore.nodeEvents.size(), "받은 쪽은 사건을 다시 적지 않는다 (핑퐁 없음)");
        n1.sweep();
        assertEquals(1, a.c.of("profile").size(), "한 번만");
        n1.pushProfile(a.account, Map.of("t", "profile", "rev", 10L));
        assertEquals(10L, a.c.last("profile").get("rev"), "이 노드의 연결은 바로 받는다");
        assertEquals(2, accountsStore.nodeEvents.size());
        n1.sweep();
        assertEquals(2, a.c.of("profile").size(), "자기 사건은 읽지 않는다");
    }

    /** 317 §3: 켜기 전 사건은 건너뛴다 */
    @Test
    void nodeStartsAfterOldEvents() {
        Player a = enter(n1, true);
        accountsStore.addNodeEvent("logout", a.account, "n9", now);
        Lobby n3 = node("n3");
        n3.sweep();
        n1.sweep();
        n1.handle(a.c, profileGet());
        assertEquals("AUTH_REQUIRED", a.c.last("error").get("code"), "n1은 켜진 뒤의 사건이라 처리");
        Player b = enter(n3, true);
        accountsStore.addNodeEvent("logout", b.account, "n9", now);
        n3.sweep();
        n3.handle(b.c, profileGet());
        assertEquals("AUTH_REQUIRED", b.c.last("error").get("code"));
    }
}
