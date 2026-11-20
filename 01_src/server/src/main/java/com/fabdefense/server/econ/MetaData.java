package com.fabdefense.server.econ;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 메타 규칙이 쓰는 데이터 (구현사항 37 §3). 클라이언트와 같은 data/meta.json·units.json·rules.json을 읽는다.
 * 값은 모두 정수여야 한다 (클라이언트 DataFiles.to_ints와 같다).
 */
public final class MetaData {
    /** sinceProtocol: 이 유닛을 아는 첫 앱 판 버전 앞머리 (units.json since_protocol, 없으면 0 = 늘, 345 §7-3) */
    public record Unit(String id, int grade, int sinceProtocol) {
    }

    /**
     * 요청한 앱이 아는 유닛 id (345 §7-3). 묶여 있으면 무작위 카드 풀({@link #unitsOfGrade})에서 그 밖의 유닛을 뺀다 —
     * 옛 앱이 그림 없는 카드를 받지 않게. Economy.meta·뒤 재생 지급이 그 판 버전의 데이터(장부)로 묶는다
     */
    public static final ScopedValue<Set<String>> KNOWN_UNITS = ScopedValue.newInstance();

    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final JsonNode meta;
    private final List<Unit> units = new ArrayList<>();
    private final Map<String, Unit> unitById = new HashMap<>();
    private final Map<Integer, List<Unit>> unitsByGrade = new HashMap<>();
    /** 유닛 id 모두 (데이터 차례) */
    private final Set<String> unitIds = new LinkedHashSet<>();
    private final Set<String> unitIdsView = Collections.unmodifiableSet(unitIds);
    /** 유닛 sinceProtocol 가운데 가장 큰 값 — 이 이상 앞머리는 모든 유닛을 안다 */
    private int maxSince;
    private final int freeMaxSpeed;
    private final int passMaxSpeed;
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
            Unit unit = new Unit(u.get("id").asString(), u.get("grade").intValue(), u.path("since_protocol").asInt(0));
            unitIds.add(unit.id());
            maxSince = Math.max(maxSince, unit.sinceProtocol());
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
        MetaData d = forChecks(dir);
        d.nicknames = new Nicknames(read(dir.resolve("nickname_words.json")));
        return d;
    }

    /** 판 결과 검사용 (329 §3-3): 장부의 다른 판 버전 폴더 — 9파일뿐이라 닉네임 단어는 없다 (nicknames() = null) */
    public static MetaData forChecks(Path dir) {
        JsonNode rules = read(dir.resolve("rules.json"));
        MetaData d = new MetaData(read(dir.resolve("meta.json")), read(dir.resolve("units.json")), rules);
        Path waves = dir.resolve("waves.json");
        if (Files.exists(waves)) {
            d.loadWaves(read(waves), rules);
        }
        return d;
    }

    public Nicknames nicknames() {
        return nicknames;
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

    /** 그 등급 유닛 (데이터 차례). KNOWN_UNITS가 묶여 있으면 그 앱이 아는 유닛만 — 모두 빠지면 거르지 않는다 */
    public List<Unit> unitsOfGrade(int grade) {
        List<Unit> all = unitsByGrade.getOrDefault(grade, List.of());
        if (!KNOWN_UNITS.isBound() || KNOWN_UNITS.get() == unitIdsView) {
            return all; // 묶이지 않음·이 데이터의 유닛 모두 (지금 앱 — 거를 것 없음)
        }
        Set<String> known = KNOWN_UNITS.get();
        List<Unit> in = all.stream().filter(u -> known.contains(u.id())).toList();
        return in.isEmpty() ? all : in;
    }

    /** 이 데이터의 유닛 id 모두 (345 §7-3: 장부의 그 판 버전이 아는 유닛) */
    public Set<String> unitIds() {
        return unitIdsView;
    }

    /** since_protocol ≤ protocol 인 유닛 id (장부에 데이터가 없는 판 버전 — 앞머리로만 안다, 345 §7-3) */
    public Set<String> unitIdsUpTo(int protocol) {
        if (protocol >= maxSince) {
            return unitIdsView;
        }
        Set<String> out = new LinkedHashSet<>();
        for (Unit u : units) {
            if (u.sinceProtocol() <= protocol) {
                out.add(u.id());
            }
        }
        return out;
    }

    public int freeMaxSpeed() {
        return freeMaxSpeed;
    }

    public int passMaxSpeed() {
        return passMaxSpeed;
    }
}
