package com.fabdefense.server.econ;

import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.random.RandomGenerator;
import tools.jackson.databind.JsonNode;

/**
 * 메타 규칙 (구현사항 13, 37 §3). 클라이언트 UnitUpgrade·Facility·BoxOpener·SeasonPass·MatchRewards·Shop·MatchSetup을
 * 절마다 그대로 옮긴다. 거절은 null(또는 false)이고 그때 프로필은 바뀌지 않는다.
 * 항목 결과는 13 §7의 {kind, amount, unit_id?}, 유물 조각은 {kind: relic_shards, amount, facility_id} (149 §5).
 */
public final class MetaRules {
    public static final int LEGENDARY = 4;
    public static final int OUTCOME_NONE = 0;
    public static final int OUTCOME_WIN = 1;

    private MetaRules() {
    }

    // ---- 유닛 강화 (13 §5, UnitUpgrade) ----

    public record UnitCost(long gold, long cards, long cores) {
    }

    /** level → level+1 비용. 최대 레벨이면 null. 모든 등급이 골드 + 그 유닛 카드 (전설 카드는 293 §2), cores는 늘 0 */
    public static UnitCost unitCost(MetaData d, MetaData.Unit unit, long level) {
        JsonNode ul = d.unitLevels();
        if (level < 1 || level >= ul.get("max_level").longValue()) {
            return null;
        }
        int i = (int) level - 1;
        long gold = ul.get("upgrade_gold").get(i).longValue() * ul.get("grade_gold_bp").get(unit.grade()).longValue()
                / 10000;
        // 카드 = 곡선 × 등급 배율, 올림 (구현사항 131 §2, 전설은 293 §2)
        long cards = (ul.get("upgrade_cards").get(i).longValue() * ul.get("grade_cards_bp").get(unit.grade()).longValue()
                + 9999) / 10000;
        return new UnitCost(gold, cards, 0);
    }

    /**
     * 전설의 모자란 카드를 코어로 채워 올리는 비용 (293 §2): cards = 가진 카드에서 쓰는 장, cores = ceil(모자란 장 × 코어 값 / 필요 장).
     * 코어 값 = upgrade_cores[L−1]. 전설이 아니거나 최대 레벨이면 null. 클라이언트 UnitUpgrade.fill_cost와 같다
     */
    public static UnitCost fillCost(ProfileDoc p, MetaData d, MetaData.Unit unit) {
        long lv = p.unitLevel(unit.id());
        UnitCost c = unitCost(d, unit, lv);
        if (c == null || unit.grade() != LEGENDARY) {
            return null;
        }
        long need = c.cards();
        long use = Math.max(0, Math.min(p.cardCount(unit.id()), need));
        long shortfall = need - use;
        long price = d.unitLevels().get("upgrade_cores").get((int) lv - 1).longValue();
        long cores = shortfall > 0 ? (shortfall * price + need - 1) / Math.max(1, need) : 0;
        return new UnitCost(c.gold(), use, cores);
    }

    /**
     * 코어로 채우기 요청이 본 코어 값(seen, 없으면 음수)과 서버 값이 다른가 (293 §3, 리뷰): 두 번 누름·다른 기기에서 바뀐 값으로
     * 보지 못한 값을 치르지 않게. 채우기가 아니거나 값을 안 보냈거나(옛 앱) 전설이 아니면 false
     */
    public static boolean fillPriceChanged(ProfileDoc p, MetaData d, String unitId, boolean fill, long seen) {
        MetaData.Unit unit = d.unit(unitId);
        if (!fill || seen < 0 || unit == null || unit.grade() != LEGENDARY) {
            return false;
        }
        UnitCost c = fillCost(p, d, unit);
        return c == null || c.cores() != seen;
    }

    public static boolean upgradeUnit(ProfileDoc p, MetaData d, String unitId) {
        return upgradeUnit(p, d, unitId, false);
    }

    /** fill = 전설이면 모자란 카드를 코어로 채운다 (293 §2·§3). 전설이 아니면 fill은 무시 */
    public static boolean upgradeUnit(ProfileDoc p, MetaData d, String unitId, boolean fill) {
        MetaData.Unit unit = d.unit(unitId);
        if (unit == null) {
            return false;
        }
        UnitCost c = fill && unit.grade() == LEGENDARY ? fillCost(p, d, unit) : unitCost(d, unit, p.unitLevel(unitId));
        // 비용 0인 재화는 보지 않는다: 환불 회수로 음수가 된 코어가 코어 안 드는 강화까지 막지 않게 (246 §4-2)
        if (c == null || lacks(p.gold, c.gold()) || lacks(p.cardCount(unitId), c.cards())
                || lacks(p.cores, c.cores())) {
            return false;
        }
        p.gold -= c.gold();
        p.cores -= c.cores();
        if (c.cards() > 0) {
            p.cards.put(unitId, p.cardCount(unitId) - c.cards());
        }
        p.unitLevels.put(unitId, p.unitLevel(unitId) + 1);
        return true;
    }

    /** 필요 > 0 이고 가진 것 < 필요 */
    static boolean lacks(long have, long need) {
        return need > 0 && have < need;
    }

    // ---- 유물 (13 §6, 149 — 코드 이름은 설비, Facility) ----

    public record FacilityCost(long shards, long gold) {
    }

    /** 없는 유물·최대 레벨이면 null. 비용은 그 유물의 조각 + 골드 (149 §2) */
    public static FacilityCost facilityCost(MetaData d, String id, long level) {
        JsonNode f = d.facility(id);
        if (f == null || level < 0 || level >= f.get("max_level").longValue()) {
            return null;
        }
        return new FacilityCost(f.get("shards_base").longValue() + f.get("shards_step").longValue() * level,
                f.get("gold_base").longValue() + f.get("gold_step").longValue() * level);
    }

