package com.fabdefense.server.econ;

import com.fabdefense.server.game.BadRequest;
import java.util.Set;
import java.util.regex.Pattern;
import tools.jackson.databind.JsonNode;

/**
 * meta 요청 하나 (37 §6). 형식이 틀리면 BadRequest (→ error BAD_REQUEST, meta_result가 아니다).
 * op마다 쓰는 필드: unit_upgrade·facility_up·box_open·ad_reward·purchase → name, unit_upgrade → flag(코어로 채우기)·n(본 코어 값, 없으면 −1, 293 §3), box_open → n, relic_draw → n(1·10, 149 §4),
 * pass_claim → n(단계)·flag(프리미엄), solo_start → n(난이도)·flag(첫 판 슬롯 tutorial), match_result → matchId·recording·flag(포기)·claim(result, 224 §3-1),
 * tutorial_reward·wafer_refill·mail_list·pass_claim_all·attendance_claim → 인자 없음 (93 §4, 119 §3, 179 §3, 189 §4-2, 217 §4), mail_claim → name(우편 id 또는 "*"), ad_reward double_reward → matchId, purchase → receipt, daily_buy → n(칸)·day(화면이 본 날짜 번호, 85·리뷰 I-1)·refresh(본 새로 고침 횟수, 선택 — 없으면 0, 221 §3), daily_refresh → day·refresh (221 §3).
 * nickname → n(형용사 adj)·day(명사 noun) — adj()·noun()으로 읽는다 (272 §3-3). nick_intro_seen → 인자 없음 (278 §4).
 * coupon → name(입력 코드 원문 code, 64자까지 — 정규화는 서버, 280 §3-5). data_get → name(판 버전 version, 329 §3-5).
 * ad_reward·daily_refresh → nonce(선택, 광고 확인 번호 16~32자리 16진수 — 264 §4-4·§7. 옛 앱은 없음 → null).
 * daily_info·daily_start → 인자 없음 (오늘의 도전 340 §5, 342 §2 — 날짜는 서버가 정한다).
 */
