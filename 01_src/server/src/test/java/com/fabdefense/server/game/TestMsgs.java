package com.fabdefense.server.game;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

public final class TestMsgs {
    public static final ObjectMapper JSON = JsonMapper.builder().build();
    public static JsonNode j(String s) {
        try {
            return JSON.readTree(s.replace('\'', '"'));
        } catch (Exception e) {
            throw new IllegalArgumentException(e);
        }
    }

    public static JsonNode hello(String version) {
        return j("{'t':'hello','version':'" + version + "'}");
    }

    public static JsonNode helloAs(String version, String accountId, String secret) {
        return j("{'t':'hello','version':'" + version + "','account_id':'" + accountId + "','secret':'" + secret + "'}");
    }

    public static JsonNode register() {
        return j("{'t':'register'}");
    }

    public static JsonNode profileGet() {
        return j("{'t':'profile_get'}");
    }

    public static JsonNode leave() {
        return j("{'t':'leave'}");
    }

    public static JsonNode turn(int n) {
        return j("{'t':'turn','n':" + n + ",'c':[]}");
    }

    public static JsonNode findRandom(int difficulty) {
        return j("{'t':'find_random','difficulty':" + difficulty + "}");
    }

    public static JsonNode createRoom(int difficulty) {
        return j("{'t':'create_room','difficulty':" + difficulty + "}");
    }

    public static JsonNode joinRoom(String code) {
        return j("{'t':'join_room','code':'" + code + "'}");
    }

    public static JsonNode meta(long id, String opFields) {
        return j("{'t':'meta','id':" + id + "," + opFields + "}");
    }

    private TestMsgs() {
    }
}