    public static boolean levelUpFacility(ProfileDoc p, MetaData d, String id) {
        FacilityCost c = facilityCost(d, id, p.facilityLevel(id));
        if (c == null || p.shardCount(id) < c.shards() || p.gold < c.gold()) {
            return false;
        }
        p.facilityShards.put(id, p.shardCount(id) - c.shards());
        p.gold -= c.gold();
        p.facilityLevels.put(id, p.facilityLevel(id) + 1);
        return true;
    }

    /** 공동 카운터 한도 보너스 (151 §2: 5레벨마다 +1, 올림) */
    public static long counterBonus(ProfileDoc p, MetaData d) {
        return relicTotal(p, d, "counter");
    }

    /** 판 보상 골드 보너스 bp (149 §3, 151 §2) */
    public static long goldBp(ProfileDoc p, MetaData d) {
        return relicTotal(p, d, "reward_gold_bp");
    }

    /** 유물 효과 값 (151 §2, 클라이언트 RelicMath): 레벨 L(0~max)의 값 = ceil(L / every) × per_level, 같은 효과는 합 */
    static long relicTotal(ProfileDoc p, MetaData d, String effect) {
        long total = 0;
        for (JsonNode f : d.facilities()) {
            if (!effect.equals(f.get("effect").asString())) {
                continue;
            }
            long lv = Math.max(0, Math.min(p.facilityLevel(f.get("id").asString()), f.get("max_level").longValue()));
            JsonNode every = f.get("every");
            long e = every == null ? 1 : every.longValue();
            total += (lv + e - 1) / e * f.get("per_level").longValue();
        }
        return total;
    }

    // ---- 유물 뽑기 (149 §4, RelicDraw) ----

    /**
     * n = 1 또는 10. n이 틀리거나 값(relic_draw.cost_kind: gold|diamonds) cost × n이 모자라면 null (아무것도 안 바뀜).
     * 아니면 값을 내고 n번 뽑은 항목 [{kind: relic_shards, amount, facility_id}]
     */
    public static List<Map<String, Object>> relicDraw(ProfileDoc p, MetaData d, RandomGenerator rng, int n) {
        JsonNode r = d.relicDraw();
        if (n != 1 && n != 10) {
            return null;
        }
        long price = r.get("cost").longValue() * n;
        String kind = r.get("cost_kind").asString();
        switch (kind) {
            case "gold" -> {
                if (p.gold < price) {
                    return null;
                }
                p.gold -= price;
            }
            case "diamonds" -> {
                if (p.diamonds < price) {
                    return null;
                }
                p.diamonds -= price;
            }
            default -> {
                return null;
            }
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            out.add(grantRelicShards(p, d, rng, r.get("min").longValue(), r.get("max").longValue(), null));
        }
        return out;
    }

    /**
     * 유물 하나를 고르게 뽑아(데이터 순서) 조각 lo~hi개를 더한다. 상자·패스의 relic_shards 항목도 이것.
     * fixedId가 있으면 그 유물 (결제 상품·패스 보상, 149 리뷰 I-2)
     */
    static Map<String, Object> grantRelicShards(ProfileDoc p, MetaData d, RandomGenerator rng, long lo, long hi,
            String fixedId) {
        List<String> ids = new ArrayList<>();
        for (JsonNode f : d.facilities()) {
            ids.add(f.get("id").asString());
        }
        String id = fixedId != null ? fixedId : ids.get(rng.nextInt(0, ids.size()));
        long amount = rng.nextLong(lo, hi + 1);
        p.facilityShards.put(id, p.shardCount(id) + amount);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("kind", "relic_shards");
        m.put("amount", amount);
        m.put("facility_id", id);
        return m;
    }

    // ---- 상자 (13 §7, 23 §2, BoxOpener) ----

    /** 다이아가 모자라거나 없는 상자면 null. pay false면 공짜 (광고·패스·상자 안 상자) */
    public static List<Map<String, Object>> openBox(ProfileDoc p, MetaData d, String boxId, RandomGenerator rng,
            boolean pay) {
        JsonNode b = d.box(boxId);
        if (b == null || (pay && p.diamonds < b.get("price_diamonds").longValue())) {
            return null;
        }
        if (pay) {
            p.diamonds -= b.get("price_diamonds").longValue();
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (JsonNode it : b.get("guaranteed")) {
            out.addAll(grantItem(p, d, it, rng));
        }
        int rolls = b.get("rolls").intValue();
        for (int i = 0; i < rolls; i++) {
            out.addAll(grantItem(p, d, rollItem(b, rng), rng));
        }
        return out;
    }

    /** n개 열기. 다이아가 가격 × n보다 적으면 null (일부만 열지 않는다) */
    public static List<Map<String, Object>> openMany(ProfileDoc p, MetaData d, String boxId, RandomGenerator rng,
            int n) {
        JsonNode b = d.box(boxId);
        if (b == null || n < 1 || p.diamonds < b.get("price_diamonds").longValue() * n) {
            return null;
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            out.addAll(openBox(p, d, boxId, rng, true));
        }
        return out;
    }

    static JsonNode rollItem(JsonNode b, RandomGenerator rng) {
        int r = rng.nextInt(0, 10000);
        long acc = 0;
        JsonNode table = b.get("table");
        for (JsonNode row : table) {
            acc += row.get("bp").longValue();
            if (r < acc) {
                return row.get("item");
            }
        }
        return table.get(table.size() - 1).get("item");
    }

    public static List<Map<String, Object>> grantItem(ProfileDoc p, MetaData d, JsonNode it, RandomGenerator rng) {
        String kind = it.get("kind").asString();
        switch (kind) {
            case "gold", "diamonds", "cores" -> {
                long n = rng.nextLong(it.get("min").longValue(), it.get("max").longValue() + 1);
                switch (kind) {
                    case "gold" -> p.gold += n;
                    case "diamonds" -> p.diamonds += n;
                    default -> p.cores += n;
                }
                return List.of(item(kind, n, null));
            }
            case "relic_shards" -> {
                JsonNode fixed = it.get("facility_id");
                return List.of(grantRelicShards(p, d, rng, it.get("min").longValue(), it.get("max").longValue(),
                        fixed == null ? null : fixed.asString()));
            }
            case "cards" -> {
                List<MetaData.Unit> pool = d.unitsOfGrade(it.get("grade").intValue());
                MetaData.Unit u = pool.get(rng.nextInt(0, pool.size()));
                long count = it.get("count").longValue();
                p.cards.put(u.id(), p.cardCount(u.id()) + count);
                return List.of(item("cards", count, u.id()));
            }
            case "box" -> {
                List<Map<String, Object>> r = openBox(p, d, it.get("id").asString(), rng, false);
                return r == null ? List.of() : r;
            }
            case "emote" -> {
                // 185 §3-1: 처음이면 프로필에, 가졌으면 dup 항목
                String id = it.get("id").asString();
                if (p.emotes.contains(id)) {
                    JsonNode dup = it.get("dup");
                    return dup == null ? List.of() : grantItem(p, d, dup, rng);
                }
                p.emotes.add(id);
                Map<String, Object> m = new LinkedHashMap<>();
                m.put("kind", "emote");
                m.put("id", id);
                return List.of(m);
            }
            case "bundle" -> {
                // 185 §3-2: 안 항목을 차례로
                List<Map<String, Object>> out = new ArrayList<>();
                for (JsonNode sub : it.get("items")) {
                    out.addAll(grantItem(p, d, sub, rng));
                }
                return out;
            }
            default -> {
                return List.of();
            }
        }
    }

    private static Map<String, Object> item(String kind, long amount, String unitId) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("kind", kind);
        m.put("amount", amount);
        if (unitId != null) {
            m.put("unit_id", unitId);
        }
        return m;
    }

