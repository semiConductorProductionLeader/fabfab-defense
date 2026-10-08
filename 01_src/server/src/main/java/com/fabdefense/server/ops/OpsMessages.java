package com.fabdefense.server.ops;

import com.fabdefense.server.econ.MetaData;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/** 슬랙에 보내는 글 (구현사항 315 §4). 순수 함수 — 입력이 같으면 글이 같다 (테스트가 글자를 그대로 본다) */
public final class OpsMessages {
    /** 알림을 보내지 않는 결제 환경 (289 §5의 샌드박스 + 개발 가짜). 요약에서는 "테스트"로 센다 */
    public static final List<String> TEST_ENVS = List.of("sandbox", "google_test", "fake");
    /** 환경 꼬리를 붙이지 않는 보통 결제 */
    private static final List<String> PLAIN_ENVS = List.of("production", "google");

    private OpsMessages() {
    }

    public static boolean testEnv(String env) {
        return env != null && TEST_ENVS.contains(env);
    }

    /** 계정 id 앞 4자 + … (채널에 전체 id를 남기지 않는다) */
    public static String shortId(String account) {
        if (account == null || account.isEmpty()) {
            return "?";
        }
        return account.length() > 4 ? account.substring(0, 4) + "…" : account;
    }

    /** 거래 키 앞머리 → 스토어 이름 */
    public static String storeName(String txKey) {
        if (txKey == null) {
            return "?";
        }
        int i = txKey.indexOf(':');
        String prefix = i < 0 ? txKey : txKey.substring(0, i);
        return switch (prefix) {
            case "apple" -> "애플";
            case "google" -> "구글";
            case "fake" -> "가짜";
            default -> prefix.isEmpty() ? "?" : prefix;
        };
    }

    /** meta.json products의 기준가 "$4.99 / ₩5,900". 상품이나 값이 없으면 null */
    public static String listPrice(MetaData data, String product) {
        JsonNode p = data == null ? null : data.product(product);
        if (p == null) {
            return null;
        }
        long usd = p.path("price_usd_cents").asLong(-1);
        long krw = p.path("price_krw").asLong(-1);
        if (usd < 0 && krw < 0) {
            return null;
        }
        return money(usd, krw);
    }

    /** 결제 (315 §4-1): "💳 결제 diamonds_m (구글) $4.99 / ₩5,900 · 계정 Ab3k…" */
    public static String purchase(String account, String product, String env, String txKey, MetaData data) {
        StringBuilder b = new StringBuilder("💳 결제 ").append(product).append(" (").append(storeName(txKey)).append(")");
        String price = listPrice(data, product);
        if (price != null) {
            b.append(' ').append(price);
        }
        b.append(" · 계정 ").append(shortId(account));
        if (env != null && !PLAIN_ENVS.contains(env)) {
            b.append(" · ").append(env);
        }
        return b.toString();
    }

    /** 환불 회수·되돌림 (315 §4-2) */
    public static String refund(String account, String product, String reason, String txKey, boolean deleted,
            boolean restored) {
        StringBuilder b = new StringBuilder();
        if (restored) {
            b.append("🔁 환불 되돌림 ").append(product).append(" (").append(storeName(txKey)).append(")");
        } else {
            b.append("↩️ 환불 회수 ").append(product).append(" (").append(storeName(txKey));
            if (reason != null && !reason.isEmpty()) {
                b.append(", ").append(reason);
            }
            b.append(")");
        }
        b.append(deleted ? " · 지운 계정" : " · 계정 " + shortId(account));
        return b.toString();
    }

    /** 아침 요약 숫자 (315 §4-3). starts = match_start k → 수, byProduct = 상품 → 수 (많은 순) */
    public record DigestReport(LocalDate day, long newAccounts, long active, long deleted, Map<String, Long> starts,
            long finishedCoop, long winsCoop, long finishedSolo, long winsSolo, long purchases, long usdCents, long krw,
            Map<String, Long> byProduct, long refunds, long testPurchases, long adRewards, boolean adsOff,
            long reviewPrompts, String node, long uptimeMs, String db) {
    }

