package com.fabdefense.server.game;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

final class TestMsgs {
    static final ObjectMapper JSON = JsonMapper.builder().build();
    static JsonNode j(String s) {
        try {
            return JSON.readTree(s.replace('\'', '"'));
        } catch (Exception e) {
            throw new IllegalArgumentException(e);
        }
    }

    static JsonNode hello(String version) {
        return j("{'t':'hello','version':'" + version + "'}");
    }

    static JsonNode helloAs(String version, String accountId, String secret) {
        return j("{'t':'hello','version':'" + version + "','account_id':'" + accountId + "','secret':'" + secret + "'}");
    }

    static JsonNode register() {
        return j("{'t':'register'}");
    }

    static JsonNode profileGet() {
        return j("{'t':'profile_get'}");
    }

    static JsonNode leave() {
        return j("{'t':'leave'}");
    }

    static JsonNode turn(int n) {
        return j("{'t':'turn','n':" + n + ",'c':[]}");
    }

    static JsonNode findRandom(int difficulty) {
        return j("{'t':'find_random','difficulty':" + difficulty + "}");
    }

    static JsonNode createRoom(int difficulty) {
        return j("{'t':'create_room','difficulty':" + difficulty + "}");
    }

    static JsonNode joinRoom(String code) {
        return j("{'t':'join_room','code':'" + code + "'}");
    }

    static JsonNode meta(long id, String opFields) {
        return j("{'t':'meta','id':" + id + "," + opFields + "}");
    }

    private TestMsgs() {
    }
}