    // ---- 시즌 패스 (13 §8, SeasonPass) ----

    private static long seasonLen(MetaData d) {
        return d.pass().get("days").longValue() * 86400;
    }

    public static long seasonIndex(MetaData d, long now) {
        long diff = now - d.pass().get("season_epoch").longValue();
        return Math.floorDiv(diff, seasonLen(d));
    }

    public static void refreshPass(ProfileDoc p, MetaData d, long now) {
        long s = seasonIndex(d, now);
        if (s > p.passSeason) {
            if (p.passPremium && !p.claimedPremium.isEmpty()) {
                // 289 §6: 지난 시즌 프리미엄으로 받은 단계를 남긴다 (시즌이 지난 뒤 환불 회수)
                p.premiumHistory.add(0, new ProfileDoc.PremiumSeason(p.passSeason, List.copyOf(p.claimedPremium)));
                while (p.premiumHistory.size() > ProfileDoc.PREMIUM_HISTORY) {
                    p.premiumHistory.remove(p.premiumHistory.size() - 1);
                }
            }
            p.passSeason = s;
            p.passXp = 0;
            p.passPremium = false;
            p.claimedFree = new ArrayList<>();
            p.claimedPremium = new ArrayList<>();
            p.passBonusClaimed = 0;
        }
    }

    public static void addXp(ProfileDoc p, MetaData d, long now, long xp) {
        refreshPass(p, d, now);
        p.passXp += Math.max(0, xp);
    }

    public static long passTier(ProfileDoc p, MetaData d, long now) {
        refreshPass(p, d, now);
        JsonNode c = d.pass();
        return Math.min(c.get("tiers").longValue(), p.passXp / c.get("xp_per_tier").longValue());
    }

    public static boolean hasPremium(ProfileDoc p, MetaData d, long now) {
        refreshPass(p, d, now);
        return p.passPremium;
    }

    public static JsonNode passReward(MetaData d, long t, boolean premium) {
        JsonNode c = d.pass();
        // 줄마다 특정 단계 덮어쓰기 (무료 코어 칸은 구현사항 133 §2)
        JsonNode overrides = c.get(premium ? "premium_overrides" : "free_overrides");
        if (overrides.has(Long.toString(t))) {
            return overrides.get(Long.toString(t));
        }
        JsonNode cycle = c.get(premium ? "premium_cycle" : "free_cycle");
        return cycle.get((int) ((t - 1) % cycle.size()));
    }

    /** 도달·안 받음·(프리미엄 줄은) 보유일 때만. 거절이면 null */
    public static List<Map<String, Object>> claimPass(ProfileDoc p, MetaData d, long now, long t, boolean premium,
            RandomGenerator rng) {
        if (t < 1 || t > passTier(p, d, now)) {
            return null;
        }
        List<Long> claimed = premium ? p.claimedPremium : p.claimedFree;
        if (claimed.contains(t) || (premium && !p.passPremium)) {
            return null;
        }
        claimed.add(t);
        return grantItem(p, d, passReward(d, t, premium), rng);
    }

    /** 모두 받기 (189 §4-1, SeasonPass.claim_all): 단계 1 → 도달, 같은 단계 무료 → 프리미엄(보유 시). 받을 것이 없으면 null */
    public static List<Map<String, Object>> claimPassAll(ProfileDoc p, MetaData d, long now, RandomGenerator rng) {
        long reached = passTier(p, d, now);
        List<Map<String, Object>> out = new ArrayList<>();
        boolean any = false;
        for (long t = 1; t <= reached; t++) {
            for (boolean premium : new boolean[] {false, true}) {
                List<Map<String, Object>> got = claimPass(p, d, now, t, premium, rng);
                if (got != null) {
                    out.addAll(got);
                    any = true;
                }
            }
        }
        // 219 §2: 단계 칸 다음에 받을 보너스 상자를 모두
        JsonNode b = d.pass().get("bonus");
        for (long i = passBonusPending(p, d, now); i > 0; i--) {
            p.passBonusClaimed++;
            for (int r = 0; r < b.get("rolls").intValue(); r++) {
                out.addAll(grantItem(p, d, rollItem(b, rng), rng));
            }
            any = true;
        }
        return any ? out : null;
    }

