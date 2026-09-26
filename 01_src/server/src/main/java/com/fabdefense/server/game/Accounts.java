package com.fabdefense.server.game;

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
    /** 계정마다 추가 기기 키 수 (181 §3) */
    public static final int MAX_DEVICE_KEYS = 10;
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
        String secret = newSecret();
        String hash = sha256(secret);
        while (true) {
            String id = randomId();
            if (store.createAccount(id, hash, nowMs.getAsLong())) {
                return new Credentials(id, secret);
            }
        }
    }

    /** 계정 바꾸기 (181 §4): 이 계정에 새 기기 키를 더한다. 다른 기기의 키는 그대로 */
    public Credentials addDeviceKey(String id) {
        String secret = newSecret();
        store.addKey(id, sha256(secret), nowMs.getAsLong(), MAX_DEVICE_KEYS);
        return new Credentials(id, secret);
    }

    /** 처음 키 또는 추가 기기 키 중 하나와 맞으면 (상수 시간 비교) */
    public boolean verify(String id, String secret) {
        String stored = store.secretHash(id);
        if (stored == null) {
            return false;
        }
        byte[] given = sha256(secret).getBytes(StandardCharsets.US_ASCII);
        boolean ok = MessageDigest.isEqual(stored.getBytes(StandardCharsets.US_ASCII), given);
        for (String k : store.keyHashes(id)) {
            ok |= MessageDigest.isEqual(k.getBytes(StandardCharsets.US_ASCII), given);
        }
        return ok;
    }

    private String newSecret() {
        byte[] raw = new byte[32];
        rng.nextBytes(raw);
        return HexFormat.of().formatHex(raw);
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
