package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.auth.OidcVerifier;
import com.fabdefense.server.auth.SocialLogin;
import com.fabdefense.server.econ.TestEcon;
import java.util.List;
import java.util.Map;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 181 §4: auth 요청 (status·nonce·link·switch). 토큰은 개발용 가짜 fake:&lt;sub&gt;:&lt;nonce&gt; */
class LobbyAuthTest {
    MemoryAccountStore store;
    Accounts accounts;
    Lobby lobby;
    long now = 1_000_000_000L;
    int nextId = 1;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        accounts = new Accounts(store, new Random(11), () -> now, TestProps.props());
        SocialLogin social = new SocialLogin(accounts, store, new OidcVerifier(Map.of(), true), new Random(5),
                () -> now);
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> now), social);
    }

    FakeClient guest() {
        FakeClient c = new FakeClient();
        lobby.handle(c, hello("p3-1"));
        lobby.handle(c, register());
        return c;
    }

    static String accountOf(FakeClient c) {
        return (String) c.last("registered").get("account_id");
    }

    Map<String, Object> auth(FakeClient c, String body) {
        int id = nextId++;
        lobby.handle(c, j("{'t':'auth','id':" + id + (body.isEmpty() ? "" : ",") + body + "}"));
        Map<String, Object> r = c.last("auth_result");
        assertNotNull(r, "답이 온다");
        assertEquals(id, ((Number) r.get("id")).intValue());
        return r;
    }

    String nonce(FakeClient c) {
        Map<String, Object> r = auth(c, "'op':'nonce'");
        assertEquals(true, r.get("ok"));
        String n = (String) r.get("nonce");
        assertTrue(n.matches("[0-9a-f]{64}"));
        return n;
    }

    Map<String, Object> link(FakeClient c, String provider, String sub) {
        return auth(c, "'op':'link','provider':'" + provider + "','id_token':'fake:" + sub + ":" + nonce(c) + "'");
    }

    /** 248 §11-2: nonce를 받은 노드와 link를 받는 노드가 달라도 된다 (nonce는 DB), 표도 다른 노드에서 한 번 */
    @Test
    void nonceAndTicketWorkAcrossNodes() {
        SocialLogin other = new SocialLogin(accounts, store, new OidcVerifier(Map.of(), true), new Random(9),
                () -> now);
        Lobby node2 = new Lobby(TestProps.props(), new Random(8), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> now), other);
        FakeClient a = guest();
        String n = nonce(a);
        FakeClient a2 = new FakeClient();
        node2.handle(a2, helloAs("p3-1", accountOf(a), (String) a.last("registered").get("secret")));
        node2.handle(a2, j("{'t':'auth','id':1,'op':'link','provider':'google','id_token':'fake:g9:" + n + "'}"));
        assertEquals(true, a2.last("auth_result").get("ok"), "다른 노드에서 받은 nonce로 연결");
        node2.handle(a2, j("{'t':'auth','id':2,'op':'link','provider':'apple','id_token':'fake:ap:" + n + "'}"));
        assertEquals("BAD_TOKEN", a2.last("auth_result").get("code"), "nonce는 한 번");

        FakeClient b = guest();
        Map<String, Object> r = link(b, "google", "g9");
        assertEquals("LINKED_ELSEWHERE", r.get("code"));
        String ticket = (String) r.get("ticket");
        FakeClient b2 = new FakeClient();
        node2.handle(b2, helloAs("p3-1", accountOf(b), (String) b.last("registered").get("secret")));
        node2.handle(b2, j("{'t':'auth','id':3,'op':'switch','ticket':'" + ticket + "'}"));
        assertEquals(true, b2.last("auth_result").get("ok"));
        assertEquals(accountOf(a), b2.last("auth_result").get("account_id"));
        auth(b, "'op':'switch','ticket':'" + ticket + "'");
        assertEquals("BAD_TICKET", b.last("auth_result").get("code"), "표는 한 번 (다른 노드에서 썼다)");
    }

    @Test
    void linkThenStatusShowsProvider() {
        FakeClient a = guest();
        assertEquals(List.of(), auth(a, "'op':'status'").get("linked"));
        Map<String, Object> r = link(a, "google", "g1");
        assertEquals(true, r.get("ok"));
        assertEquals(List.of("google"), r.get("linked"));
        assertEquals(List.of("google"), auth(a, "'op':'status'").get("linked"));
        assertEquals(accountOf(a), store.identityAccount("google", "g1"));
        assertEquals(true, link(a, "google", "g1").get("ok"), "같은 계정에 다시 붙이면 성공");
    }

    @Test
    void secondIdentityOfSameProviderIsRefused() {
        FakeClient a = guest();
        link(a, "google", "g1");
        Map<String, Object> r = link(a, "google", "g2");
        assertEquals(false, r.get("ok"));
        assertEquals("ALREADY_LINKED", r.get("code"));
        assertEquals(true, link(a, "apple", "a1").get("ok"), "다른 제공자는 된다");
    }

    @Test
    void nonceMustMatchAndIsUsedOnce() {
        FakeClient a = guest();
        String n = nonce(a);
        Map<String, Object> bad = auth(a, "'op':'link','provider':'google','id_token':'fake:g1:wrong'");
        assertEquals("BAD_TOKEN", bad.get("code"));
        Map<String, Object> again = auth(a, "'op':'link','provider':'google','id_token':'fake:g1:" + n + "'");
        assertEquals("BAD_TOKEN", again.get("code"), "틀린 시도에도 nonce는 없어진다");
        assertNull(store.identityAccount("google", "g1"));
    }

    @Test
    void nonceExpires() {
        FakeClient a = guest();
        String n = nonce(a);
        now += SocialLogin.TTL_MS + 1;
        assertEquals("BAD_TOKEN",
                auth(a, "'op':'link','provider':'google','id_token':'fake:g1:" + n + "'").get("code"));
    }

    @Test
    void nonceSurvivesReconnect() {
        FakeClient a = guest();
        String n = nonce(a);
        String secret = (String) a.last("registered").get("secret");
        FakeClient a2 = new FakeClient();
        lobby.handle(a2, helloAs("p3-1", accountOf(a), secret));
        assertEquals(true, auth(a2, "'op':'link','provider':'google','id_token':'fake:g1:" + n + "'").get("ok"),
                "로그인 창을 보는 동안 연결이 바뀌어도 된다");
    }

    @Test
    void linkedElsewhereGivesTicketAndSwitchMovesDevice() {
        FakeClient old = guest();
        String oldAccount = accountOf(old);
        String oldSecret = (String) old.last("registered").get("secret");
        link(old, "google", "g1");

        FakeClient fresh = guest();
        String freshAccount = accountOf(fresh);
        Map<String, Object> r = link(fresh, "google", "g1");
        assertEquals(false, r.get("ok"));
        assertEquals("LINKED_ELSEWHERE", r.get("code"));
        String ticket = (String) r.get("ticket");
        assertTrue(ticket.matches("[0-9a-f]{32}"));
        assertEquals(List.of(), store.identities(freshAccount), "바꾸기 전엔 아무것도 안 붙는다");

        Map<String, Object> s = auth(fresh, "'op':'switch','ticket':'" + ticket + "'");
        assertEquals(true, s.get("ok"));
        assertEquals(oldAccount, s.get("account_id"));
        String newSecret = (String) s.get("secret");
        assertNotEquals(oldSecret, newSecret);
        assertEquals(List.of("google"), auth(fresh, "'op':'status'").get("linked"), "이 연결은 곧바로 그 계정");

        assertTrue(accounts.verify(oldAccount, newSecret), "새 기기 키");
        assertTrue(accounts.verify(oldAccount, oldSecret), "원래 기기는 그대로");
        FakeClient again = new FakeClient();
        lobby.handle(again, helloAs("p3-1", oldAccount, newSecret));
        assertEquals(1, again.of("welcome").size());

        assertEquals("BAD_TICKET", auth(fresh, "'op':'switch','ticket':'" + ticket + "'").get("code"), "한 번만");
    }

    @Test
    void ticketBelongsToItsAccountAndExpires() {
        FakeClient old = guest();
        link(old, "google", "g1");
        FakeClient fresh = guest();
        String ticket = (String) link(fresh, "google", "g1").get("ticket");
        FakeClient thief = guest();
        assertEquals("BAD_TICKET", auth(thief, "'op':'switch','ticket':'" + ticket + "'").get("code"));

        String t2 = (String) link(fresh, "google", "g1").get("ticket");
        now += SocialLogin.TTL_MS + 1;
        assertEquals("BAD_TICKET", auth(fresh, "'op':'switch','ticket':'" + t2 + "'").get("code"));
    }

    @Test
    void authNeedsLoginAndValidInput() {
        FakeClient c = new FakeClient();
        lobby.handle(c, j("{'t':'auth','id':1,'op':'status'}"));
        assertEquals("BAD_REQUEST", c.last("error").get("code"), "hello 전");
        lobby.handle(c, hello("p3-1"));
        lobby.handle(c, j("{'t':'auth','id':1,'op':'status'}"));
        assertEquals("AUTH_REQUIRED", c.last("error").get("code"));

        FakeClient a = guest();
        for (String bad : List.of("{'t':'auth','op':'status'}", "{'t':'auth','id':1,'op':'what'}",
                "{'t':'auth','id':1,'op':'link','provider':'facebook','id_token':'x'}",
                "{'t':'auth','id':1,'op':'link','provider':'google'}",
                "{'t':'auth','id':1,'op':'link','provider':'google','id_token':'" + "x".repeat(8193) + "'}",
                "{'t':'auth','id':1,'op':'link','provider':'apple','id_token':'x','auth_code':3}",
                "{'t':'auth','id':1,'op':'link','provider':'apple','id_token':'x','auth_code':'" + "c".repeat(1025) + "'}",
                "{'t':'auth','id':1,'op':'switch'}")) {
            a.sent.clear();
            lobby.handle(a, j(bad));
            assertEquals("BAD_REQUEST", a.last("error").get("code"), bad.substring(0, Math.min(60, bad.length())));
        }
    }

    @Test
    void withoutSocialLoginEverythingIsOff() {
        Lobby plain = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> now));
        FakeClient c = new FakeClient();
        plain.handle(c, hello("p3-1"));
        plain.handle(c, register());
        plain.handle(c, j("{'t':'auth','id':3,'op':'nonce'}"));
        assertEquals("PROVIDER_OFF", c.last("auth_result").get("code"));
    }

    /** 최종 리뷰 I3: 판 중에는 계정을 바꾸지 않는다 (나가기 제재·판 기록이 다른 계정으로 갈라진다) */
    @Test
    void switchRefusedInMatch() {
        FakeClient old = guest();
        link(old, "google", "g1");
        FakeClient a = guest();
        FakeClient b = guest();
        String ticket = (String) link(a, "google", "g1").get("ticket");
        lobby.handle(a, findRandom(0));
        lobby.handle(b, findRandom(0));
        assertNotNull(a.last("matched"));
        Map<String, Object> r = auth(a, "'op':'switch','ticket':'" + ticket + "'");
        assertEquals(false, r.get("ok"));
        assertEquals("IN_MATCH", r.get("code"));
        assertEquals(List.of(), store.keyHashes(accountOf(old)), "새 기기 키를 만들지 않는다");
    }

    // ---- 계정 삭제 (240 §2-2) ----

    @Test
    void deleteRemovesAccountAndLogsOutEveryConnection() {
        FakeClient a = guest();
        String account = accountOf(a);
        String secret = (String) a.last("registered").get("secret");
        link(a, "google", "g1");
        lobby.handle(a, profileGet());
        assertNotNull(store.loadProfile(account));
        FakeClient other = new FakeClient();
        lobby.handle(other, helloAs("p3-1", account, secret));
        assertNotNull(other.last("welcome"));

        Map<String, Object> r = auth(a, "'op':'delete'");
        assertEquals(true, r.get("ok"));
        assertEquals(true, r.get("deleted"));
        assertNull(store.secretHash(account));
        assertNull(store.loadProfile(account));
        assertNull(store.identityAccount("google", "g1"));

        lobby.handle(a, profileGet());
        assertEquals("AUTH_REQUIRED", a.last("error").get("code"), "이 연결은 로그인이 풀린다");
        lobby.handle(other, profileGet());
        assertEquals("AUTH_REQUIRED", other.last("error").get("code"), "같은 계정의 다른 기기도");
        assertNull(store.loadProfile(account), "프로필이 다시 생기지 않는다");
        FakeClient again = new FakeClient();
        lobby.handle(again, helloAs("p3-1", account, secret));
        assertEquals("AUTH_FAILED", again.last("error").get("code"), "옛 키로는 들어올 수 없다");

        FakeClient fresh = guest();
        assertEquals(true, link(fresh, "google", "g1").get("ok"), "풀린 외부 계정은 다른 계정에 다시 붙는다");
    }

    @Test
    void deleteWorksWithoutSocialLogin() {
        Lobby plain = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> now));
        FakeClient c = new FakeClient();
        plain.handle(c, hello("p3-1"));
        plain.handle(c, register());
        String account = accountOf(c);
        plain.handle(c, j("{'t':'auth','id':3,'op':'delete'}"));
        assertEquals(true, c.last("auth_result").get("ok"));
        assertNull(store.secretHash(account));
    }

    @Test
    void deleteRefusedInMatchAndNeedsLogin() {
        FakeClient a = guest();
        FakeClient b = guest();
        lobby.handle(a, findRandom(0));
        lobby.handle(b, findRandom(0));
        assertNotNull(a.last("matched"));
        Map<String, Object> r = auth(a, "'op':'delete'");
        assertEquals("IN_MATCH", r.get("code"));
        assertNotNull(store.secretHash(accountOf(a)), "지우지 않는다");

        FakeClient anon = new FakeClient();
        lobby.handle(anon, hello("p3-1"));
        lobby.handle(anon, j("{'t':'auth','id':9,'op':'delete'}"));
        assertEquals("AUTH_REQUIRED", anon.last("error").get("code"));
    }

    @Test
    void ticketToDeletedAccountIsDropped() {
        FakeClient old = guest();
        link(old, "google", "g1");
        FakeClient fresh = guest();
        String ticket = (String) link(fresh, "google", "g1").get("ticket");
        auth(old, "'op':'delete'");
        Map<String, Object> r = auth(fresh, "'op':'switch','ticket':'" + ticket + "'");
        assertEquals("BAD_TICKET", r.get("code"));
        assertEquals(List.of(), store.keyHashes(accountOf(old)), "지운 계정에 기기 키가 생기지 않는다");
    }

    @Test
    void deleteLeavesQueue() {
        FakeClient a = guest();
        lobby.handle(a, findRandom(0));
        auth(a, "'op':'delete'");
        lobby.handle(a, register());
        FakeClient b = guest();
        lobby.handle(b, findRandom(0));
        assertNull(b.last("matched"), "지운 계정의 대기는 빠졌다");
    }
}
