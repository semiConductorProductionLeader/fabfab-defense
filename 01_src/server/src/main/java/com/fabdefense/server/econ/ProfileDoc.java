package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/**
 * 서버 프로필 (구현사항 37 §3). 클라이언트 Profile(13 §4)과 같은 JSON 모양이고, difficulty·settings는 없다 (기기에만).
 * 읽기는 너그럽다: 없거나 타입이 틀린 값은 기본값.
 */
public final class ProfileDoc {
    public static final int VERSION = 1;
    /** 옛 저장의 parts가 옮겨 가는 유물 (149 §2) */
    static final String OLD_PARTS_FACILITY = "cleanroom_filter";

    public long gold;
    public long diamonds;
    public long cores;
    public final Map<String, Long> cards = new LinkedHashMap<>();
    public final Map<String, Long> unitLevels = new LinkedHashMap<>();
    public final Map<String, Long> facilityLevels = new LinkedHashMap<>();
    /** 유물별 조각 (149 §2, 코드 이름은 설비) */
    public final Map<String, Long> facilityShards = new LinkedHashMap<>();
    public long passSeason = -1;
    public long passXp;
    public boolean passPremium;
    public List<Long> claimedFree = new ArrayList<>();
    public List<Long> claimedPremium = new ArrayList<>();
    /** 이번 시즌에 받은 보너스 상자 수 (219 §2) */
    public long passBonusClaimed;
    /** 지난 시즌 프리미엄으로 받은 단계 (289 §6: 시즌이 지난 뒤 환불 회수용). 최근 PREMIUM_HISTORY개 */
    public List<PremiumSeason> premiumHistory = new ArrayList<>();
    public static final int PREMIUM_HISTORY = 3;

    public record PremiumSeason(long season, List<Long> tiers) {
    }
    public String adsDay = "";
    public Map<String, Long> adCounts = new LinkedHashMap<>();
    public boolean adFree;
    public boolean starterPackBought;
    /** 튜토리얼 보상을 받았다 (93 §4) */
    public boolean tutorialRewarded;
    /** 일일 상점 (85 §4): 날짜 키와 그날 산 칸 */
    public String dailyDay = "";
    public List<Long> dailyBought = new ArrayList<>();
    /** 오늘 일일 상점을 새로 고친 횟수 (221 §2) */
    public long dailyRefresh;
    /** 웨이퍼 (119 §2): −1 = 가득 (아직 쓴 적 없음), waferAt = wafers가 맞았던 유닉스 초 */
    public long wafers = -1;
    public long waferAt;
    /** 받은 우편 id (179 §2) */
    public List<String> mailClaimed = new ArrayList<>();
    /** 가진 전용 이모트 id (185 §3-3). 영구 */
    public List<String> emotes = new ArrayList<>();
    /** 하루 첫 판 보너스를 마지막으로 받은 날 YYYY-MM-DD (189 §2-1). 처음 "" */
    public String firstMatchDay = "";
    /** 하루 첫 승리 상자를 받은 날 YYYY-MM-DD (213 §4). 처음 "" */
    public String firstWinDay = "";
    /** 웨이브 돌파 보상 (335 §1): 지금까지 받은 가장 높은 단계 웨이브. 처음 0 */
    public long milestoneWave;
    /** 출석 (217 §2): 마지막으로 받은 날 YYYY-MM-DD, 지금까지 받은 횟수. 처음 "", 0 */
    public String attendanceDay = "";
    public long attendanceCount;
    /** 닉네임 (272 §2·§3-1): 형용사·명사 인덱스와 번호. nickA −1 = 아직 없음 (읽을 때 Economy.load가 채운다) */
    public long nickA = -1;
    public long nickN;
    public long nickNum;
    /** 처음 이름 정하기 창(274)을 이 계정이 봤다 (278 §1). 기기 값 settings.nick_intro_done과 따로. 처음 false */
    public boolean nickIntroSeen;
    /** 오늘의 도전 무료 판을 쓴 날 번호 (340 §1, MetaRules.dailyIndex). 처음 −1 */
    public long dailyFreeDay = -1;

    public static ProfileDoc start(MetaData d) {
        ProfileDoc p = new ProfileDoc();
        JsonNode s = d.startProfile();
        p.gold = s.get("gold").longValue();
        p.diamonds = s.get("diamonds").longValue();
        p.cores = s.get("cores").longValue();
        return p;
    }

