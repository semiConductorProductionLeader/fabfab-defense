package com.fabdefense.server.game;

import java.util.Set;
import java.util.random.RandomGenerator;

/** 친구 방 코드: 헷갈리는 0, O, 1, I를 뺀 32자 중 6자 (클라이언트 Matchmaker.CODE_CHARS와 같다). */
public final class RoomCodes {
    public static final String CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    public static final int LENGTH = 6;

    public static String next(Set<String> taken, RandomGenerator rng) {
        while (true) {
            StringBuilder sb = new StringBuilder(LENGTH);
            for (int i = 0; i < LENGTH; i++) {
                sb.append(CHARS.charAt(rng.nextInt(CHARS.length())));
            }
            String code = sb.toString();
            if (!taken.contains(code)) {
                return code;
            }
        }
    }

    private RoomCodes() {
    }
}
