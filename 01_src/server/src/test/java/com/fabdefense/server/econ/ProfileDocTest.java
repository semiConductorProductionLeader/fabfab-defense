package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

class ProfileDocTest {
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private static JsonNode tree(String s) {
        return JSON.readTree(s);
    }

    @Test
    void startUsesStartProfile() {
        ProfileDoc p = ProfileDoc.start(TestEcon.DATA);
        assertEquals(500, p.gold);
        assertEquals(100, p.diamonds);
        assertEquals(0, p.cores);
        assertEquals(0, p.parts);
        assertEquals(-1, p.passSeason);
    }

    @Test
    void clientShapeRoundTripsAndDropsDifficultyAndSettings() {
        String client = """
                {"version":1,"rev":9,"gold":12,"diamonds":34,"cores":5,"parts":6,
                 "cards":{"lathe":3},"unit_levels":{"lathe":4},"facility_levels":{"cleanroom_filter":2},
                 "pass":{"season":1,"xp":250,"premium":true,"claimed_free":[1,2],"claimed_premium":[1]},
                 "ads":{"day":"2026-09-25","counts":{"gold":2}},"ad_free":true,"starter_pack_bought":true,
                 "daily":{"day":"2026-09-25","bought":[0,5]},
                 "difficulty":1,"settings":{"locale":"ja","sound":false,"vibration":true}}""";
        ProfileDoc p = ProfileDoc.fromJson(tree(client));
        Map<String, Object> m = p.toMap();
        assertEquals(1, m.get("version"));
        assertEquals(12L, m.get("gold"));
        assertEquals(Map.of("lathe", 3L), m.get("cards"));
        assertEquals(Map.of("lathe", 4L), m.get("unit_levels"));
        assertEquals(Map.of("cleanroom_filter", 2L), m.get("facility_levels"));
        @SuppressWarnings("unchecked")
        Map<String, Object> pass = (Map<String, Object>) m.get("pass");
        assertEquals(1L, pass.get("season"));
        assertEquals(250L, pass.get("xp"));
        assertEquals(true, pass.get("premium"));
        assertEquals(List.of(1L, 2L), pass.get("claimed_free"));
        assertEquals(List.of(1L), pass.get("claimed_premium"));
        @SuppressWarnings("unchecked")
        Map<String, Object> ads = (Map<String, Object>) m.get("ads");
        assertEquals("2026-09-25", ads.get("day"));
        assertEquals(Map.of("gold", 2L), ads.get("counts"));
        assertEquals(true, m.get("ad_free"));
        assertEquals(true, m.get("starter_pack_bought"));
        assertEquals(Map.of("day", "2026-09-25", "bought", List.of(0L, 5L)), m.get("daily"));
        assertFalse(m.containsKey("difficulty"));
        assertFalse(m.containsKey("settings"));
        assertFalse(m.containsKey("rev"));
        // 한 번 더 왕복해도 같다
        assertEquals(m, ProfileDoc.fromJson(JSON.valueToTree(m)).toMap());
    }

    @Test
    void brokenValuesBecomeDefaults() {
        ProfileDoc p = ProfileDoc.fromJson(tree("""
                {"gold":"x","cards":[1],"unit_levels":{"a":"b","c":2},"pass":5,
                 "ads":{"day":3,"counts":{"gold":"x"}},"ad_free":"yes","daily":{"day":1,"bought":"x"}}"""));
        assertEquals(0, p.gold);
        assertTrue(p.cards.isEmpty());
        assertEquals(Map.of("c", 2L), p.unitLevels);
        assertEquals(-1, p.passSeason);
        assertEquals("", p.adsDay);
        assertTrue(p.adCounts.isEmpty());
        assertFalse(p.adFree);
        assertEquals("", p.dailyDay);
        assertTrue(p.dailyBought.isEmpty());
        ProfileDoc empty = ProfileDoc.fromJson(null);
        assertEquals(0, empty.gold);
        assertEquals(-1, empty.passSeason);
    }

    /** 119 §2: 옛 저장(필드 없음) = −1 (가득), 값은 왕복 */
    @Test
    void wafersDefaultFullAndRoundTrip() {
        assertEquals(-1L, ProfileDoc.fromJson(tree("{\"gold\":1}")).toMap().get("wafers"));
        assertEquals(-1L, ProfileDoc.start(TestEcon.DATA).toMap().get("wafers"));
        Map<String, Object> m = ProfileDoc.fromJson(tree("{\"wafers\":12,\"wafer_at\":345}")).toMap();
        assertEquals(12L, m.get("wafers"));
        assertEquals(345L, m.get("wafer_at"));
        assertEquals(-1L, ProfileDoc.fromJson(tree("{\"wafers\":-7}")).toMap().get("wafers"));
    }
}
