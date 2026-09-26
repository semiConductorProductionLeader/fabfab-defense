package com.fabdefense.server.game;

import static org.junit.jupiter.api.Assertions.*;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 구현사항 29 §3 계정 규칙. */
class AccountsTest {
    static final long MIN = 60_000L;
    MemoryAccountStore store;
    long now;
    Accounts accounts;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        now = 1_000_000_000L;
        accounts = new Accounts(store, new Random(3), () -> now, TestProps.props());
    }

    static String sha256(String s) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));
    }

    @Test
    void registerMakesIdAndSecretAndStoresOnlyHash() throws Exception {
        Accounts.Credentials c = accounts.register();
        assertEquals(10, c.accountId().length());
        for (char ch : c.accountId().toCharArray()) {
            assertTrue(RoomCodes.CHARS.indexOf(ch) >= 0, "글자 집합: " + ch);
        }
        assertTrue(c.secret().matches("[0-9a-f]{64}"));
        assertEquals(sha256(c.secret()), store.secretHash(c.accountId()), "DB에는 해시만");
        assertNotEquals(c.accountId(), accounts.register().accountId());
    }

    /** 181 §3: 계정 바꾸기로 들어온 기기 키. 처음 키도 그대로 되고, 키는 최근 10개만 */
    @Test
    void deviceKeysAlsoLogIn() throws Exception {
        Accounts.Credentials c = accounts.register();
        Accounts.Credentials d = accounts.addDeviceKey(c.accountId());
        assertEquals(c.accountId(), d.accountId());
        assertNotEquals(c.secret(), d.secret());
        assertTrue(accounts.verify(c.accountId(), c.secret()), "처음 기기");
        assertTrue(accounts.verify(d.accountId(), d.secret()), "새 기기");
        assertEquals(sha256(d.secret()), store.keyHashes(c.accountId()).get(0), "DB에는 해시만");
        Accounts.Credentials other = accounts.register();
        assertFalse(accounts.verify(other.accountId(), d.secret()), "다른 계정의 키는 안 된다");
        for (int i = 0; i < Accounts.MAX_DEVICE_KEYS; i++) {
            now++;
            accounts.addDeviceKey(c.accountId());
        }
        assertFalse(accounts.verify(d.accountId(), d.secret()), "10개를 넘으면 오래된 키부터 빠진다");
        assertTrue(accounts.verify(c.accountId(), c.secret()), "처음 키는 빠지지 않는다");
    }

    @Test
    void verifyChecksSecret() {
        Accounts.Credentials c = accounts.register();
        assertTrue(accounts.verify(c.accountId(), c.secret()));
        assertFalse(accounts.verify(c.accountId(), "0".repeat(64)));
        assertFalse(accounts.verify("NOPE123456", c.secret()));
    }

    @Test
    void leavesRestrictFromThirdCountingFromLastLeave() {
        String id = "ACC";
        assertEquals(0, accounts.restrictedSeconds(id));
        long[] expectMin = {0, 0, 5, 15, 60, 60};
        for (int k = 0; k < expectMin.length; k++) {
            now += MIN;
            accounts.recordLeave(id);
            assertEquals(expectMin[k] * 60, accounts.restrictedSeconds(id), "나가기 " + (k + 1) + "번째");
        }
        now += 30 * MIN;
        assertEquals(30 * 60, accounts.restrictedSeconds(id), "마지막 나가기부터 60분");
        now += 30 * MIN;
        assertEquals(0, accounts.restrictedSeconds(id));
    }

    @Test
    void leavesOlderThanWindowDoNotCount() {
        String id = "ACC";
        accounts.recordLeave(id);
        accounts.recordLeave(id);
        now += 24 * 60 * MIN + 1;
        accounts.recordLeave(id);
        assertEquals(0, accounts.restrictedSeconds(id), "24시간 지난 두 번은 안 센다");
    }

    @Test
    void recordingDeletesLeavesOlderThanSevenDays() {
        String id = "ACC";
        accounts.recordLeave(id);
        now += 7 * 24 * 60 * MIN + 1;
        accounts.recordLeave(id);
        assertEquals(1, store.leavesSince(id, 0).size());
    }
}