    /** 30단계 뒤 넘친 경험치로 받은 보너스 수 = min(max, max(0, xp − tiers × xp_per_tier) / bonus.xp) (219 §2). 옛 데이터면 0 */
    public static long passBonusEarned(ProfileDoc p, MetaData d, long now) {
        refreshPass(p, d, now);
        JsonNode c = d.pass();
        JsonNode b = c.get("bonus");
        if (b == null || !b.isObject()) {
            return 0;
        }
        long over = p.passXp - c.get("tiers").longValue() * c.get("xp_per_tier").longValue();
        return Math.min(b.get("max").longValue(), Math.max(0, over) / b.get("xp").longValue());
    }

    public static long passBonusPending(ProfileDoc p, MetaData d, long now) {
        return Math.max(0, passBonusEarned(p, d, now) - p.passBonusClaimed);
    }

    public static long maxSpeed(ProfileDoc p, MetaData d, long now) {
        return hasPremium(p, d, now) ? d.passMaxSpeed() : d.freeMaxSpeed();
    }

    // ---- 판 보상 (13 §9, MatchRewards) ----

    /**
     * bonusXp = xp 안에 든 하루 첫 판 보너스 (189 §2-1, 결과 화면 표시용). items = 판 카드 + 하루 첫 승리 상자 (213 §5, 이미 지급),
     * firstWin = 상자를 받았나, doubleCards = 광고 보상 2배로 한 번 더 줄 판 카드 (266 §4, 판 카드 전부) — 답(toMap)에는 넣지 않고
     * 재생 줄에만 적는다
     */
    public record Reward(long gold, long xp, long bonusXp, List<Map<String, Object>> items, boolean firstWin,
            List<Map<String, Object>> doubleCards) {
        public Reward(long gold, long xp) {
            this(gold, xp, 0);
        }

        public Reward(long gold, long xp, long bonusXp) {
            this(gold, xp, bonusXp, List.of(), false);
        }

        public Reward(long gold, long xp, long bonusXp, List<Map<String, Object>> items, boolean firstWin) {
            this(gold, xp, bonusXp, items, firstWin, List.of());
        }

        public Reward withItems(List<Map<String, Object>> items, boolean firstWin) {
            return new Reward(gold, xp, bonusXp, List.copyOf(items), firstWin, doubleCards);
        }

        public Reward withDoubleCards(List<Map<String, Object>> cards) {
            return new Reward(gold, xp, bonusXp, items, firstWin, List.copyOf(cards));
        }

        public Map<String, Object> toMap() {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("gold", gold);
            m.put("xp", xp);
            m.put("bonus_xp", bonusXp);
            m.put("items", items);
            m.put("first_win", firstWin);
            m.put("milestones", milestonesOf(items));
            return m;
        }
    }

    // ---- 웨이브 돌파 보상 (335, MatchRewards.grant_milestones) ----

    /** 돌파 항목의 꼬리표 키: 값 = 단계 웨이브 (Long) */
    public static final String MILESTONE = "milestone";

    /** 항목 목록에 든 돌파 단계 (오름차순, 겹치면 하나). 없으면 빈 목록 */
    public static List<Long> milestonesOf(List<Map<String, Object>> items) {
        List<Long> out = new ArrayList<>();
        for (Map<String, Object> it : items) {
            if (it.get(MILESTONE) instanceof Number n && !out.contains(n.longValue())) {
                out.add(n.longValue());
            }
        }
        out.sort(null);
        return out;
    }

    /** 이 판(cleared)이 돌파 보상을 주게 되나 — 지급 전에 본다 (335 §2: 그런 판은 늘 재생) */
    public static boolean milestonePending(ProfileDoc p, MetaData d, long cleared) {
        JsonNode table = d.matchRewards().get("milestones");
        if (table == null) {
            return false;
        }
        for (JsonNode step : table) {
            long w = step.get("wave").longValue();
            if (w <= cleared && w > p.milestoneWave) {
                return true;
            }
        }
        return false;
    }

    /** wave 바로 앞 단계 (없으면 0) — 되돌림이 그 판 전 값으로 내릴 때 쓴다 (335 §2) */
    public static long milestoneBefore(MetaData d, long wave) {
        JsonNode table = d.matchRewards().get("milestones");
        long prev = 0;
        if (table != null) {
            for (JsonNode step : table) {
                long w = step.get("wave").longValue();
                if (w < wave && w > prev) {
                    prev = w;
                }
            }
        }
        return prev;
    }