    public static ProfileDoc fromJson(JsonNode d) {
        ProfileDoc p = new ProfileDoc();
        if (d == null || !d.isObject()) {
            return p;
        }
        p.gold = num(d, "gold", 0);
        p.diamonds = num(d, "diamonds", 0);
        p.cores = num(d, "cores", 0);
        numMap(d.get("cards"), p.cards);
        numMap(d.get("unit_levels"), p.unitLevels);
        numMap(d.get("facility_levels"), p.facilityLevels);
        numMap(d.get("facility_shards"), p.facilityShards);
        // 옛 공용 설비 부품 → 클린룸 필터 조각 (149 §2: 그때 유물은 그것 하나뿐)
        long oldParts = num(d, "parts", 0);
        if (oldParts > 0) {
            p.facilityShards.put(OLD_PARTS_FACILITY, p.shardCount(OLD_PARTS_FACILITY) + oldParts);
        }
        JsonNode ps = d.get("pass");
        if (ps != null && ps.isObject()) {
            p.passSeason = num(ps, "season", -1);
            p.passXp = num(ps, "xp", 0);
            p.passPremium = bool(ps, "premium");
            p.claimedFree = numList(ps.get("claimed_free"));
            p.claimedPremium = numList(ps.get("claimed_premium"));
            p.passBonusClaimed = Math.max(0, num(ps, "bonus_claimed", 0));
        }
        JsonNode ad = d.get("ads");
        if (ad != null && ad.isObject()) {
            JsonNode day = ad.get("day");
            p.adsDay = day != null && day.isString() ? day.asString() : "";
            numMap(ad.get("counts"), p.adCounts);
        }
        p.adFree = bool(d, "ad_free");
        JsonNode ph = d.get("premium_history");
        if (ph != null && ph.isArray()) {
            for (JsonNode h : ph) {
                if (h.isObject() && p.premiumHistory.size() < PREMIUM_HISTORY) {
                    p.premiumHistory.add(new PremiumSeason(num(h, "season", -1), numList(h.get("tiers"))));
                }
            }
        }
        p.starterPackBought = bool(d, "starter_pack_bought");
        p.tutorialRewarded = bool(d, "tutorial_rewarded");
        JsonNode dl = d.get("daily");
        if (dl != null && dl.isObject()) {
            JsonNode day = dl.get("day");
            p.dailyDay = day != null && day.isString() ? day.asString() : "";
            p.dailyBought = numList(dl.get("bought"));
            p.dailyRefresh = Math.max(0, num(dl, "refresh", 0));
        }
        p.wafers = Math.max(-1, num(d, "wafers", -1));
        p.waferAt = num(d, "wafer_at", 0);
        JsonNode mc = d.get("mail_claimed");
        if (mc != null && mc.isArray()) {
            for (JsonNode x : mc) {
                if (x.isString()) {
                    p.mailClaimed.add(x.asString());
                }
            }
        }
        JsonNode em = d.get("emotes");
        if (em != null && em.isArray()) {
            for (JsonNode x : em) {
                if (x.isString() && !p.emotes.contains(x.asString())) {
                    p.emotes.add(x.asString());
                }
            }
        }
        JsonNode fd = d.get("first_match_day");
        p.firstMatchDay = fd != null && fd.isString() ? fd.asString() : "";
        JsonNode fw = d.get("first_win_day");
        p.firstWinDay = fw != null && fw.isString() ? fw.asString() : "";
        p.milestoneWave = Math.max(0, num(d, "milestone_wave", 0));
        JsonNode atd = d.get("attendance_day");
        p.attendanceDay = atd != null && atd.isString() ? atd.asString() : "";
        p.attendanceCount = Math.max(0, num(d, "attendance_count", 0));
        p.nickIntroSeen = bool(d, "nick_intro_seen");
        p.dailyFreeDay = Math.max(-1, num(d, "daily_free_day", -1));
        JsonNode nk = d.get("nickname");
        if (nk != null && nk.isObject()) {
            long a = num(nk, "a", -1);
            long n = num(nk, "n", -1);
            long nm = num(nk, "num", -1);
            // 형태만 본다 (범위 밖 인덱스도 받아 둔다, 272 §2)
            if (a >= 0 && n >= 0 && nm >= 0 && nm <= Nicknames.NUM_MAX) {
                p.nickA = a;
                p.nickN = n;
                p.nickNum = nm;
            }
        }
        return p;
    }

