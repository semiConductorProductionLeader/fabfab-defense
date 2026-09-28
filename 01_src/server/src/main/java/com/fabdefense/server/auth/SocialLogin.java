package com.fabdefense.server.auth;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.Accounts;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;

/**
 * 게스트 계정에 구글·애플 계정 붙이기와 계정 바꾸기 (181 §4).
 * nonce와 계정 바꾸기 표는 DB(auth_pending)에 계정마다 하나 — 여러 노드가 나눠 쓴다 (248 §11-2: nonce를 받은 노드와
 * link를 받는 노드가 달라도 된다). DB·토큰 검사(네트워크)를 부르므로 Lobby 잠금 밖에서만 부른다.
 */
public final class SocialLogin {
    public static final long TTL_MS = 10 * 60_000L;

    private final Accounts accounts;
    private final AccountStore store;
    private final IdTokenVerifier verifier;
    private final RandomGenerator rng;
    private final LongSupplier nowMs;
    private final AppleTokens apple;

    public SocialLogin(Accounts accounts, AccountStore store, IdTokenVerifier verifier, RandomGenerator rng,
            LongSupplier nowMs) {
        this(accounts, store, verifier, rng, nowMs, AppleTokens.off("not configured"));
    }

    /** apple: 애플 토큰 교환·폐기 (244 §4-3) */
    public SocialLogin(Accounts accounts, AccountStore store, IdTokenVerifier verifier, RandomGenerator rng,
            LongSupplier nowMs, AppleTokens apple) {
        this.apple = apple;
        this.accounts = accounts;
        this.store = store;
        this.verifier = verifier;
        this.rng = rng;
        this.nowMs = nowMs;
    }

    public List<String> linked(String account) {
        return store.identities(account);
    }

    /** 새 nonce (앞의 것은 버린다) */
    public String nonce(String account) {
        String n = randomHex(32);
        long now = nowMs.getAsLong();
        store.putAuthPending(AccountStore.PENDING_NONCE, account, n, null, now + TTL_MS, now);
        return n;
    }

    public List<String> link(String account, String provider, String idToken) throws AuthFailure {
        return link(account, provider, idToken, null);
    }

    /**
     * 붙이고 붙은 제공자들을 돌려준다. 다른 계정에 붙어 있으면 LINKED_ELSEWHERE(표와 함께).
     * authCode: 애플 인가 코드 (없으면 null). 그 애플 사용자의 연결 줄이 있으면(이 계정·다른 계정) 뒤에서 교환해 리프레시 토큰을 둔다 (244 §4-4)
     */
    public List<String> link(String account, String provider, String idToken, String authCode) throws AuthFailure {
        // nonce는 맞든 틀리든 한 번에 없앤다: 읽고, 그 값 그대로일 때만 지워 이 요청이 쓴다 (동시에 둘이면 하나만)
        AccountStore.AuthPending n = store.authPending(AccountStore.PENDING_NONCE, account);
        if (n != null && !store.removeAuthPending(AccountStore.PENDING_NONCE, account, n.value())) {
            n = null;
        }
        IdTokenVerifier.Verified v = verifier.verify(provider, idToken);
        if (n == null || n.expiresAt() < nowMs.getAsLong() || v.nonce() == null || !same(n.value(), v.nonce())) {
            throw new AuthFailure("BAD_TOKEN");
        }
        for (int attempt = 0; attempt < 2; attempt++) {
            String owner = store.identityAccount(provider, v.subject());
            if (account.equals(owner)) {
                appleLinked(provider, v.subject(), authCode);
                return linked(account);
            }
            if (owner != null) {
                appleLinked(provider, v.subject(), authCode);
                String t = randomHex(16);
                long now = nowMs.getAsLong();
                store.putAuthPending(AccountStore.PENDING_TICKET, account, t, owner, now + TTL_MS, now);
                throw new AuthFailure("LINKED_ELSEWHERE", t);
            }
            if (store.identities(account).contains(provider)) {
                throw new AuthFailure("ALREADY_LINKED");
            }
            if (store.linkIdentity(provider, v.subject(), account, nowMs.getAsLong())) {
                appleLinked(provider, v.subject(), authCode);
                return linked(account);
            }
            // 동시에 다른 기기가 붙였다: 다시 읽어 판정한다
        }
        throw new AuthFailure("ALREADY_LINKED");
    }

    /** 표의 계정에 이 기기 키를 만든다 (표는 한 번) */
    public Accounts.Credentials switchTo(String account, String ticket) throws AuthFailure {
        AccountStore.AuthPending t = store.authPending(AccountStore.PENDING_TICKET, account);
        if (t == null || t.expiresAt() < nowMs.getAsLong() || !same(t.value(), ticket)
                || !store.removeAuthPending(AccountStore.PENDING_TICKET, account, t.value())) {
            throw new AuthFailure("BAD_TICKET");
        }
        return accounts.addDeviceKey(t.target());
    }

    /** 지운 계정 (240 §2-2): 그 계정의 nonce·표와 그 계정을 가리키는 표를 버린다 (지운 계정에 기기 키가 생기지 않게) */
    public void forget(String account) {
        store.forgetAuthPending(account);
    }

    /** 지운 계정의 애플 리프레시 토큰 폐기 (244 §4-5). 대기열에 넣기만 */
    public void revokeApple(List<String> refreshTokens) {
        apple.revoke(refreshTokens);
    }

    private void appleLinked(String provider, String subject, String authCode) {
        if (OidcVerifier.APPLE.equals(provider) && authCode != null) {
            apple.linked(subject, authCode);
        }
    }

    private String randomHex(int bytes) {
        byte[] raw = new byte[bytes];
        rng.nextBytes(raw);
        return HexFormat.of().formatHex(raw);
    }

    private static boolean same(String a, String b) {
        return MessageDigest.isEqual(a.getBytes(StandardCharsets.UTF_8), b.getBytes(StandardCharsets.UTF_8));
    }
}
