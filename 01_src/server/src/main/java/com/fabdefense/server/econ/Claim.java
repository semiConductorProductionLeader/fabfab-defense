package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/**
 * 기기가 계산해 올린 판 결과 = 청구 (224 §3-1). match_result.result + 녹화의 final_turn·final_hash.
 * finalHash가 null이면 기기가 끝 해시를 안 보냈다 (의심).
 */
public record Claim(int outcome, long wave, long fastBossKills, List<List<String>> units, int finalTurn,
        Long finalHash) {
    public static final int MAX_UNITS = 64;
    public static final int MAX_ID = 64;
    public static final int MAX_OUTCOME = 3;

    /** 읽은 결과: claim(청구, 없으면 null) 또는 error(틀림 — VERIFY_FAILED) */
    public record Parsed(Claim claim, String error) {
    }

    /** node = match_result.result (없으면 null → 청구 없음). finalTurn = 녹화 검사를 통과한 끝 턴 */
    public static Parsed parse(JsonNode node, JsonNode recording, int finalTurn, int wavesMax) {
        if (node == null || node.isNull()) {
            return new Parsed(null, null);
        }
        if (!node.isObject()) {
            return new Parsed(null, "result");
        }
        Long outcome = nonNeg(node.get("outcome"));
        Long wave = nonNeg(node.get("wave_reached"));
        Long fbk = nonNeg(node.get("fast_boss_kills"));
        if (outcome == null || outcome > MAX_OUTCOME) {
            return new Parsed(null, "outcome");
        }
        if (wave == null || wave < 1 || wave > wavesMax) {
            return new Parsed(null, "wave_reached");
        }
        if (fbk == null) {
            return new Parsed(null, "fast_boss_kills");
        }
        JsonNode us = node.get("units");
        if (us == null || !us.isArray() || us.size() != MatchLog.SEATS) {
            return new Parsed(null, "units");
        }
        List<List<String>> units = new ArrayList<>();
        for (JsonNode seat : us) {
            if (!seat.isArray() || seat.size() > MAX_UNITS) {
                return new Parsed(null, "units");
            }
            List<String> ids = new ArrayList<>();
            for (JsonNode id : seat) {
                if (!id.isString() || id.asString().length() > MAX_ID) {
                    return new Parsed(null, "units");
                }
                ids.add(id.asString());
            }
            units.add(List.copyOf(ids));
        }
        JsonNode fh = recording == null ? null : recording.get("final_hash");
        Long finalHash = fh != null && fh.isIntegralNumber() && fh.canConvertToLong() ? fh.longValue() : null;
        return new Parsed(new Claim(outcome.intValue(), wave, fbk, List.copyOf(units), finalTurn, finalHash), null);
    }

    private static Long nonNeg(JsonNode n) {
        if (n == null || !n.isIntegralNumber() || !n.canConvertToLong() || n.longValue() < 0) {
            return null;
        }
        return n.longValue();
    }

    public List<String> unitsOf(int seat) {
        return seat >= 0 && seat < units.size() ? units.get(seat) : List.of();
    }

    /** 짝 비교 (224 §3-4): 판 전체 값만 (유닛은 자리마다 다르다) */
    public boolean sameMatch(Claim o) {
        return o != null && outcome == o.outcome && wave == o.wave && fastBossKills == o.fastBossKills
                && finalTurn == o.finalTurn && java.util.Objects.equals(finalHash, o.finalHash);
    }

    public Map<String, Object> toMap() {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("outcome", outcome);
        m.put("wave_reached", wave);
        m.put("fast_boss_kills", fastBossKills);
        m.put("units", units);
        m.put("final_turn", finalTurn);
        m.put("final_hash", finalHash);
        return m;
    }

    public static Claim fromJson(JsonNode n) {
        List<List<String>> units = new ArrayList<>();
        for (JsonNode seat : n.path("units")) {
            List<String> ids = new ArrayList<>();
            for (JsonNode id : seat) {
                ids.add(id.asString());
            }
            units.add(List.copyOf(ids));
        }
        JsonNode fh = n.get("final_hash");
        return new Claim(n.path("outcome").asInt(), n.path("wave_reached").asLong(), n.path("fast_boss_kills").asLong(),
                List.copyOf(units), n.path("final_turn").asInt(), fh == null || fh.isNull() ? null : fh.longValue());
    }
}
