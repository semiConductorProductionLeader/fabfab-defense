package com.fabdefense.server.game;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

final class TestMsgs {
    static final ObjectMapper JSON = new ObjectMapper();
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
