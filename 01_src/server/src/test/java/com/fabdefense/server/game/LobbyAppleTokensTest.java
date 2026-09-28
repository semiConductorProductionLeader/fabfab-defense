package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.auth.AppleTokens;
import com.fabdefense.server.auth.FakeAppleServer;
import com.fabdefense.server.auth.OidcVerifier;
import com.fabdefense.server.auth.SocialLogin;
import com.fabdefense.server.econ.TestEcon;
import java.net.http.HttpClient;
import java.time.Duration;
import java.util.Map;
import java.util.Random;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 244 §4-4·§4-5: 애플 link의 auth_code → 뒤에서 교환·저장, 계정 삭제 → 뒤에서 폐기. 답은 애플을 기다리지 않는다 */
class LobbyAppleTokensTest {
    MemoryAccountStore store;
    Accounts accounts;
    Lobby lobby;
    FakeAppleServer apple;
    ExecutorService worker;
    long now = 1_000_000_000L;
    int nextId = 1;

    @BeforeEach
    void setUp() throws Exception {
        store = new MemoryAccountStore();
        accounts = new Accounts(store, new Random(11), () -> now, TestProps.props());
        apple = new FakeAppleServer();
        worker = Executors.newSingleThreadExecutor();
        AppleTokens tokens = new AppleTokens(apple.config(FakeAppleServer.newKey()), null, store,
                HttpClient.newHttpClient(), Duration.ofSeconds(20), System::currentTimeMillis, worker);
        SocialLogin social = new SocialLogin(accounts, store, new OidcVerifier(Map.of(), true), new Random(5),
                () -> now, tokens);
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> now), social);
    }

    @AfterEach
    void tearDown() {
        apple.close();
        worker.shutdownNow();
    }

    FakeClient guest() {
        FakeClient c = new FakeClient();
        lobby.handle(c, hello("p3-1"));
        lobby.handle(c, register());
        return c;
    }

    Map<String, Object> auth(FakeClient c, String body) {
        int id = nextId++;
        lobby.handle(c, j("{'t':'auth','id':" + id + "," + body + "}"));
        Map<String, Object> r = c.last("auth_result");
        assertNotNull(r, "답이 바로 온다");
        assertEquals(id, ((Number) r.get("id")).intValue());
        return r;
    }

    Map<String, Object> link(FakeClient c, String provider, String sub, String code) {
        String n = (String) auth(c, "'op':'nonce'").get("nonce");
        return auth(c, "'op':'link','provider':'" + provider + "','id_token':'fake:" + sub + ":" + n + "'"
                + (code == null ? "" : ",'auth_code':'" + code + "'"));
    }

    /** 가짜 애플이 저장 요청을 받고 저장소에 쓸 때까지 */
    void awaitStored(String subject, String token) throws InterruptedException {
        for (int i = 0; i < 500 && !token.equals(store.appleRefresh.get("apple/" + subject)); i++) {
            Thread.sleep(10);
        }
        assertEquals(token, store.appleRefresh.get("apple/" + subject));
    }

    @Test
    void appleLinkRepliesAtOnceAndStoresInBackground() throws Exception {
        apple.hang = new CountDownLatch(1); // 애플이 멈춰 있다
        FakeClient a = guest();
        Map<String, Object> r = link(a, "apple", "a1", "code-1");
        assertEquals(true, r.get("ok"), "link 답은 애플과 무관");
        assertNull(store.appleRefresh.get("apple/a1"));
        apple.hang.countDown();
        FakeAppleServer.Req req = apple.next();
        assertEquals("/auth/token", req.path());
        assertEquals("code-1", req.form().get("code"));
        awaitStored("a1", "r-1");
    }

    @Test
    void linkedElsewhereAlsoExchanges() throws Exception {
        FakeClient owner = guest();
        link(owner, "apple", "a1", null);
        FakeClient other = guest();
        apple.refreshToken = "r-2";
        Map<String, Object> r = link(other, "apple", "a1", "code-2");
        assertEquals("LINKED_ELSEWHERE", r.get("code"));
        assertEquals("code-2", apple.next().form().get("code"));
        awaitStored("a1", "r-2");
    }

    @Test
    void noExchangeForGoogleOrWithoutCode() throws Exception {
        FakeClient a = guest();
        assertEquals(true, link(a, "google", "a1", "code-g").get("ok"), "구글의 auth_code는 버린다");
        assertEquals(true, link(a, "apple", "a1", null).get("ok"));
        FakeClient b = guest();
        assertEquals(true, link(b, "apple", "b1", "").get("ok"), "빈 코드 = 없음");
        apple.tokenSub = "c1";
        FakeClient c = guest();
        link(c, "apple", "c1", "code-c");
        // 일꾼은 하나라 차례대로: 첫 요청이 c의 것이면 앞의 셋은 요청하지 않았다
        assertEquals("code-c", apple.next().form().get("code"));
        awaitStored("c1", "r-1");
        assertNull(store.appleRefresh.get("apple/a1"));
        assertNull(store.appleRefresh.get("apple/b1"));
    }

    @Test
    void deleteRevokesStoredToken() throws Exception {
        FakeClient a = guest();
        link(a, "apple", "a1", "code-1");
        apple.next();
        awaitStored("a1", "r-1");
        Map<String, Object> r = auth(a, "'op':'delete'");
        assertEquals(true, r.get("deleted"));
        FakeAppleServer.Req rv = apple.next();
        assertEquals("/auth/revoke", rv.path());
        assertEquals("r-1", rv.form().get("token"));
        assertEquals("refresh_token", rv.form().get("token_type_hint"));
    }

    /** 관리자 삭제(240 §2-3)도 같은 Lobby.deleteAccount. 애플이 멈춰 있어도 삭제는 바로 끝난다 */
    @Test
    void adminDeleteRevokesAndDoesNotWaitForApple() throws Exception {
        FakeClient a = guest();
        String account = (String) a.last("registered").get("account_id");
        link(a, "apple", "a1", "code-1");
        apple.next();
        awaitStored("a1", "r-1");
        apple.hang = new CountDownLatch(1);
        assertTrue(lobby.deleteAccount(account));
        assertNull(store.secretHash(account), "애플을 기다리지 않고 지워졌다");
        assertNull(store.identityAccount("apple", "a1"));
        apple.hang.countDown();
        assertEquals("r-1", apple.next().form().get("token"));
    }

    @Test
    void deleteWorksWhenAppleIsDown() {
        FakeClient a = guest();
        String account = (String) a.last("registered").get("account_id");
        store.linkIdentity("apple", "a1", account, 1);
        store.setAppleRefresh("a1", "r-9");
        apple.close();
        assertEquals(true, auth(a, "'op':'delete'").get("deleted"));
        assertNull(store.secretHash(account));
    }
}
