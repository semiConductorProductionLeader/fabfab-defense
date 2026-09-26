package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.random.RandomGenerator;
import tools.jackson.databind.JsonNode;

/**
 * 메시지 함 받기 규칙 (구현사항 179 §2). 클라이언트 Mailbox.gd와 같은 규칙.
 * 우편: {id, title, body, items: [항목], at, expires (0 = 기한 없음)}
 */
public final class Mailbox {
    public static final int MAX = 100;

    private Mailbox() {
    }

    static boolean isLive(JsonNode m, long now) {
        long e = m.path("expires").asLong(0);
        return e == 0 || e > now;
    }

    /** 받지 않았고 기한이 남은 우편, 새것부터(at 내림차순, 같으면 id) 최대 MAX */
    public static List<JsonNode> visible(ProfileDoc p, List<JsonNode> mails, long now) {
        return mails.stream()
                .filter(m -> isLive(m, now) && !p.mailClaimed.contains(m.get("id").asString()))
                .sorted(Comparator.<JsonNode>comparingLong(m -> -m.path("at").asLong(0))
                        .thenComparing(m -> m.get("id").asString()))
                .limit(MAX)
                .toList();
    }

    /** id 하나 또는 "*"(모두). 받은 항목, 받을 것이 없으면 null (아무것도 안 바뀐다) */
    public static List<Map<String, Object>> claim(ProfileDoc p, MetaData d, List<JsonNode> mails, String id, long now,
            RandomGenerator rng) {
        List<JsonNode> shown = visible(p, mails, now);
        List<JsonNode> pick = id.equals("*") ? shown
                : shown.stream().filter(m -> m.get("id").asString().equals(id)).toList();
        if (pick.isEmpty()) {
            return null;
        }
        List<String> live = mails.stream().filter(m -> isLive(m, now)).map(m -> m.get("id").asString()).toList();
        p.mailClaimed.removeIf(x -> !live.contains(x));
        List<Map<String, Object>> items = new ArrayList<>();
        for (JsonNode m : pick) {
            for (JsonNode it : m.path("items")) {
                items.addAll(MetaRules.grantItem(p, d, it, rng));
            }
            p.mailClaimed.add(m.get("id").asString());
        }
        return items;
    }
}
