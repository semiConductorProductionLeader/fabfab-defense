package com.fabdefense.server.econ;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

final class TestJson {
    static final ObjectMapper JSON = JsonMapper.builder().build();

    private TestJson() {
    }

    static JsonNode tree(String s) {
        return JSON.readTree(s);
    }
}