    public Map<String, Object> toMap() {
        Map<String, Object> pass = new LinkedHashMap<>();
        pass.put("season", passSeason);
        pass.put("xp", passXp);
        pass.put("premium", passPremium);
        pass.put("claimed_free", List.copyOf(claimedFree));
        pass.put("claimed_premium", List.copyOf(claimedPremium));
        pass.put("bonus_claimed", passBonusClaimed);
        Map<String, Object> ads = new LinkedHashMap<>();
        ads.put("day", adsDay);
        ads.put("counts", new LinkedHashMap<>(adCounts));
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("version", VERSION);
        m.put("gold", gold);
        m.put("diamonds", diamonds);
        m.put("cores", cores);
        m.put("cards", new LinkedHashMap<>(cards));
        m.put("unit_levels", new LinkedHashMap<>(unitLevels));
        m.put("facility_levels", new LinkedHashMap<>(facilityLevels));
        m.put("facility_shards", new LinkedHashMap<>(facilityShards));
        m.put("pass", pass);
        m.put("ads", ads);
        m.put("ad_free", adFree);
        m.put("starter_pack_bought", starterPackBought);
        m.put("tutorial_rewarded", tutorialRewarded);
        Map<String, Object> daily = new LinkedHashMap<>();
        daily.put("day", dailyDay);
        daily.put("bought", List.copyOf(dailyBought));
        daily.put("refresh", dailyRefresh);
        m.put("daily", daily);
        m.put("wafers", wafers);
        m.put("wafer_at", waferAt);
        m.put("mail_claimed", List.copyOf(mailClaimed));
        m.put("emotes", List.copyOf(emotes));
        m.put("first_match_day", firstMatchDay);
        m.put("first_win_day", firstWinDay);
        m.put("milestone_wave", milestoneWave);
        m.put("attendance_day", attendanceDay);
        m.put("attendance_count", attendanceCount);
        m.put("nick_intro_seen", nickIntroSeen);
        m.put("daily_free_day", dailyFreeDay);
        if (!premiumHistory.isEmpty()) {
            List<Map<String, Object>> ph = new ArrayList<>();
            for (PremiumSeason h : premiumHistory) {
                Map<String, Object> e = new LinkedHashMap<>();
                e.put("season", h.season());
                e.put("tiers", List.copyOf(h.tiers()));
                ph.add(e);
            }
            m.put("premium_history", ph);
        }
        if (hasNickname()) {
            m.put("nickname", nicknameMap());
        }
        return m;
    }

    public boolean hasNickname() {
        return nickA >= 0;
    }

    /** {a, n, num}. 없으면 null */
    public Map<String, Object> nicknameMap() {
        if (!hasNickname()) {
            return null;
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("a", nickA);
        m.put("n", nickN);
        m.put("num", nickNum);
        return m;
    }

    public long unitLevel(String id) {
        return unitLevels.getOrDefault(id, 1L);
    }

    public long facilityLevel(String id) {
        return facilityLevels.getOrDefault(id, 0L);
    }

    public long cardCount(String id) {
        return cards.getOrDefault(id, 0L);
    }

    public long shardCount(String id) {
        return facilityShards.getOrDefault(id, 0L);
    }

    private static long num(JsonNode d, String k, long def) {
        JsonNode v = d.get(k);
        return v != null && v.isNumber() ? v.longValue() : def;
    }

    private static boolean bool(JsonNode d, String k) {
        JsonNode v = d.get(k);
        return v != null && v.isBoolean() && v.booleanValue();
    }

    private static void numMap(JsonNode v, Map<String, Long> out) {
        if (v == null || !v.isObject()) {
            return;
        }
        for (var e : v.properties()) {
            if (e.getValue().isNumber()) {
                out.put(e.getKey(), e.getValue().longValue());
            }
        }
    }

    private static List<Long> numList(JsonNode v) {
        List<Long> out = new ArrayList<>();
        if (v != null && v.isArray()) {
            for (JsonNode x : v) {
                if (x.isNumber()) {
                    out.add(x.longValue());
                }
            }
        }
        return out;
    }
}
