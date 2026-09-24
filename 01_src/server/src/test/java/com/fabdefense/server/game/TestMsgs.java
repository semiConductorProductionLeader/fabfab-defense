package com.fabdefense.server.game;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

final class TestMsgs {
    static final ObjectMapper JSON = JsonMapper.builder().build();
    static final String META = "{\"facility_bonus\":%d,\"max_speed\":%d,\"unit_meta_levels\":{\"silicon\":%d}}";

    static JsonNode j(String s) {
        try {
            return JSON.readTree(s.replace('\'', '"'));
        } catch (Exception e) {
            throw new IllegalArgumentException(e);
        }
    }

    static String meta(int bonus, int speed, int silicon) {
        return META.formatted(bonus, speed, silicon);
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

    static JsonNode profilePut(long rev, String data) {
        return j("{'t':'profile_put','rev':" + rev + ",'data':" + data + "}");
    }

    static JsonNode leave() {
        return j("{'t':'leave'}");
    }

    static JsonNode turn(int n) {
        return j("{'t':'turn','n':" + n + ",'c':[]}");
    }

    static JsonNode findRandom(int difficulty, String meta) {
        return j("{'t':'find_random','difficulty':" + difficulty + ",'meta':" + meta.replace('"', '\'') + "}");
    }

    static JsonNode createRoom(int difficulty, String meta) {
        return j("{'t':'create_room','difficulty':" + difficulty + ",'meta':" + meta.replace('"', '\'') + "}");
    }

    static JsonNode joinRoom(String code, String meta) {
        return j("{'t':'join_room','code':'" + code + "','meta':" + meta.replace('"', '\'') + "}");
    }

    private TestMsgs() {
    }
}