public record MetaOp(long id, String op, String name, int n, boolean flag, String matchId, String receipt,
        JsonNode recording, int day, int refresh, JsonNode claim, String nonce) {
    public static final Set<String> OPS = Set.of("unit_upgrade", "facility_up", "box_open", "pass_claim",
            "ad_reward", "purchase", "solo_start", "match_result", "daily_buy", "tutorial_reward",
            "wafer_refill", "relic_draw", "mail_list", "mail_claim", "pass_claim_all", "attendance_claim",
            "daily_refresh", "nickname", "nick_intro_seen", "coupon", "data_get", "daily_info", "daily_start");
    public static final int MAX_STRING = 64;
    /** 영수증은 스토어마다 길다: 애플 JWS는 인증서 3장을 실어 4~6KB (215 §6-1). purchases 표에는 짧은 거래 키만 넣는다 */
    public static final int MAX_RECEIPT = 16384;
    /** 광고 확인 번호 (264 §4-4): 클라이언트는 16바이트 난수를 16진수 32자리로 */
    static final Pattern NONCE = Pattern.compile("[0-9a-f]{16,32}");

    public static MetaOp parse(JsonNode m) throws BadRequest {
        JsonNode idNode = m.get("id");
        if (idNode == null || !idNode.isIntegralNumber() || !idNode.canConvertToLong()) {
            throw new BadRequest("id");
        }
        long id = idNode.longValue();
        String op = string(m, "op", MAX_STRING);
        if (!OPS.contains(op)) {
            throw new BadRequest("op");
        }
        return switch (op) {
            // 293 §3: cores = 모자란 전설 카드를 코어로 채운다 (선택, 없으면 false — 옛 앱)
            // 293 §3: cost = 화면이 본 채우기 코어 값 (선택, 없으면 −1 — 옛 앱·채우기 아님). 서버 값과 다르면 PRICE_CHANGED
            case "unit_upgrade" -> {
                int cost = m.has("cost") ? integer(m, "cost") : -1;
                if (m.has("cost") && cost < 0) {
                    throw new BadRequest("cost");
                }
                yield of(id, op, string(m, "unit", MAX_STRING), cost, m.has("cores") && bool(m, "cores"), null, null, null);
            }
            case "facility_up" -> of(id, op, string(m, "facility", MAX_STRING), 0, false, null, null, null);
            case "box_open" -> {
                int n = integer(m, "n");
                if (n != 1 && n != 10) {
                    throw new BadRequest("n");
                }
                yield of(id, op, string(m, "box", MAX_STRING), n, false, null, null, null);
            }
            case "relic_draw" -> {
                int n = integer(m, "n");
                if (n != 1 && n != 10) {
                    throw new BadRequest("n");
                }
                yield of(id, op, null, n, false, null, null, null);
            }
            case "pass_claim" -> of(id, op, null, integer(m, "tier"), bool(m, "premium"), null, null, null);
            case "ad_reward" -> {
                String kind = string(m, "kind", MAX_STRING);
                String matchId = kind.equals("double_reward") ? string(m, "match_id", MAX_STRING) : null;
                yield new MetaOp(id, op, kind, 0, false, matchId, null, null, 0, 0, null, nonce(m));
            }
            case "purchase" -> of(id, op, string(m, "product", MAX_STRING), 0, false, null,
                    string(m, "receipt", MAX_RECEIPT), null);
            case "solo_start" -> {
                int d = integer(m, "difficulty");
                if (d != 0 && d != 1) {
                    throw new BadRequest("difficulty");
                }
                // 91 §3: 첫 판 슬롯 (선택, 없으면 false)
                boolean tutorial = m.has("tutorial") && bool(m, "tutorial");
                yield of(id, op, null, d, tutorial, null, null, null);
            }
            case "tutorial_reward", "wafer_refill", "mail_list", "pass_claim_all", "attendance_claim", "nick_intro_seen",
                    "daily_info", "daily_start" -> of(id, op, null, 0, false, null, null, null);
            case "mail_claim" -> of(id, op, string(m, "mail", MAX_STRING), 0, false, null, null, null);
            case "coupon" -> of(id, op, string(m, "code", MAX_STRING), 0, false, null, null, null);
            // 329 §3-5: 받을 판 버전 p<숫자>-<숫자>
            case "data_get" -> {
                String v = string(m, "version", MAX_STRING);
                if (!DataSets.VERSION.matcher(v).matches()) {
                    throw new BadRequest("version");
                }
                yield of(id, op, v, 0, false, null, null, null);
            }
            case "daily_buy" -> new MetaOp(id, op, null, integer(m, "slot"), false, null, null, null,
                    integer(m, "day"), m.has("refresh") ? integer(m, "refresh") : 0, null, null);
            case "daily_refresh" -> new MetaOp(id, op, null, 0, false, null, null, null, integer(m, "day"),
                    integer(m, "refresh"), null, nonce(m));
            case "nickname" -> {
                int adj = integer(m, "adj");
                int noun = integer(m, "noun");
                if (adj < 0) {
                    throw new BadRequest("adj");
                }
                if (noun < 0) {
                    throw new BadRequest("noun");
                }
                yield new MetaOp(id, op, null, adj, false, null, null, null, noun, 0, null, null);
            }
            default -> {
                JsonNode rec = m.get("recording");
                if (rec == null || !rec.isObject()) {
                    throw new BadRequest("recording");
                }
                // 224 §3-1: 기기가 계산한 결과(청구). 없으면 null (옛 형식 → 보류), 형식은 Claim.parse가 본다
                JsonNode claim = m.get("result");
                yield new MetaOp(id, op, null, 0, bool(m, "forfeit"), string(m, "match_id", MAX_STRING), null, rec, 0, 0,
                        claim, null);
            }
        };
    }

    /** nickname: 형용사 인덱스 */
    public int adj() {
        return n;
    }

    /** nickname: 명사 인덱스 */
    public int noun() {
        return day;
    }

    private static MetaOp of(long id, String op, String name, int n, boolean flag, String matchId, String receipt,
            JsonNode recording) {
        return new MetaOp(id, op, name, n, flag, matchId, receipt, recording, 0, 0, null, null);
    }

    /** 선택 필드 nonce: 없으면 null, 있는데 형식이 틀리면 BadRequest */
    private static String nonce(JsonNode m) throws BadRequest {
        JsonNode v = m.get("nonce");
        if (v == null || v.isNull()) {
            return null;
        }
        if (!v.isString() || !NONCE.matcher(v.asString()).matches()) {
            throw new BadRequest("nonce");
        }
        return v.asString();
    }

    private static String string(JsonNode m, String key, int max) throws BadRequest {
        JsonNode v = m.get(key);
        if (v == null || !v.isString() || v.asString().isEmpty() || v.asString().length() > max) {
            throw new BadRequest(key);
        }
        return v.asString();
    }

    private static int integer(JsonNode m, String key) throws BadRequest {
        JsonNode v = m.get(key);
        if (v == null || !v.isIntegralNumber() || !v.canConvertToInt()) {
            throw new BadRequest(key);
        }
        return v.intValue();
    }

    private static boolean bool(JsonNode m, String key) throws BadRequest {
        JsonNode v = m.get(key);
        if (v == null || !v.isBoolean()) {
            throw new BadRequest(key);
        }
        return v.booleanValue();
    }
}
