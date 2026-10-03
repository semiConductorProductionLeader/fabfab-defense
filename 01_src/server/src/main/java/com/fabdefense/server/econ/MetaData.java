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
    /** 웨이브 수·보스 웨이브·한 배속의 턴당 틱 (rules.json) */
    private final int waveCount;
    private final List<Integer> bossWaves = new ArrayList<>();
    private final int turnTicksPerSpeed;
    /** reachTicks[w] = 웨이브 w를 시작할 수 있는 가장 이른 틱 (224 §3-5). waves.json이 없으면 비었다 */
    private long[] reachTicks = new long[0];
    /** 닉네임 단어 (data/nickname_words.json, 272 §1). 필수 */
    private Nicknames nicknames;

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
        waveCount = rules.path("wave_count").asInt(50);
        for (JsonNode b : rules.path("boss_waves")) {
            bossWaves.add(b.intValue());
        }
        turnTicksPerSpeed = rules.path("turn_ticks_per_speed").asInt(2);
    }

    /** 웨이브마다 가장 짧은 길이 (WaveSystem.start_wave·check_end, 협동 두 루프 스케줄): 보스면 마지막 스폰 + 1, 아니면 제한 시간과 그것 중 작은 것 */
    private void loadWaves(JsonNode waves, JsonNode rules) {
        long normal = rules.path("normal_wave_time_ms").asLong(60000) / TICK_MS;
        reachTicks = new long[waves.size() + 2];
        long acc = 0;
        for (int i = 0; i < waves.size(); i++) {
            JsonNode w = waves.get(i);
            long last = 0;
            for (JsonNode e : w.path("entries")) {
                long interval = Math.max(1, e.path("interval_ms").asLong(0) / TICK_MS);
                long t = e.path("delay_ms").asLong(0) / TICK_MS + (e.path("count").asLong(1) - 1) * interval;
                last = Math.max(last, t);
            }
            long len = w.path("is_boss").asBoolean(false) ? last + 1 : Math.min(normal, last + 1);
            reachTicks[i + 1] = acc; // 웨이브 i+1 시작
            acc += len;
        }
        reachTicks[waves.size() + 1] = acc;
    }

    /** 시뮬레이션 틱 길이 (SimConst.TICK_MS) */
    public static final long TICK_MS = 50;

    /** 웨이브 w를 시작할 수 있는 가장 이른 틱. 모르면 0 */
    public long waveReachTicks(long wave) {
        return wave >= 1 && wave < reachTicks.length ? reachTicks[(int) wave] : 0;
    }

    public int waveCount() {
        return waveCount;
    }

    public List<Integer> bossWaves() {
        return List.copyOf(bossWaves);
    }

    public int turnTicksPerSpeed() {
        return turnTicksPerSpeed;
    }

    public static MetaData load(Path dir) {
        JsonNode rules = read(dir.resolve("rules.json"));
        MetaData d = new MetaData(read(dir.resolve("meta.json")), read(dir.resolve("units.json")), rules);
        Path waves = dir.resolve("waves.json");
        if (Files.exists(waves)) {
            d.loadWaves(read(waves), rules);
        }
        d.nicknames = new Nicknames(read(dir.resolve("nickname_words.json")));
        Path mail = dir.resolve("mail.json");
        if (Files.exists(mail)) {
            for (JsonNode m : read(mail).get("mails")) {
                d.gameMails.add(m);
            }
        }
        return d;
    }

    public Nicknames nicknames() {
        return nicknames;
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

    /** 출석 (217 §3) */
    public JsonNode attendance() {
        return meta().get("attendance");
    }

    /** 튜토리얼 보상 (93 §4) */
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
