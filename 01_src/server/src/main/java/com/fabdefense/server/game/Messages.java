package com.fabdefense.server.game;

import com.fabdefense.server.econ.MatchLog;
import tools.jackson.databind.JsonNode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 메시지 읽기·검사와 만들기 (구현사항 25 §4). */
public final class Messages {
    public static final int MAX_COMMAND_INTS = 160;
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

    /** hello: account_id·secret은 둘 다 있거나 둘 다 없다 (29 §4). route: redirect를 알아듣는다 (248 §6) */
    public record Hello(String version, String accountId, String secret, boolean route) {
        public Hello(String version, String accountId, String secret) {
            this(version, accountId, secret, false);
        }
    }

    public static Hello hello(JsonNode m) throws BadRequest {
        String version = version(m);
        boolean hasId = m.has("account_id");
        boolean hasSecret = m.has("secret");
        if (hasId != hasSecret) {
            throw new BadRequest("account");
        }
        boolean route = false;
        if (m.has("route")) {
            if (intField(m, "route") != 1) {
                throw new BadRequest("route");
            }
            route = true;
        }
        if (!hasId) {
            return new Hello(version, null, null, route);
        }
        return new Hello(version, shortString(m, "account_id"), shortString(m, "secret"), route);
    }

    public static final int MAX_HOP = 9;
    public static final int MAX_TICKET = 32;

    /** 옮겨 온 요청의 hop (248 §6). 없으면 0 */
    public static int hop(JsonNode m) throws BadRequest {
        if (!m.has("hop")) {
            return 0;
        }
        int h = intField(m, "hop");
        if (h < 0 || h > MAX_HOP) {
            throw new BadRequest("hop");
        }
        return h;
    }

    /** 옮겨 온 find_random의 대기표 (248 §6). 없으면 null */
    public static String ticket(JsonNode m) throws BadRequest {
        JsonNode v = m.get("ticket");
        if (v == null || v.isNull()) {
            return null;
        }
        if (!v.isString() || v.asString().isEmpty() || v.asString().length() > MAX_TICKET) {
            throw new BadRequest("ticket");
        }
        return v.asString();
    }

    /** auth 요청 (181 §4). 쓰지 않는 값은 null. authCode: link의 애플 인가 코드 (244 §4-1) */
    public record Auth(long id, String op, String provider, String idToken, String ticket, String authCode) {
    }

    public static final int MAX_ID_TOKEN = 8192;
    public static final int MAX_AUTH_CODE = 1024;

    public static Auth auth(JsonNode m) throws BadRequest {
        JsonNode idNode = m.get("id");
        if (idNode == null || !idNode.isIntegralNumber() || !idNode.canConvertToLong()) {
            throw new BadRequest("id");
        }
        String op = shortString(m, "op");
        return switch (op) {
            case "status", "nonce", "delete" -> new Auth(idNode.longValue(), op, null, null, null, null);
            case "link" -> {
                String provider = shortString(m, "provider");
                if (!provider.equals("google") && !provider.equals("apple")) {
                    throw new BadRequest("provider");
                }
                JsonNode tok = m.get("id_token");
                if (tok == null || !tok.isString() || tok.asString().isEmpty()
                        || tok.asString().length() > MAX_ID_TOKEN) {
                    throw new BadRequest("id_token");
                }
                // 선택 값: 애플 인가 코드. 빈 글자 = 없음, 애플이 아니면 버린다 (244 §4-1)
                JsonNode code = m.get("auth_code");
                String authCode = null;
                if (code != null && !code.isNull()) {
                    if (!code.isString() || code.asString().length() > MAX_AUTH_CODE) {
                        throw new BadRequest("auth_code");
                    }
                    if (!code.asString().isEmpty() && provider.equals("apple")) {
                        authCode = code.asString();
                    }
                }
                yield new Auth(idNode.longValue(), op, provider, tok.asString(), null, authCode);
            }
            case "switch" -> new Auth(idNode.longValue(), op, null, null, shortString(m, "ticket"), null);
            default -> throw new BadRequest("op");
        };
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

    /** turn 본문의 모든 명령이 seat이 보낸 것인가 (37 §4: 남의 구역·시스템 명령을 흉내 내지 못하게) */
    @SuppressWarnings("unchecked")
    public static void checkSender(Map<String, Object> turn, int seat) throws BadRequest {
        List<Integer> c = (List<Integer>) turn.get("c");
        for (int i = 0; i < c.size(); i += CMD_SIZE) {
            if (c.get(i + 1) != seat) {
                throw new BadRequest("sender");
            }
        }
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
        if (n < 0 || n > MatchLog.MAX_TURN) { // 287 §3-1 절대 상한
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