    public static String digest(DigestReport r) {
        StringBuilder b = new StringBuilder();
        b.append("☀️ 아침 요약 ").append(r.day()).append(" (").append(weekday(r.day())).append(") KST\n");
        b.append("계정: 새 ").append(r.newAccounts()).append(" · 활성 ").append(r.active()).append(" · 삭제 ")
                .append(r.deleted()).append('\n');
        long coopStarts = r.starts().getOrDefault("random", 0L) + r.starts().getOrDefault("friend", 0L);
        long soloStarts = r.starts().getOrDefault("solo", 0L);
        long tutorialStarts = r.starts().getOrDefault("tutorial", 0L);
        long allStarts = r.starts().values().stream().mapToLong(Long::longValue).sum();
        b.append("판: 시작 ").append(allStarts).append(" (협동 ").append(coopStarts).append(" · 혼자 ").append(soloStarts);
        if (tutorialStarts > 0) {
            b.append(" · 튜토리얼 ").append(tutorialStarts);
        }
        b.append(") · 끝 ").append(r.finishedCoop() + r.finishedSolo()).append(" — 협동 ")
                .append(finished(r.finishedCoop(), r.winsCoop())).append(" · 혼자 ")
                .append(finished(r.finishedSolo(), r.winsSolo())).append('\n');
        b.append("결제: ").append(r.purchases()).append("건");
        if (r.purchases() > 0) {
            b.append(' ').append(money(r.usdCents(), r.krw()));
            if (!r.byProduct().isEmpty()) {
                b.append(" (");
                boolean first = true;
                for (Map.Entry<String, Long> e : r.byProduct().entrySet()) {
                    if (!first) {
                        b.append(", ");
                    }
                    first = false;
                    b.append(e.getKey()).append(' ').append(e.getValue());
                }
                b.append(')');
            }
        }
        b.append(" · 환불 회수 ").append(r.refunds()).append(" · 테스트 ").append(r.testPurchases()).append('\n');
        b.append("광고: 보상 ").append(r.adsOff() ? "- (off)" : Long.toString(r.adRewards())).append(" · 평가 요청 ")
                .append(r.reviewPrompts()).append('\n');
        b.append("서버: ").append(r.node()).append(" · 가동 ").append(uptime(r.uptimeMs())).append(" · ").append(r.db());
        return b.toString();
    }

    /** "50 (승 20, 40%)" — 끝 0이면 "0 (-)" */
    static String finished(long finished, long wins) {
        if (finished <= 0) {
            return "0 (-)";
        }
        long pct = Math.round(wins * 100.0 / finished);
        return finished + " (승 " + wins + ", " + pct + "%)";
    }

    /** "$14.97 / ₩17,700" — 한쪽이 없으면(음수) 그쪽을 뺀다 */
    static String money(long usdCents, long krw) {
        StringBuilder b = new StringBuilder();
        if (usdCents >= 0) {
            b.append('$').append(usdCents / 100).append('.').append(String.format("%02d", usdCents % 100));
        }
        if (krw >= 0) {
            if (b.length() > 0) {
                b.append(" / ");
            }
            b.append('₩').append(String.format("%,d", krw));
        }
        return b.toString();
    }

    static String uptime(long ms) {
        long min = ms / 60_000;
        if (min < 60) {
            return min + "분";
        }
        long hours = min / 60;
        if (hours < 24) {
            return hours + "시간 " + (min % 60) + "분";
        }
        return (hours / 24) + "일 " + (hours % 24) + "시간";
    }

    static String weekday(LocalDate d) {
        DayOfWeek w = d.getDayOfWeek();
        return switch (w) {
            case MONDAY -> "월";
            case TUESDAY -> "화";
            case WEDNESDAY -> "수";
            case THURSDAY -> "목";
            case FRIDAY -> "금";
            case SATURDAY -> "토";
            case SUNDAY -> "일";
        };
    }
}