    /**
     * 돌파 보상 (335 §1·§2): cleared 이하이고 아직 안 받은 단계(wave > milestoneWave)를 표 차례로 지급하고 milestoneWave를 올린다.
     * 받은 항목마다 꼬리표(milestone = 단계 웨이브)를 붙여 돌려준다. 표가 없으면 빈 목록
     */
    public static List<Map<String, Object>> milestoneItems(ProfileDoc p, MetaData d, long cleared, RandomGenerator rng) {
        JsonNode table = d.matchRewards().get("milestones");
        if (table == null || cleared <= 0) {
            return List.of();
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (JsonNode step : table) {
            long wave = step.get("wave").longValue();
            if (wave > cleared || wave <= p.milestoneWave) {
                continue;
            }
            for (JsonNode it : step.get("items")) {
                for (Map<String, Object> got : grantItem(p, d, it, rng)) {
                    Map<String, Object> m = new LinkedHashMap<>(got);
                    m.put(MILESTONE, wave);
                    out.add(m);
                }
            }
            p.milestoneWave = wave;
        }
        return out;
    }

    /** 하루 첫 판 보너스 (189 §2-1, MatchRewards.first_match_bonus): xp > 0이고 오늘 아직이면 + first_match_xp, 날을 적는다 */
    public static Reward firstMatchBonus(ProfileDoc p, MetaData d, String dayKey, Reward r) {
        if (r.xp() <= 0 || dayKey.equals(p.firstMatchDay)) {
            return new Reward(r.gold(), r.xp(), 0, r.items(), r.firstWin(), r.doubleCards());
        }
        JsonNode b = d.matchRewards().get("first_match_xp");
        long bonus = b == null ? 0 : b.longValue();
        p.firstMatchDay = dayKey;
        return new Reward(r.gold(), r.xp() + bonus, bonus, r.items(), r.firstWin(), r.doubleCards());
    }

    public static Reward computeReward(MetaData d, int outcome, long wave, long fastBossKills, int difficulty) {
        JsonNode r = d.matchRewards();
        boolean win = outcome == OUTCOME_WIN;
        long gold = r.get("gold_per_wave").longValue() * wave + (win ? r.get("win_gold").longValue() : 0)
                + r.get("fast_kill_gold").longValue() * fastBossKills;
        gold = gold * r.get("difficulty_bp").get(difficulty).longValue() / 10000;
        long xp = r.get("xp_per_wave").longValue() * wave + (win ? r.get("win_xp").longValue() : 0);
        return new Reward(gold, xp);
    }

    /** 유물 보너스 (149 §3, 151 §2, MatchRewards.boosted): 골드 × (10000 + goldBp) / 10000 (내림), 경험치는 그대로 */
    public static Reward boostReward(ProfileDoc p, MetaData d, Reward reward) {
        return new Reward(reward.gold() * (10000 + goldBp(p, d)) / 10000, reward.xp(), reward.bonusXp(), reward.items(),
                reward.firstWin(), reward.doubleCards());
    }

    public static Reward applyReward(ProfileDoc p, MetaData d, long now, Reward reward, boolean doubled) {
        long gold = reward.gold() * (doubled ? 2 : 1);
        p.gold += gold;
        addXp(p, d, now, reward.xp());
        return new Reward(gold, reward.xp(), reward.bonusXp(), reward.items(), reward.firstWin(), reward.doubleCards());
    }

    // ---- 판 보상 카드 (213, MatchRewards.card_count·pick_cards·first_win_items) ----

    /** 카드 수 (213 §2). wave = 골드와 같은 값 (포기면 깬 웨이브). 협동이면 × (1 + coop_cards_bp), 내림. 난이도 배율 없음 */
    public static long cardCount(MetaData d, int outcome, long wave, boolean coop) {
        JsonNode r = d.matchRewards();
        long n = r.path("cards_per_wave_bp").asLong(0) * wave / 10000;
        if (outcome == OUTCOME_WIN) {
            n += r.path("win_cards").asLong(0);
        }
        if (coop) {
            n = n * (10000 + r.path("coop_cards_bp").asLong(0)) / 10000;
        }
        return n;
    }

    /** 카드 n장 (213 §3): 장마다 used_unit_bp 확률로 쓴 유닛, 아니면 card_grade_bp 등급 유닛. 전설·모르는 id는 빼고, 같은 유닛은 합친다 */
    public static List<Map<String, Object>> pickCards(MetaData d, long n, List<String> used, RandomGenerator rng) {
        JsonNode r = d.matchRewards();
        List<String> pool = new ArrayList<>();
        for (String id : used) {
            MetaData.Unit u = d.unit(id);
            if (u != null && u.grade() < LEGENDARY && !pool.contains(id)) {
                pool.add(id);
            }
        }
        long usedBp = r.path("used_unit_bp").asLong(0);
        JsonNode gradeBp = r.get("card_grade_bp");
        Map<String, Long> counts = new LinkedHashMap<>();
        for (long i = 0; i < n; i++) {
            String id;
            if (!pool.isEmpty() && rng.nextInt(0, 10000) < usedBp) {
                id = pool.get(rng.nextInt(0, pool.size()));
            } else {
                List<MetaData.Unit> units = d.unitsOfGrade(rollGrade(gradeBp, rng));
                id = units.get(rng.nextInt(0, units.size())).id();
            }
            counts.merge(id, 1L, Long::sum);
        }
        List<Map<String, Object>> out = new ArrayList<>();
        counts.forEach((id, c) -> out.add(item("cards", c, id)));
        return out;
    }

    private static int rollGrade(JsonNode gradeBp, RandomGenerator rng) {
        int x = rng.nextInt(0, 10000);
        long acc = 0;
        for (int g = 0; g < gradeBp.size(); g++) {
            acc += gradeBp.get(g).longValue();
            if (x < acc) {
                return g;
            }
        }
        return gradeBp.size() - 1;
    }

    /**
     * 광고 보상 2배의 보너스 카드 (266 §1, MatchRewards.double_cards): 판 카드(pickCards 결과) 전부를 같은 유닛·같은 수로
     * (유니크 포함, 전설은 판 카드에 없다). 순서 그대로, 모르는 유닛 id는 뺀다. 난수 없음
     */
    public static List<Map<String, Object>> doubleCards(MetaData d, List<Map<String, Object>> cards) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (Map<String, Object> it : cards) {
            if (!"cards".equals(it.get("kind")) || !(it.get("unit_id") instanceof String id)) {
                continue;
            }
            MetaData.Unit u = d.unit(id);
            if (u != null && u.grade() < LEGENDARY) {
                out.add(item("cards", ((Number) it.get("amount")).longValue(), id));
            }
        }
        return out;
    }

    public static void grantCards(ProfileDoc p, List<Map<String, Object>> items) {
        for (Map<String, Object> it : items) {
            String id = (String) it.get("unit_id");
            p.cards.put(id, p.cardCount(id) + (Long) it.get("amount"));
        }
    }

