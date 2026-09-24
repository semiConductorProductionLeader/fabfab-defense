package com.fabdefense.server.game;

import com.fabdefense.server.game.AccountStore.StoredProfile;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.List;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;

/**
 * 게스트 계정·프로필·이탈 제재 규칙 (구현사항 29 §3). 저장은 AccountStore.
 * DB를 부르므로 Lobby·Match 잠금 밖에서만 부른다.
 */
public final class Accounts {
    public static final int ID_LENGTH = 10;
    static final long KEEP_LEAVES_MS = 7L * 24 * 60 * 60 * 1000;

    public record Credentials(String accountId, String secret) {
    }

    private final AccountStore store;
    private final RandomGenerator rng;
    private final LongSupplier nowMs;
    private final GameProperties props;

    public Accounts(AccountStore store, RandomGenerator rng, LongSupplier nowMs, GameProperties props) {
        this.store = store;
        this.rng = rng;
        this.nowMs = nowMs;
        this.props = props;
    }

    public Credentials register() {
        byte[] raw = new byte[32];
        rng.nextBytes(raw);
        String secret = HexFormat.of().formatHex(raw);
        String hash = sha256(secret);
        while (true) {
            String id = randomId();
            if (store.createAccount(id, hash, nowMs.getAsLong())) {
                return new Credentials(id, secret);
            }
        }
    }

    public boolean verify(String id, String secret) {
        String stored = store.secretHash(id);
        if (stored == null) {
            return false;
        }
        return MessageDigest.isEqual(stored.getBytes(StandardCharsets.US_ASCII),
                sha256(secret).getBytes(StandardCharsets.US_ASCII));
    }

    /** 없으면 null */
    public StoredProfile profile(String id) {
        return store.loadProfile(id);
    }

    public boolean putProfile(String id, long rev, String data) {
        return store.putProfile(id, rev, data, nowMs.getAsLong());
    }

    /** 저장된 rev (없으면 0) */
    public long storedRev(String id) {
        StoredProfile p = store.loadProfile(id);
        return p == null ? 0 : p.rev();
    }

    public void recordLeave(String id) {
        long now = nowMs.getAsLong();
        store.addLeave(id, now);
        store.deleteLeavesBefore(id, now - KEEP_LEAVES_MS);
    }

    /** 랜덤 매칭 제한의 남은 초 (제한 없으면 0) */
    public long restrictedSeconds(String id) {
        long now = nowMs.getAsLong();
        List<Long> leaves = store.leavesSince(id, now - props.leaveWindowMs());
        int k = leaves.size();
        if (k < props.leaveLimit()) {
            return 0;
        }
        List<Integer> penalties = props.leavePenaltyMinutes();
        int minutes = penalties.get(Math.min(k - props.leaveLimit(), penalties.size() - 1));
        long end = leaves.get(k - 1) + minutes * 60_000L;
        long left = end - now;
        return left <= 0 ? 0 : (left + 999) / 1000;
    }

    private String randomId() {
        StringBuilder sb = new StringBuilder(ID_LENGTH);
        for (int i = 0; i < ID_LENGTH; i++) {
            sb.append(RoomCodes.CHARS.charAt(rng.nextInt(RoomCodes.CHARS.length())));
        }
        return sb.toString();
    }

    static String sha256(String s) {
        try {
            return HexFormat.of().formatHex(
                    MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
