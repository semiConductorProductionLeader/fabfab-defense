package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/**
 * 환불 회수·되돌림의 프로필 계산 (구현사항 246 §4·§5). 저장·잠금은 Economy가 한다.
 * 재화는 0 아래로도 뺀다 (약관 246 §1): 음수 잔액은 그 재화 쓰기를 막는다 (§4-2).
 */
public final class RefundRules {
    private RefundRules() {
    }

    /**
     * 회수: 프로필을 바꾸고 실제로 뺀 것(detail)을 돌려준다.
     * items = 결제 때 저장한 지급 항목(JSON 배열), 없으면(옛 줄) 상품 정의의 고정 값만.
     * atSec = 결제한 때, nowSec = 지금 (유닉스 초)
     */
    public static Map<String, Object> revoke(ProfileDoc p, MetaData d, String product, JsonNode items, long atSec,
            long nowSec) {
        List<Map<String, Object>> take = new ArrayList<>();
        List<Object> skipped = new ArrayList<>();
        if (items != null && items.isArray()) {
            for (JsonNode it : items) {
                take.add(itemMap(it));
            }
        } else {
            JsonNode def = d.product(product);
            if (def != null) {
                for (JsonNode g : def.get("grants")) {
                    fixed(g, take, skipped);
                }
            }
        }
        Map<String, Object> detail = new LinkedHashMap<>();
        switch (product) {
            case "ad_free" -> {
                if (p.adFree) {
                    MetaRules.waferSync(p, d, nowSec); // 옛 상한으로 지금까지 회복한 뒤 상한을 내린다 (가진 것은 그대로)
                    p.adFree = false;
                    detail.put("ad_free", true);
                }
            }
            case "pass_premium" -> {
                MetaRules.refreshPass(p, d, nowSec);
                long season = MetaRules.seasonIndex(d, atSec);
                detail.put("season", season);
                List<Long> tiers = null;
                if (season != p.passSeason) {
                    detail.put("season_over", true); // 지난 시즌: 프리미엄 끄기는 없음 (246 §4-3)
                    // 289 §6: 그 시즌에 받은 프리미엄 단계 기록이 있으면 같은 값을 뺀다
                    for (ProfileDoc.PremiumSeason h : p.premiumHistory) {
                        if (h.season() == season) {
                            tiers = h.tiers();
                        }
                    }
                    if (tiers == null) {
                        detail.put("no_history", true);
                    }
                } else if (p.passPremium) {
                    p.passPremium = false;
                    detail.put("pass_premium", true);
                    tiers = List.copyOf(p.claimedPremium);
                }
                if (tiers != null) {
                    for (long t : tiers) {
                        value(MetaRules.passReward(d, t, true), d, take, skipped);
                    }
                }
            }
            default -> {
            }
        }
        List<Map<String, Object>> taken = new ArrayList<>();
        for (Map<String, Object> it : take) {
            if (apply(p, it, -1)) {
                taken.add(it);
            } else {
                skipped.add(it);
            }
        }
        detail.put("items", taken);
        if (!skipped.isEmpty()) {
            detail.put("skipped", skipped);
        }
        return detail;
    }

    /** 되돌림: 회수 때의 detail을 보고 다시 더한다 */
    public static void restore(ProfileDoc p, MetaData d, JsonNode detail, long nowSec) {
        if (detail == null || !detail.isObject()) {
            return;
        }
        for (JsonNode it : detail.path("items")) {
            apply(p, itemMap(it), 1);
        }
        if (detail.path("ad_free").asBoolean(false) && !p.adFree) {
            MetaRules.waferSync(p, d, nowSec);
            p.adFree = true;
        }
        if (detail.path("pass_premium").asBoolean(false)) {
            MetaRules.refreshPass(p, d, nowSec);
            if (detail.path("season").asLong(-2) == p.passSeason) {
                p.passPremium = true;
            }
        }
    }

    /** 정의 항목에서 고정 값 재화(골드·다이아·코어, 최솟값)만. 묶음은 안까지, 나머지(카드·상자·감정표현)는 skipped */
    private static void fixed(JsonNode g, List<Map<String, Object>> take, List<Object> skipped) {
        String kind = g.path("kind").asString("");
        switch (kind) {
            case "gold", "diamonds", "cores" -> {
                Map<String, Object> m = new LinkedHashMap<>();
                m.put("kind", kind);
                m.put("amount", g.path("min").asLong(0));
                take.add(m);
            }
            case "bundle" -> {
                for (JsonNode sub : g.path("items")) {
                    fixed(sub, take, skipped);
                }
            }
            default -> skipped.add(kind);
        }
    }

    /**
     * 패스 프리미엄 단계 회수 (289 §6): 고정 재화는 그대로, 카드·상자·이모트는 다이아어치(185 §5 화면 계산과 같음 —
     * pass.value_diamonds 카드 등급별, 상자 price_diamonds, 이모트는 겹칠 때 주는 다이아)를 다이아로. 묶음은 안까지
     */
    private static void value(JsonNode g, MetaData d, List<Map<String, Object>> take, List<Object> skipped) {
        String kind = g.path("kind").asString("");
        long dia;
        switch (kind) {
            case "gold", "diamonds", "cores" -> {
                fixed(g, take, skipped);
                return;
            }
            case "bundle" -> {
                for (JsonNode sub : g.path("items")) {
                    value(sub, d, take, skipped);
                }
                return;
            }
            case "cards" -> {
                JsonNode byGrade = d.pass().path("value_diamonds").path("cards_by_grade");
                dia = g.path("count").asLong(0) * byGrade.path(g.path("grade").asInt(0)).asLong(0);
            }
            case "box" -> {
                JsonNode box = d.box(g.path("id").asString(""));
                dia = box == null ? 0 : box.path("price_diamonds").asLong(0);
            }
            case "emote" -> dia = g.path("dup").path("min").asLong(0);
            default -> {
                skipped.add(kind);
                return;
            }
        }
        if (dia <= 0) {
            skipped.add(kind);
            return;
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("kind", "diamonds");
        m.put("amount", dia);
        m.put("for", kind);
        take.add(m);
    }

    private static Map<String, Object> itemMap(JsonNode it) {
        Map<String, Object> m = new LinkedHashMap<>();
        for (Map.Entry<String, JsonNode> e : it.properties()) {
            JsonNode v = e.getValue();
            m.put(e.getKey(), v.isNumber() ? (Object) v.longValue() : v.isString() ? v.asString() : v.toString());
        }
        return m;
    }

    /** sign −1 = 빼기, +1 = 더하기. 모르는 종류면 false */
    private static boolean apply(ProfileDoc p, Map<String, Object> it, int sign) {
        Object a = it.get("amount");
        long n = a instanceof Number num ? num.longValue() * sign : 0;
        String kind = String.valueOf(it.get("kind"));
        switch (kind) {
            case "gold" -> p.gold += n;
            case "diamonds" -> p.diamonds += n;
            case "cores" -> p.cores += n;
            case "relic_shards" -> {
                if (!(it.get("facility_id") instanceof String id)) {
                    return false;
                }
                p.facilityShards.put(id, p.shardCount(id) + n);
            }
            case "cards" -> {
                if (!(it.get("unit_id") instanceof String id)) {
                    return false;
                }
                p.cards.put(id, p.cardCount(id) + n);
            }
            default -> {
                return false;
            }
        }
        return true;
    }
}