    /** 하루 첫 승리 상자 (213 §4): 이긴 판이고 오늘 아직이면 first_win 표를 굴려 지급하고 날을 적는다. 아니면 빈 목록 */
    public static List<Map<String, Object>> firstWinItems(ProfileDoc p, MetaData d, boolean win, String dayKey,
            RandomGenerator rng) {
        JsonNode box = d.matchRewards().get("first_win");
        if (!win || box == null || dayKey.equals(p.firstWinDay)) {
            return List.of();
        }
        p.firstWinDay = dayKey;
        List<Map<String, Object>> out = new ArrayList<>();
        for (int i = 0; i < box.get("rolls").intValue(); i++) {
            out.addAll(grantItem(p, d, rollItem(box, rng), rng));
        }
        return out;
    }

    // ---- 출석 (217, Attendance) ----

    /** 출석 받기: 오늘 아직이면 attendance_count % 7 칸을 지급하고 날·횟수를 적는다. 이미 받았으면 null */
    public static List<Map<String, Object>> claimAttendance(ProfileDoc p, MetaData d, String dayKey, RandomGenerator rng) {
        if (dayKey.equals(p.attendanceDay)) {
            return null;
        }
        JsonNode cycle = d.attendance().get("cycle");
        long count = Math.max(0, p.attendanceCount);
        JsonNode it = cycle.get((int) (count % 7 % cycle.size()));
        p.attendanceDay = dayKey;
        p.attendanceCount = count + 1;
        return grantItem(p, d, it, rng);
    }

    // ---- 광고·상품 (13 §10, Shop) ----

    /** (유닛 초 + 오프셋)의 날짜 YYYY-MM-DD */
    public static String dayKey(long now, long offsetSec) {
        return Instant.ofEpochSecond(now + offsetSec).atOffset(ZoneOffset.UTC).toLocalDate().toString();
    }

    // ---- 일일 상점 (85 §3, 클라이언트 DailyShop과 같은 식) ----

    private static final long DAY = 86400;
    private static final long DAILY_MOD = 2147483647L;

    public static long dailyIndex(long now, long offsetSec) {
        return Math.floorDiv(now + offsetSec, DAY);
    }

    /** 날짜·칸 → 0 … n−1 */
    public static int dailyPick(long day, int slot, int n) {
        return dailyPick(day, slot, n, 0);
    }

    /** 날짜·칸·새로 고친 횟수 r → 0 … n−1 (221 §2). r = 0이면 85와 같다 */
    public static int dailyPick(long day, int slot, int n, long r) {
        long h = Math.floorMod(day * 7919 + slot * 104729L + 12345 + r * 1000003L, DAILY_MOD);
        for (int i = 0; i < 3; i++) {
            h = (h * 48271) % DAILY_MOD;
            h = h ^ (h >> 11);
        }
        return (int) (h % n);
    }

    private static JsonNode dailySlots(MetaData d) {
        JsonNode ds = d.meta().get("daily_shop");
        return ds == null ? null : ds.get("slots");
    }

    /** 그날의 칸들: {slot, cost_kind, cost, kind, count, grade?, unit_id?} */
    public static List<Map<String, Object>> dailyOffers(MetaData d, long day) {
        return dailyOffers(d, day, 0);
    }

    /** 골드 칸만 새로 고친 횟수로 바뀐다 (221 §2) */
    public static List<Map<String, Object>> dailyOffers(MetaData d, long day, long refresh) {
        List<Map<String, Object>> out = new ArrayList<>();
        JsonNode ss = dailySlots(d);
        if (ss == null) {
            return out;
        }
        for (int i = 0; i < ss.size(); i++) {
            JsonNode s = ss.get(i);
            Map<String, Object> o = new LinkedHashMap<>();
            o.put("slot", i);
            o.put("cost_kind", s.get("cost_kind").asString());
            o.put("cost", s.get("cost").longValue());
            o.put("kind", s.get("kind").asString());
            o.put("count", s.get("count").longValue());
            if (s.get("kind").asString().equals("cards")) {
                int g = s.get("grade").intValue();
                List<MetaData.Unit> pool = d.unitsOfGrade(g);
                o.put("grade", g);
                long r = s.get("cost_kind").asString().equals("gold") ? refresh : 0;
                o.put("unit_id", pool.get(dailyPick(day, i, pool.size(), r)).id());
            }
            out.add(o);
        }
        return out;
    }

    public static boolean dailyCanBuy(ProfileDoc p, MetaData d, String dayKey, int slot) {
        JsonNode ss = dailySlots(d);
        if (ss == null || slot < 0 || slot >= ss.size()
                || (p.dailyDay.equals(dayKey) && p.dailyBought.contains((long) slot))) {
            return false;
        }
        JsonNode s = ss.get(slot);
        long cost = s.get("cost").longValue();
        return switch (s.get("cost_kind").asString()) {
            case "free" -> true;
            case "gold" -> p.gold >= cost;
            case "diamonds" -> p.diamonds >= cost;
            default -> false;
        };
    }

    /** 살 수 없으면 null (아무것도 안 바뀜) */
    public static List<Map<String, Object>> dailyBuy(ProfileDoc p, MetaData d, long now, long offsetSec, int slot) {
        String key = dayKey(now, offsetSec);
        if (!dailyCanBuy(p, d, key, slot)) {
            return null;
        }
        Map<String, Object> o = dailyOffers(d, dailyIndex(now, offsetSec), dailyRefreshCount(p, key)).get(slot);
        long cost = (long) o.get("cost");
        switch ((String) o.get("cost_kind")) {
            case "gold" -> p.gold -= cost;
            case "diamonds" -> p.diamonds -= cost;
            default -> { }
        }
        dailyRollDay(p, key);
        p.dailyBought.add((long) slot);
        long count = (long) o.get("count");
        if (o.get("kind").equals("cores")) {
            p.cores += count;
            return List.of(item("cores", count, null));
        }
        String unit = (String) o.get("unit_id");
        p.cards.put(unit, p.cardCount(unit) + count);
        return List.of(item("cards", count, unit));
    }

