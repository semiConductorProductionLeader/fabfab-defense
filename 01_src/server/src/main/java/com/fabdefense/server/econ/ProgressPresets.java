package com.fabdefense.server.econ;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 진행 프리셋 (구현사항 295 §4). 클래스패스 `admin/presets.json` — 클라이언트 `tools/gen_admin_presets.gd`가
 * econ_audit 그날 끝 프로필로 만든다. 서버가 뜰 때 한 번 읽고, 지금 데이터에 없는 유닛·설비는 빼고 레벨은 범위로 자른다
 * (뺀 것은 dropped에 — 테스트가 0인지 본다).
 */
public final class ProgressPresets {
    private static final Logger log = LoggerFactory.getLogger(ProgressPresets.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    public static final String RESOURCE = "admin/presets.json";

    /** 프리셋 하나. summary는 파일 그대로 (보이기용) */
    public record Preset(String name, String label, String kind, long day, long gold, long diamonds, long cores,
            Map<String, Long> unitLevels, Map<String, Long> cards, Map<String, Long> facilityLevels,
            Map<String, Long> facilityShards, long attendanceCount, boolean passPremium, JsonNode summary) {
    }

    private final List<Preset> list;
    private final JsonNode source;
    private final List<String> dropped;

    private ProgressPresets(List<Preset> list, JsonNode source, List<String> dropped) {
        this.list = List.copyOf(list);
        this.source = source;
        this.dropped = Collections.unmodifiableList(dropped);
    }

    public static ProgressPresets empty() {
        return new ProgressPresets(List.of(), null, new ArrayList<>());
    }

    /** 클래스패스에서. 파일이 없으면 빈 목록 (경고) */
    public static ProgressPresets load(MetaData d) {
        try (InputStream in = ProgressPresets.class.getClassLoader().getResourceAsStream(RESOURCE)) {
            if (in == null) {
                log.warn("운영자 프리셋 없음 ({})", RESOURCE);
                return empty();
            }
            return parse(JSON.readTree(in), d);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    public static ProgressPresets parse(JsonNode doc, MetaData d) {
        List<Preset> out = new ArrayList<>();
        List<String> dropped = new ArrayList<>();
        long maxLevel = d.unitLevels().get("max_level").longValue();
        for (JsonNode p : doc.path("presets")) {
            String name = p.path("name").asString("");
            if (!name.matches("[a-z0-9_]{1,32}")) {
                dropped.add("name:" + name);
                continue;
            }
            Map<String, Long> levels = new LinkedHashMap<>();
            for (var e : p.path("unit_levels").properties()) {
                if (d.unit(e.getKey()) == null) {
                    dropped.add(name + ".unit_levels." + e.getKey());
                    continue;
                }
                levels.put(e.getKey(), Math.max(1, Math.min(maxLevel, e.getValue().asLong())));
            }
            Map<String, Long> cards = new LinkedHashMap<>();
            for (var e : p.path("cards").properties()) {
                if (d.unit(e.getKey()) == null) {
                    dropped.add(name + ".cards." + e.getKey());
                    continue;
                }
                cards.put(e.getKey(), Math.max(0, e.getValue().asLong()));
            }
            Map<String, Long> fl = facilityMap(p.path("facility_levels"), d, name + ".facility_levels", dropped, true);
            Map<String, Long> fs = facilityMap(p.path("facility_shards"), d, name + ".facility_shards", dropped, false);
            out.add(new Preset(name, p.path("label").asString(name), p.path("kind").asString(""), p.path("day").asLong(0),
                    Math.max(0, p.path("gold").asLong()), Math.max(0, p.path("diamonds").asLong()),
                    Math.max(0, p.path("cores").asLong()), levels, cards, fl, fs,
                    Math.max(0, p.path("attendance_count").asLong()), p.path("pass_premium").asBoolean(false),
                    p.path("summary")));
        }
        if (!dropped.isEmpty()) {
            log.warn("운영자 프리셋: 지금 데이터에 없는 값을 뺐다 {} — tools/gen_admin_presets.gd로 다시 만든다", dropped);
        }
        return new ProgressPresets(out, doc.get("source"), dropped);
    }

    private static Map<String, Long> facilityMap(JsonNode m, MetaData d, String where, List<String> dropped,
            boolean level) {
        Map<String, Long> out = new LinkedHashMap<>();
        for (var e : m.properties()) {
            JsonNode f = d.facility(e.getKey());
            if (f == null) {
                dropped.add(where + "." + e.getKey());
                continue;
            }
            long v = Math.max(0, e.getValue().asLong());
            out.put(e.getKey(), level ? Math.min(f.get("max_level").asLong(), v) : v);
        }
        return out;
    }

    public List<Preset> list() {
        return list;
    }

    /** 없으면 null */
    public Preset get(String name) {
        for (Preset p : list) {
            if (p.name().equals(name)) {
                return p;
            }
        }
        return null;
    }

    public JsonNode source() {
        return source;
    }

    /** 읽을 때 뺀 값 (데이터와 맞지 않음) */
    public List<String> dropped() {
        return dropped;
    }
}
