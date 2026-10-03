package com.fabdefense.server.game;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 한 플레이어의 판 값 (구현사항 25 §4 meta, relicLevels는 151 §3).
 * nickname = [형용사, 명사, 번호] 또는 null (272 §3-2) — config에는 넣지 않고 matched·rejoined의 names로만 간다.
 */
public record Meta(int facilityBonus, int maxSpeed, Map<String, Integer> unitMetaLevels, Map<String, Integer> relicLevels,
        List<Long> nickname) {
    public Meta(int facilityBonus, int maxSpeed, Map<String, Integer> unitMetaLevels, Map<String, Integer> relicLevels) {
        this(facilityBonus, maxSpeed, unitMetaLevels, relicLevels, null);
    }

    /** matched·rejoined names 한 칸: {a, n, num} 또는 null */
    public Map<String, Object> nicknameMap() {
        if (nickname == null || nickname.size() != 3) {
            return null;
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("a", nickname.get(0));
        m.put("n", nickname.get(1));
        m.put("num", nickname.get(2));
        return m;
    }
}
