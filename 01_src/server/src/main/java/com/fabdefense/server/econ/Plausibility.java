package com.fabdefense.server.econ;

import java.util.List;
import java.util.Map;

/**
 * 싼 "의심" 검사 (224 §3-3). 걸리면 이유 글자, 아니면 null. 계정·짝 검사는 Economy가 한다.
 */
public final class Plausibility {
    /** 최소 틱 계산 여유: 최소 틱 × 9/10까지 받는다 */
    static final long SLACK_NUM = 9;
    static final long SLACK_DEN = 10;

    private Plausibility() {
    }

    public static String check(Claim c, MetaData d, Map<String, Object> config) {
        boolean win = c.outcome() == MetaRules.OUTCOME_WIN;
        if (win && c.wave() != d.waveCount()) { // 끝 웨이브 보스 시간 초과 패배는 된다
            return "win_wave";
        }
        long bossesBefore = d.bossWaves().stream().filter(b -> b < c.wave()).count();
        if (c.fastBossKills() > bossesBefore + (win ? 1 : 0)) {
            return "fast_boss_kills";
        }
        for (List<String> seat : c.units()) {
            for (String id : seat) {
                if (d.unit(id) == null) {
                    return "unit";
                }
            }
        }
        if (c.finalHash() == null) {
            return "final_hash";
        }
        long maxTicks = (long) c.finalTurn() * d.turnTicksPerSpeed() * maxSpeed(config);
        if (d.waveReachTicks(c.wave()) * SLACK_NUM / SLACK_DEN > maxTicks) {
            return "too_fast";
        }
        return null;
    }

    /** 판 최대 배속 = config.max_speed의 최댓값 (없으면 1) */
    static long maxSpeed(Map<String, Object> config) {
        long best = 1;
        if (config.get("max_speed") instanceof List<?> l) {
            for (Object o : l) {
                if (o instanceof Number n) {
                    best = Math.max(best, n.longValue());
                }
            }
        }
        return best;
    }
}