    private static void dailyRollDay(ProfileDoc p, String key) {
        if (!p.dailyDay.equals(key)) {
            p.dailyDay = key;
            p.dailyBought = new ArrayList<>();
            p.dailyRefresh = 0;
        }
    }

    /** 오늘 새로 고친 횟수 (다른 날이면 0, 221 §2) */
    public static long dailyRefreshCount(ProfileDoc p, String dayKey) {
        return p.dailyDay.equals(dayKey) ? p.dailyRefresh : 0;
    }

    /** 새로 고침 광고 종류 (`ads.daily` 키, 221 바뀜: 광고 전용) */
    public static final String SHOP_REFRESH_AD = "shop_refresh";

    /** 하루 무료 새로 고침 수 `daily_shop.refresh.free` (앞에서부터, 광고 없음 — 221 바뀜 2). 없으면 0 */
    public static long dailyRefreshFree(MetaData d) {
        JsonNode ds = d.meta().get("daily_shop");
        JsonNode rf = ds == null ? null : ds.get("refresh");
        JsonNode n = rf == null ? null : rf.get("free");
        return n == null ? 0 : Math.max(0, n.longValue());
    }

    /** 하루 최대 새로 고침 = 무료 + 광고 `ads.daily.shop_refresh` (초기값 1 + 2) */
    public static long dailyRefreshMax(MetaData d) {
        JsonNode n = d.ads().get("daily").get(SHOP_REFRESH_AD);
        return dailyRefreshFree(d) + (n == null ? 0 : Math.max(0, n.longValue()));
    }

    /**
     * 무료 차례(횟수 < free)거나 광고를 본 뒤 (또는 광고 건너뛰기): 횟수 +1, 골드 칸 산 표시를 지운다 (무료·코어 칸은 남김).
     * 값은 없다. 오늘 최대면 false (안 바뀜). 여기서는 하루 횟수만 센다 — 광고 차례의 시청 확인(SSV 문)은 Economy가 (264 §7-4)
     */
    public static boolean dailyRefresh(ProfileDoc p, MetaData d, long now, long offsetSec) {
        String key = dayKey(now, offsetSec);
        if (dailyRefreshCount(p, key) >= dailyRefreshMax(d)) {
            return false;
        }
        dailyRollDay(p, key);
        p.dailyRefresh++;
        JsonNode ss = dailySlots(d);
        List<Long> keep = new ArrayList<>();
        for (long s : p.dailyBought) {
            if (s >= 0 && s < ss.size() && !ss.get((int) s).get("cost_kind").asString().equals("gold")) {
                keep.add(s);
            }
        }
        p.dailyBought = keep;
        return true;
    }

    private static void rollDay(ProfileDoc p, String day) {
        if (!p.adsDay.equals(day)) {
            p.adsDay = day;
            p.adCounts = new LinkedHashMap<>();
        }
    }

    public static boolean adAvailable(ProfileDoc p, MetaData d, String kind, String day) {
        JsonNode daily = d.ads().get("daily");
        if (!daily.has(kind)) {
            return false;
        }
        // 새로 고침 횟수는 일일 상점이 센다 (daily.refresh — 품목 식에 들어감, 221 바뀜)
        if (kind.equals(SHOP_REFRESH_AD)) {
            long n = dailyRefreshCount(p, day);
            return n >= dailyRefreshFree(d) && n < dailyRefreshMax(d);
        }
        long limit = daily.get(kind).longValue();
        if (limit < 0) {
            return true;
        }
        rollDay(p, day);
        return p.adCounts.getOrDefault(kind, 0L) < limit;
    }

    public static List<Map<String, Object>> grantAd(ProfileDoc p, MetaData d, String kind, String day,
            RandomGenerator rng) {
        return grantAd(p, d, kind, day, rng, 0);
    }

    /** 횟수를 올리고 보상을 준다. 거절이면 null. double_reward는 횟수만 (지급은 applyReward). now는 웨이퍼 충전 시계 */
    public static List<Map<String, Object>> grantAd(ProfileDoc p, MetaData d, String kind, String day,
            RandomGenerator rng, long now) {
        // 새로 고침은 daily_refresh로만 (화면이 본 날·횟수가 필요): ad_reward로는 거절
        if (kind.equals(SHOP_REFRESH_AD) || !adAvailable(p, d, kind, day)) {
            return null;
        }
        rollDay(p, day);
        p.adCounts.put(kind, p.adCounts.getOrDefault(kind, 0L) + 1);
        JsonNode ads = d.ads();
        switch (kind) {
            case "gold" -> {
                long n = ads.get("gold_amount").longValue();
                p.gold += n;
                return List.of(item("gold", n, null));
            }
            case "free_box" -> {
                List<Map<String, Object>> r = openBox(p, d, ads.get("free_box_id").asString(), rng, false);
                return r == null ? List.of() : r;
            }
            case "wafers" -> {
                long n = wafer(d, "ad_amount");
                waferAdd(p, d, now, n);
                return List.of(item("wafers", n, null));
            }
            default -> {
                return List.of();
            }
        }
    }

    // ---- 웨이퍼 (119 §2, 클라이언트 Wafers.gd와 같은 식) ----

    public static long wafer(MetaData d, String key) {
        return d.meta().get("wafers").get(key).longValue();
    }

    /** 이 계정의 자연 충전 상한: max + 광고 제거면 ad_free_max_bonus (215 §2-4, 클라 Wafers.max_of) */
    public static long waferMax(ProfileDoc p, MetaData d) {
        JsonNode bonus = d.meta().get("wafers").get("ad_free_max_bonus");
        return wafer(d, "max") + (p.adFree && bonus != null ? bonus.longValue() : 0);
    }

    /** 다이아 충전량: refill_amount + 광고 제거 보너스 (새 상한만큼 채운다, 215 §2-4) */
    public static long waferRefillAmount(ProfileDoc p, MetaData d) {
        return wafer(d, "refill_amount") + waferMax(p, d) - wafer(d, "max");
    }

