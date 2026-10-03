package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.List;
import java.util.random.RandomGenerator;
import tools.jackson.databind.JsonNode;

/**
 * 단어 조합 닉네임 (구현사항 272 §1·§3-2). 클라이언트와 같은 data/nickname_words.json을 읽는다.
 * 값은 인덱스(형용사, 명사)와 번호(0~9999). 목록 순서는 바꾸지 않는다 (뒤에만 더함).
 */
public final class Nicknames {
    public static final int NUM_MAX = 9999;

    private final List<String> adjKo = new ArrayList<>();
    private final List<String> nounKo = new ArrayList<>();
    private final String koFormat;

    Nicknames(JsonNode words) {
        for (JsonNode w : words.get("adjectives")) {
            adjKo.add(w.get("ko").asString());
        }
        for (JsonNode w : words.get("nouns")) {
            nounKo.add(w.get("ko").asString());
        }
        if (adjKo.isEmpty() || nounKo.isEmpty()) {
            throw new IllegalStateException("nickname_words.json: empty list");
        }
        JsonNode f = words.path("format").get("ko");
        koFormat = f != null && f.isString() ? f.asString() : "{a} {n}";
    }

    public int adjCount() {
        return adjKo.size();
    }

    public int nounCount() {
        return nounKo.size();
    }

    /** 새 닉네임: [형용사, 명사, 번호] */
    public int[] random(RandomGenerator rng) {
        return new int[] {rng.nextInt(adjKo.size()), rng.nextInt(nounKo.size()), rng.nextInt(NUM_MAX + 1)};
    }

    /** 지금 목록 범위 안인가 (바꾸기 요청 검사) */
    public boolean valid(long a, long n) {
        return a >= 0 && a < adjKo.size() && n >= 0 && n < nounKo.size();
    }

    /** 운영자 페이지용 ko 글: "반짝이는 구리 #4821". 모르는 인덱스는 "?" */
    public String koText(long a, long n, long num) {
        String aw = a >= 0 && a < adjKo.size() ? adjKo.get((int) a) : "?";
        String nw = n >= 0 && n < nounKo.size() ? nounKo.get((int) n) : "?";
        return koFormat.replace("{a}", aw).replace("{n}", nw) + " #" + String.format("%04d", num);
    }
}
