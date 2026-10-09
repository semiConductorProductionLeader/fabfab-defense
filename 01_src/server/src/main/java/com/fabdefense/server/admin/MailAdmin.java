package com.fabdefense.server.admin;

import com.fabdefense.server.econ.MetaData;
import java.util.List;
import java.util.Set;
import java.util.function.Predicate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 운영자 우편 검사·정리 (구현사항 179 §3). 몸 {to: "*" | 계정 id, title, body, items, days}.
 * 항목의 amount는 저장할 때 min = max로 바꾼다 (상자·패스와 같은 항목 모양, 13 §7).
 */
public final class MailAdmin {
    public static final int MAX_ITEMS = 10;
    public static final int MAX_TITLE = 60;
    public static final int MAX_BODY = 1000;
    public static final long MAX_AMOUNT = 1_000_000;
    public static final int MAX_DAYS = 365;
    static final Set<String> LOCALES = Set.of("ko", "en", "ja");

    /** 운영자가 쓰는 항목 종류와 한국어 이름 (운영자 페이지 선택지, 258 §3-5). 검사(items)가 받는 여섯 */
    public record Kind(String kind, String name) {
    }

    public static final List<Kind> KINDS = List.of(new Kind("gold", "골드"), new Kind("diamonds", "다이아"),
            new Kind("cores", "퀀텀 코어"), new Kind("cards", "유닛 카드"), new Kind("relic_shards", "설비 부품"),
            new Kind("box", "상자"));
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    /** 검사를 통과한 우편. target null = 모두 */
    public record Mail(String target, String title, String body, String items, long days) {
    }

    /** 틀리면 메시지를 담은 예외 */
    public static final class Invalid extends Exception {
        Invalid(String msg) {
            super(msg);
        }
    }

    private MailAdmin() {
    }

    /** 고친 내용 (179 §3 바뀜 3): 제목·본문·아이템. 받는 사람·기한은 그대로 */
    public record Content(String title, String body, String items) {
    }

    /** 고치기 몸 {title, body, items} — 보내기와 같은 검사 */
    public static Content parseContent(String raw, MetaData d) throws Invalid {
        JsonNode b;
        try {
            b = JSON.readTree(raw);
        } catch (RuntimeException e) {
            throw new Invalid("json");
        }
        if (b == null || !b.isObject()) {
            throw new Invalid("json");
        }
        return new Content(text(b.get("title"), "title", MAX_TITLE), text(b.get("body"), "body", MAX_BODY),
                items(b.get("items"), d));
    }

    /** 기한 바꾸기 몸 {days: 0..365} (179 §3 바뀜 2). 0 = 기한 없음 */
    public static long parseDays(String raw) throws Invalid {
        JsonNode b;
        try {
            b = JSON.readTree(raw);
        } catch (RuntimeException e) {
            throw new Invalid("json");
        }
        JsonNode days = b == null || !b.isObject() ? null : b.get("days");
        if (days == null || !days.isIntegralNumber() || days.asLong() < 0 || days.asLong() > MAX_DAYS) {
            throw new Invalid("days");
        }
        return days.asLong();
    }

    public static Mail parse(String raw, MetaData d, Predicate<String> accountExists) throws Invalid {
        JsonNode b;
        try {
            b = JSON.readTree(raw);
        } catch (RuntimeException e) {
            throw new Invalid("json");
        }
        if (b == null || !b.isObject()) {
            throw new Invalid("json");
        }
        JsonNode to = b.get("to");
        if (to == null || !to.isString() || to.asString().isEmpty() || to.asString().length() > 16) {
            throw new Invalid("to");
        }
        String target = to.asString().equals("*") ? null : to.asString();
        if (target != null && !accountExists.test(target)) {
            throw new Invalid("to: no such account");
        }
        JsonNode days = b.get("days");
        if (days == null || !days.isIntegralNumber() || days.asLong() < 0 || days.asLong() > MAX_DAYS) {
            throw new Invalid("days");
        }
        return new Mail(target, text(b.get("title"), "title", MAX_TITLE), text(b.get("body"), "body", MAX_BODY),
                items(b.get("items"), d), days.asLong());
    }

    private static String text(JsonNode t, String name, int max) throws Invalid {
        if (t == null || !t.isObject() || !t.has("ko")) {
            throw new Invalid(name + ": needs ko");
        }
        for (var e : t.properties()) {
            JsonNode v = e.getValue();
            if (!LOCALES.contains(e.getKey()) || !v.isString() || v.asString().isBlank()
                    || v.asString().length() > max) {
                throw new Invalid(name + "." + e.getKey());
            }
        }
        return JSON.writeValueAsString(t);
    }

    /** 항목 목록 검사·정리 (쿠폰도 같이 쓴다, 280 §3-7). 0~MAX_ITEMS개 */
    public static String parseItems(JsonNode list, MetaData d) throws Invalid {
        return items(list, d);
    }

    private static String items(JsonNode list, MetaData d) throws Invalid {
        if (list == null || !list.isArray() || list.size() > MAX_ITEMS) {
            throw new Invalid("items");
        }
        ArrayNode out = JSON.createArrayNode();
        for (JsonNode it : list) {
            if (!it.isObject() || !it.path("kind").isString()) {
                throw new Invalid("items.kind");
            }
            String kind = it.get("kind").asString();
            ObjectNode o = out.addObject();
            o.put("kind", kind);
            switch (kind) {
                case "gold", "diamonds", "cores", "relic_shards" -> {
                    long n = amount(it, "amount");
                    o.put("min", n);
                    o.put("max", n);
                    if (kind.equals("relic_shards") && it.has("facility_id")) {
                        JsonNode f = it.get("facility_id");
                        if (!f.isString() || d.facility(f.asString()) == null) {
                            throw new Invalid("items.facility_id");
                        }
                        o.put("facility_id", f.asString());
                    }
                }
                case "cards" -> {
                    JsonNode g = it.get("grade");
                    if (g == null || !g.isIntegralNumber() || g.asInt() < 0 || g.asInt() > 4
                            || d.unitsOfGrade(g.asInt()).isEmpty()) {
                        throw new Invalid("items.grade");
                    }
                    o.put("grade", g.asInt());
                    o.put("count", amount(it, "count"));
                }
                case "box" -> {
                    JsonNode id = it.get("id");
                    if (id == null || !id.isString() || d.box(id.asString()) == null) {
                        throw new Invalid("items.id");
                    }
                    o.put("id", id.asString());
                }
                default -> throw new Invalid("items.kind");
            }
        }
        return JSON.writeValueAsString(out);
    }

    private static long amount(JsonNode it, String key) throws Invalid {
        JsonNode n = it.get(key);
        if (n == null || !n.isIntegralNumber() || n.asLong() < 1 || n.asLong() > MAX_AMOUNT) {
            throw new Invalid("items." + key);
        }
        return n.asLong();
    }
}
