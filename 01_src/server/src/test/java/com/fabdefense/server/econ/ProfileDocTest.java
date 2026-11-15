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
        assertTrue(p.facilityShards.isEmpty());
        assertFalse(p.toMap().containsKey("parts"));
        assertEquals(-1, p.passSeason);
    }

    @Test
    void clientShapeRoundTripsAndDropsDifficultyAndSettings() {
        String client = """
                {"version":1,"rev":9,"gold":12,"diamonds":34,"cores":5,"parts":6,
                 "cards":{"lathe":3},"unit_levels":{"lathe":4},"facility_levels":{"cleanroom_filter":2},
                 "pass":{"season":1,"xp":250,"premium":true,"claimed_free":[1,2],"claimed_premium":[1]},
                 "ads":{"day":"2026-09-25","counts":{"gold":2}},"ad_free":true,"starter_pack_bought":true,
                 "daily":{"day":"2026-09-25","bought":[0,5],"refresh":2},
                 "difficulty":1,"settings":{"locale":"ja","sound":false,"vibration":true}}""";
        ProfileDoc p = ProfileDoc.fromJson(tree(client));
        Map<String, Object> m = p.toMap();
        assertEquals(1, m.get("version"));
        assertEquals(12L, m.get("gold"));
        assertEquals(Map.of("lathe", 3L), m.get("cards"));
        assertEquals(Map.of("lathe", 4L), m.get("unit_levels"));
        assertEquals(Map.of("cleanroom_filter", 2L), m.get("facility_levels"));
        // 옛 parts 6 → 클린룸 필터 조각 (149 §2)
        assertEquals(Map.of("cleanroom_filter", 6L), m.get("facility_shards"));
        assertFalse(m.containsKey("parts"));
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
        assertEquals(Map.of("day", "2026-09-25", "bought", List.of(0L, 5L), "refresh", 2L), m.get("daily"));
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

    /** 149 §2: facility_shards 왕복, 옛 parts는 클린룸 필터 조각에 더한다 (0 이하는 버림) */
    @Test
    void facilityShardsRoundTripAndPartsMigration() {
        ProfileDoc p = ProfileDoc.fromJson(tree("""
                {"facility_shards":{"gold_wire":4,"probe_card":"x"}}"""));
        assertEquals(4, p.shardCount("gold_wire"));
        assertEquals(0, p.shardCount("probe_card"));
        Map<String, Object> m = p.toMap();
        assertEquals(Map.of("gold_wire", 4L), m.get("facility_shards"));
        assertEquals(m, ProfileDoc.fromJson(JSON.valueToTree(m)).toMap());

        ProfileDoc old = ProfileDoc.fromJson(tree("""
                {"parts":7,"facility_shards":{"cleanroom_filter":3,"gold_wire":1}}"""));
        assertEquals(10, old.shardCount("cleanroom_filter"));
        assertEquals(1, old.shardCount("gold_wire"));
        Map<String, Object> om = old.toMap();
        assertFalse(om.containsKey("parts"));
        // 저장한 뒤 다시 읽어도 두 번 더하지 않는다
        assertEquals(10, ProfileDoc.fromJson(JSON.valueToTree(om)).shardCount("cleanroom_filter"));

        assertTrue(ProfileDoc.fromJson(tree("{\"parts\":0}")).facilityShards.isEmpty());
        assertTrue(ProfileDoc.fromJson(tree("{\"parts\":-3}")).facilityShards.isEmpty());
    }

    /** 189 §2-1 */
    @Test
    void firstMatchDayRoundTrip() {
        ProfileDoc p = ProfileDoc.fromJson(tree("{\"gold\":1,\"first_match_day\":\"2026-09-27\"}"));
        assertEquals("2026-09-27", p.firstMatchDay);
        assertEquals("2026-09-27", p.toMap().get("first_match_day"));
        assertEquals("", ProfileDoc.fromJson(tree("{\"gold\":1}")).firstMatchDay);
        assertEquals("", ProfileDoc.fromJson(tree("{\"first_match_day\":5}")).firstMatchDay);
        ProfileDoc w = ProfileDoc.fromJson(tree("{\"gold\":1,\"first_win_day\":\"2026-09-27\"}"));
        assertEquals("2026-09-27", w.firstWinDay);
        assertEquals("2026-09-27", w.toMap().get("first_win_day"));
        assertEquals("", ProfileDoc.fromJson(tree("{\"first_win_day\":5}")).firstWinDay);
    }

    /** 335 §2 */
    @Test
    void milestoneWaveRoundTrip() {
        ProfileDoc p = ProfileDoc.fromJson(tree("{\"gold\":1,\"milestone_wave\":15}"));
        assertEquals(15, p.milestoneWave);
        assertEquals(15L, p.toMap().get("milestone_wave"));
        assertEquals(0, ProfileDoc.fromJson(tree("{\"gold\":1}")).milestoneWave);
        assertEquals(0, ProfileDoc.fromJson(tree("{\"milestone_wave\":-3}")).milestoneWave);
    }

    /** 217 §2 */
    @Test
    void attendanceRoundTrip() {
        ProfileDoc p = ProfileDoc.fromJson(tree("{\"attendance_day\":\"2026-09-27\",\"attendance_count\":9}"));
        assertEquals("2026-09-27", p.attendanceDay);
        assertEquals(9L, p.attendanceCount);
        assertEquals("2026-09-27", p.toMap().get("attendance_day"));
        assertEquals(9L, p.toMap().get("attendance_count"));
        ProfileDoc old = ProfileDoc.fromJson(tree("{\"gold\":1}"));
        assertEquals("", old.attendanceDay);
        assertEquals(0L, old.attendanceCount);
        ProfileDoc bad = ProfileDoc.fromJson(tree("{\"attendance_day\":5,\"attendance_count\":-4}"));
        assertEquals("", bad.attendanceDay);
        assertEquals(0L, bad.attendanceCount, "음수는 0");
    }

    /** 221 §2: daily.refresh — 없음·음수·문자열은 0 */
    @Test
    void dailyRefreshRead() {
        assertEquals(0L, ProfileDoc.fromJson(tree("{\"daily\":{\"day\":\"d\",\"bought\":[1]}}")).dailyRefresh);
        assertEquals(0L, ProfileDoc.fromJson(tree("{\"daily\":{\"refresh\":-2}}")).dailyRefresh);
        assertEquals(0L, ProfileDoc.fromJson(tree("{\"daily\":{\"refresh\":\"x\"}}")).dailyRefresh);
        assertEquals(2L, ProfileDoc.fromJson(tree("{\"daily\":{\"refresh\":2}}")).dailyRefresh);
    }

    /** 219 §2 */
    @Test
    void passBonusClaimedRoundTrip() {
        ProfileDoc p = ProfileDoc.fromJson(tree("{\"pass\":{\"season\":1,\"xp\":4000,\"bonus_claimed\":2}}"));
        assertEquals(2L, p.passBonusClaimed);
        assertEquals(2L, ((Map<?, ?>) p.toMap().get("pass")).get("bonus_claimed"));
        assertEquals(0L, ProfileDoc.fromJson(tree("{\"pass\":{\"season\":1}}")).passBonusClaimed, "옛 프로필");
        assertEquals(0L, ProfileDoc.fromJson(tree("{\"pass\":{\"bonus_claimed\":-3}}")).passBonusClaimed, "음수는 0");
        assertEquals(0L, ProfileDoc.fromJson(tree("{\"pass\":{\"bonus_claimed\":\"x\"}}")).passBonusClaimed, "문자열은 0");
    }

    @Test
    void emotesRoundTrip() {
        // 185 §3-3: 가진 전용 이모트, 문자열만
        ProfileDoc p = ProfileDoc.fromJson(tree("{\"gold\":1,\"emotes\":[\"crown\",3,\"cheer\",\"crown\"]}"));
        assertEquals(List.of("crown", "cheer"), p.emotes);
        assertEquals(List.of("crown", "cheer"), p.toMap().get("emotes"));
        assertEquals(List.of(), ProfileDoc.fromJson(tree("{\"gold\":1}")).toMap().get("emotes"));
        assertEquals(List.of(), ProfileDoc.fromJson(tree("{\"emotes\":\"x\"}")).emotes);
    }

    @Test
    void nickIntroSeenRoundTrip() {
        // 278 §1: 없거나 참·거짓이 아니면 거짓, toMap에 늘 있음
        assertTrue(ProfileDoc.fromJson(tree("{\"nick_intro_seen\":true}")).nickIntroSeen);
        assertEquals(true, ProfileDoc.fromJson(tree("{\"nick_intro_seen\":true}")).toMap().get("nick_intro_seen"));
        assertEquals(false, ProfileDoc.fromJson(tree("{\"gold\":1}")).toMap().get("nick_intro_seen"), "옛 프로필");
        assertFalse(ProfileDoc.fromJson(tree("{\"nick_intro_seen\":\"yes\"}")).nickIntroSeen);
        assertFalse(ProfileDoc.fromJson(tree("{\"nick_intro_seen\":1}")).nickIntroSeen);
    }

    /** 340 §1: 오늘의 도전 무료 판을 쓴 날 번호. 없으면 −1 */
    @Test
    void dailyFreeDayRoundTrip() {
        assertEquals(-1L, ProfileDoc.fromJson(tree("{\"gold\":1}")).toMap().get("daily_free_day"), "옛 프로필");
        assertEquals(20406L, ProfileDoc.fromJson(tree("{\"daily_free_day\":20406}")).toMap().get("daily_free_day"));
        assertEquals(-1L, ProfileDoc.fromJson(tree("{\"daily_free_day\":\"x\"}")).dailyFreeDay);
        assertEquals(-1L, ProfileDoc.fromJson(tree("{\"daily_free_day\":-7}")).dailyFreeDay);
    }

    @Test
    void nicknameRoundTrip() {
        // 272 §3-1: {a, n, num}. 없거나 모양이 틀리면 없음 (키도 없음)
        ProfileDoc p = ProfileDoc.fromJson(tree("{\"nickname\":{\"a\":3,\"n\":70,\"num\":482}}"));
        assertTrue(p.hasNickname());
        assertEquals(Map.of("a", 3L, "n", 70L, "num", 482L), p.toMap().get("nickname"));
        assertFalse(ProfileDoc.fromJson(tree("{\"gold\":1}")).toMap().containsKey("nickname"), "옛 프로필");
        for (String bad : List.of("{\"a\":-1,\"n\":0,\"num\":1}", "{\"a\":0,\"n\":0,\"num\":10000}",
                "{\"a\":\"x\",\"n\":0,\"num\":1}", "{\"a\":0,\"n\":0}", "3")) {
            assertFalse(ProfileDoc.fromJson(tree("{\"nickname\":" + bad + "}")).hasNickname(), bad);
        }
    }
}