    /** 저장 값을 지금으로 맞춘다 */
    public static void waferSync(ProfileDoc p, MetaData d, long now) {
        long max = waferMax(p, d);
        if (p.wafers < 0) {
            p.wafers = max;
            p.waferAt = now;
            return;
        }
        if (p.wafers >= max) {
            p.waferAt = now;
            return;
        }
        long regen = wafer(d, "regen_sec");
        long n = Math.max(0, (now - p.waferAt) / regen);
        p.wafers = Math.min(max, p.wafers + n);
        p.waferAt += n * regen;
        if (p.wafers >= max) {
            p.waferAt = now;
        }
    }

    /** 저장을 바꾸지 않고 지금 수 */
    public static long waferCount(ProfileDoc p, MetaData d, long now) {
        long w = p.wafers;
        long at = p.waferAt;
        waferSync(p, d, now);
        long n = p.wafers;
        p.wafers = w;
        p.waferAt = at;
        return n;
    }

    public static boolean waferSpend(ProfileDoc p, MetaData d, long now) {
        long cost = wafer(d, "cost");
        if (waferCount(p, d, now) < cost) {
            return false;
        }
        waferSync(p, d, now);
        p.wafers -= cost;
        return true;
    }

    /** 협동 판 (이미 시작됨): 모자라면 0으로 */
    public static void waferSpendClamped(ProfileDoc p, MetaData d, long now) {
        waferSync(p, d, now);
        p.wafers = Math.max(0, p.wafers - wafer(d, "cost"));
    }

    public static void waferAdd(ProfileDoc p, MetaData d, long now, long n) {
        waferSync(p, d, now);
        p.wafers = Math.min(wafer(d, "cap"), p.wafers + n);
    }

    public static boolean waferRefill(ProfileDoc p, MetaData d, long now) {
        long price = wafer(d, "refill_diamonds");
        if (p.diamonds < price) {
            return false;
        }
        p.diamonds -= price;
        waferAdd(p, d, now, waferRefillAmount(p, d));
        return true;
    }

    /** 튜토리얼 보상 (93 §4): 계정당 한 번. 이미 받았으면 null */
    public static List<Map<String, Object>> grantTutorial(ProfileDoc p, MetaData d, RandomGenerator rng) {
        if (p.tutorialRewarded) {
            return null;
        }
        p.tutorialRewarded = true;
        List<Map<String, Object>> out = new ArrayList<>();
        for (JsonNode it : d.tutorial().get("grants")) {
            out.addAll(grantItem(p, d, it, rng));
        }
        return out;
    }

    /** 복원하면 지금 게임 계정으로 옮기는 상품 — 스토어 비소모 상품 (323 §1, 215 §2-3) */
    public static final java.util.Set<String> MOVABLE_PRODUCTS = java.util.Set.of("ad_free");

    /** 옮긴 권리를 켠다 (323 §2): 다이아 등 항목은 다시 주지 않는다. 이미 가졌으면 false */
    public static boolean grantMoved(ProfileDoc p, MetaData d, String id, long now) {
        if (!id.equals("ad_free") || p.adFree) {
            return false;
        }
        waferSync(p, d, now); // 늘어난 상한으로 지금부터 회복 (215 §2-3)
        p.adFree = true;
        return true;
    }

    /** 옮겨 간 권리를 끈다 (323 §2): 옛 상한으로 지금까지 회복한 뒤 상한을 내린다 (환불 회수 246 §4와 같다). 없었으면 false */
    public static boolean dropMoved(ProfileDoc p, MetaData d, String id, long now) {
        if (!id.equals("ad_free") || !p.adFree) {
            return false;
        }
        waferSync(p, d, now);
        p.adFree = false;
        return true;
    }

    public static boolean canBuy(ProfileDoc p, MetaData d, String id, long now) {
        if (d.product(id) == null) {
            return false;
        }
        return switch (id) {
            case "ad_free" -> !p.adFree;
            case "starter_pack" -> !p.starterPackBought;
            case "pass_premium" -> !hasPremium(p, d, now);
            default -> true;
        };
    }

    public static boolean grantProduct(ProfileDoc p, MetaData d, String id, long now, RandomGenerator rng) {
        return grantProductItems(p, d, id, now, rng) != null;
    }

    /** 상품 지급, 받은 항목을 돌려준다 (결과 창, 175 리뷰 I-1). 살 수 없으면 null */
    public static List<Map<String, Object>> grantProductItems(ProfileDoc p, MetaData d, String id, long now, RandomGenerator rng) {
        if (!canBuy(p, d, id, now)) {
            return null;
        }
        switch (id) {
            case "ad_free" -> {
                waferSync(p, d, now); // 늘어난 상한으로 지금부터 회복 (215 §2-3)
                p.adFree = true;
            }
            case "starter_pack" -> p.starterPackBought = true;
            case "pass_premium" -> {
                refreshPass(p, d, now);
                p.passPremium = true;
            }
            default -> {
            }
        }
        List<Map<String, Object>> got = new ArrayList<>();
        for (JsonNode it : d.product(id).get("grants")) {
            got.addAll(grantItem(p, d, it, rng));
        }
        return got;
    }

    // ---- 판 설정 (13 §11, MatchSetup) ----

    /** 자리 하나의 판 값 */
    public record SlotMeta(long facilityBonus, long maxSpeed, Map<String, Long> unitLevels, Map<String, Long> relicLevels) {
    }

    /** relicLevels = 유물 레벨 사본 (151 §3, 판 안 효과는 Sim이 계산) */
    public static SlotMeta slotMeta(ProfileDoc p, MetaData d, long now) {
        return new SlotMeta(counterBonus(p, d), maxSpeed(p, d, now), new LinkedHashMap<>(p.unitLevels),
                new LinkedHashMap<>(p.facilityLevels));
    }
}
