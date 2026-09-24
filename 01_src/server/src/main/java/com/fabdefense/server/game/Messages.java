package com.fabdefense.server.game;

import tools.jackson.databind.JsonNode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 메시지 읽기·검사와 만들기 (구현사항 25 §4). */
public final class Messages {
    public static final int MAX_COMMAND_INTS = 160;
    public static final int MAX_LEVEL_ENTRIES = 64;
    public static final int CMD_SIZE = 5;

    public static Map<String, Object> msg(String type, Object... kv) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("t", type);
        for (int i = 0; i + 1 < kv.length; i += 2) {
            m.put((String) kv[i], kv[i + 1]);
        }
        return m;
    }

    public static Map<String, Object> error(String code) {
        return msg("error", "code", code);
    }

    public static String type(JsonNode m) throws BadRequest {
        JsonNode t = m == null ? null : m.get("t");
        if (t == null || !t.isString()) {
            throw new BadRequest("t");
        }
        return t.asString();
    }

    public static String version(JsonNode m) throws BadRequest {
        JsonNode v = m.get("version");
        if (v == null || !v.isString() || v.asString().isEmpty() || v.asString().length() > 64) {
            throw new BadRequest("version");
        }
        return v.asString();
    }

    public static int difficulty(JsonNode m) throws BadRequest {
        int d = intField(m, "difficulty");
        if (d != 0 && d != 1) {
            throw new BadRequest("difficulty");
        }
        return d;
    }

    public static String code(JsonNode m) throws BadRequest {
        JsonNode c = m.get("code");
        if (c == null || !c.isString()) {
            throw new BadRequest("code");
        }
        return c.asString().toUpperCase();
    }

    public static Meta meta(JsonNode m) throws BadRequest {
        JsonNode meta = m.get("meta");
        if (meta == null || !meta.isObject()) {
            throw new BadRequest("meta");
        }
        JsonNode levels = meta.get("unit_meta_levels");
        if (levels == null || !levels.isObject() || levels.size() > MAX_LEVEL_ENTRIES) {
            throw new BadRequest("unit_meta_levels");
        }
        Map<String, Integer> out = new LinkedHashMap<>();
        for (var e : levels.properties()) {
            if (!e.getValue().isIntegralNumber() || !e.getValue().canConvertToInt()) {
                throw new BadRequest("unit_meta_levels");
            }
            out.put(e.getKey(), e.getValue().intValue());
        }
        return new Meta(intField(meta, "facility_bonus"), intField(meta, "max_speed"), out);
    }

    public static String matchId(JsonNode m) throws BadRequest {
        return shortString(m, "match_id");
    }

    public static String token(JsonNode m) throws BadRequest {
        return shortString(m, "token");
    }

    /** 재접속 스냅샷: n = 받은 peer_reconnected의 번호, data = 스냅샷 (27 §4). */
    public record Snapshot(int n, JsonNode data) {}

    /** 재접속 스냅샷 (27 §4). 서버는 data를 해석하지 않고 객체인지만 본다. */
    public static Snapshot snapshot(JsonNode m) throws BadRequest {
        int n = intField(m, "n");
        JsonNode d = m.get("data");
        if (d == null || !d.isObject()) {
            throw new BadRequest("data");
        }
        return new Snapshot(n, d);
    }

    private static String shortString(JsonNode m, String key) throws BadRequest {
        JsonNode v = m.get(key);
        if (v == null || !v.isString() || v.asString().isEmpty() || v.asString().length() > 64) {
            throw new BadRequest(key);
        }
        return v.asString();
    }

    /** C→S turn → S→C turn 본문 (p는 Match가 채운다). */
    public static Map<String, Object> turn(JsonNode m) throws BadRequest {
        int n = turnNumber(m);
        JsonNode c = m.get("c");
        if (c == null || !c.isArray() || c.size() % CMD_SIZE != 0 || c.size() > MAX_COMMAND_INTS) {
            throw new BadRequest("c");
        }
        List<Integer> cmds = new ArrayList<>(c.size());
        for (JsonNode x : c) {
            if (!x.isIntegralNumber() || !x.canConvertToInt()) {
                throw new BadRequest("c");
            }
            cmds.add(x.intValue());
        }
        return msg("turn", "n", n, "c", cmds);
    }

    public static Map<String, Object> hash(JsonNode m) throws BadRequest {
        int n = turnNumber(m);
        JsonNode h = m.get("h");
        if (h == null || !h.isIntegralNumber() || !h.canConvertToLong()) {
            throw new BadRequest("h");
        }
        return msg("hash", "n", n, "h", h.longValue());
    }

    private static int turnNumber(JsonNode m) throws BadRequest {
        int n = intField(m, "n");
        if (n < 0) {
            throw new BadRequest("n");
        }
        return n;
    }

    private static int intField(JsonNode m, String key) throws BadRequest {
        JsonNode v = m.get(key);
        if (v == null || !v.isIntegralNumber() || !v.canConvertToInt()) {
            throw new BadRequest(key);
        }
        return v.intValue();
    }

    private Messages() {
    }
}
