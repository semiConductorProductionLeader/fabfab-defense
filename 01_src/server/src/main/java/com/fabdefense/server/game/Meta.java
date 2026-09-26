package com.fabdefense.server.game;

import java.util.Map;

/** 한 플레이어의 판 값 (구현사항 25 §4 meta, relicLevels는 151 §3). */
public record Meta(int facilityBonus, int maxSpeed, Map<String, Integer> unitMetaLevels, Map<String, Integer> relicLevels) {
}
