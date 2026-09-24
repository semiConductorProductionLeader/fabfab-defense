package com.fabdefense.server.game;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.game.AccountStore.StoredProfile;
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

    @Test
    void verifyChecksSecret() {
        Accounts.Credentials c = accounts.register();
        assertTrue(accounts.verify(c.accountId(), c.secret()));
        assertFalse(accounts.verify(c.accountId(), "0".repeat(64)));
        assertFalse(accounts.verify("NOPE123456", c.secret()));
    }

    @Test
    void profileRoundTripAndStale() {
        String id = accounts.register().accountId();
        assertEquals(0, accounts.storedRev(id));
        assertNull(accounts.profile(id));
        assertTrue(accounts.putProfile(id, 2, "{\"a\":1}"));
        assertEquals(new StoredProfile(2, "{\"a\":1}"), accounts.profile(id));
        assertFalse(accounts.putProfile(id, 2, "{\"a\":2}"));
        assertFalse(accounts.putProfile(id, 1, "{\"a\":3}"));
        assertEquals(2, accounts.storedRev(id));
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
