package com.fabdefense.server.econ;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 메타 규칙이 쓰는 데이터 (구현사항 37 §3). 클라이언트와 같은 data/meta.json·units.json·rules.json을 읽는다.
 * 값은 모두 정수여야 한다 (클라이언트 DataFiles.to_ints와 같다).
 */
public final class MetaData {
    public record Unit(String id, int grade) {
    }

    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final JsonNode meta;
    private final List<Unit> units = new ArrayList<>();
    private final Map<String, Unit> unitById = new HashMap<>();
    private final Map<Integer, List<Unit>> unitsByGrade = new HashMap<>();
    private final int freeMaxSpeed;
    private final int passMaxSpeed;
    /** 게임 안 우편 (data/mail.json, 179 §1). 파일이 없으면 빈 목록 */
    private final List<JsonNode> gameMails = new ArrayList<>();

    private MetaData(JsonNode meta, JsonNode unitsJson, JsonNode rules) {
        this.meta = meta;
        for (JsonNode u : unitsJson) {
            Unit unit = new Unit(u.get("id").asString(), u.get("grade").intValue());
            units.add(unit);
            unitById.put(unit.id(), unit);
            unitsByGrade.computeIfAbsent(unit.grade(), g -> new ArrayList<>()).add(unit);
        }
        freeMaxSpeed = rules.get("free_max_speed").intValue();
        passMaxSpeed = rules.get("pass_max_speed").intValue();
    }

    public static MetaData load(Path dir) {
        MetaData d = new MetaData(read(dir.resolve("meta.json")), read(dir.resolve("units.json")),
                read(dir.resolve("rules.json")));
        Path mail = dir.resolve("mail.json");
        if (Files.exists(mail)) {
            for (JsonNode m : read(mail).get("mails")) {
                d.gameMails.add(m);
            }
        }
        return d;
    }

    public List<JsonNode> gameMails() {
        return List.copyOf(gameMails);
    }

    private static JsonNode read(Path p) {
        try {
            JsonNode n = JSON.readTree(Files.readString(p));
            checkIntegers(n, p.getFileName().toString());
            return n;
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    private static void checkIntegers(JsonNode n, String where) {
        if (n.isFloatingPointNumber() && n.doubleValue() != Math.floor(n.doubleValue())) {
            throw new IllegalStateException("data must be integer: " + where + " " + n);
        }
        for (JsonNode c : n) {
            checkIntegers(c, where);
        }
    }

    public JsonNode meta() {
        return meta;
    }

    public JsonNode unitLevels() {
        return meta.get("unit_levels");
    }

    public JsonNode pass() {
        return meta.get("pass");
    }

    public JsonNode matchRewards() {
        return meta.get("match_rewards");
    }

    /** 튜토리얼 보상 (93 §4) */
    /** 출석 (217 §3) */
    public JsonNode attendance() {
        return meta().get("attendance");
    }

    public JsonNode tutorial() {
        return meta.get("tutorial");
    }

    public JsonNode ads() {
        return meta.get("ads");
    }

    public JsonNode startProfile() {
        return meta.get("start_profile");
    }

    /** 유물 뽑기 {cost_kind, cost, min, max} (149 §4) */
    public JsonNode relicDraw() {
        return meta.get("relic_draw");
    }

    public Iterable<JsonNode> facilities() {
        return meta.get("facilities");
    }

    /** 없으면 null */
    public JsonNode facility(String id) {
        return byId(meta.get("facilities"), id);
    }

    public JsonNode box(String id) {
        return byId(meta.get("boxes"), id);
    }

    public JsonNode product(String id) {
        return byId(meta.get("products"), id);
    }

    private static JsonNode byId(JsonNode list, String id) {
        for (JsonNode x : list) {
            if (x.get("id").asString().equals(id)) {
                return x;
            }
        }
        return null;
    }

    public Unit unit(String id) {
        return unitById.get(id);
    }

    public List<Unit> unitsOfGrade(int grade) {
        return unitsByGrade.getOrDefault(grade, List.of());
    }

    public int freeMaxSpeed() {
        return freeMaxSpeed;
    }

    public int passMaxSpeed() {
        return passMaxSpeed;
    }
}
