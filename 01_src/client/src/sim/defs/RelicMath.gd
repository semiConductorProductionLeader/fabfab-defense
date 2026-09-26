class_name RelicMath
extends RefCounted
## 유물 효과 값 (구현사항 151 §2). 메타(Facility)와 Sim이 같은 식을 쓴다.
## facilities = meta.json의 facilities 배열, levels = {facility_id: level}

const EFFECTS := ["counter", "boss_time_ms", "dmg_bp", "boss_dmg_bp", "slow_bp", "bench", "reward_gold_bp"]


## 레벨 L(0~max로 자름)의 값 = ceil(L / every) × per_level
static func value(f: Dictionary, level: int) -> int:
	var lv := clampi(level, 0, int(f["max_level"]))
	var every := int(f.get("every", 1))
	return (lv + every - 1) / every * int(f["per_level"])


## 같은 효과 유물 값의 합
static func total(facilities: Array, levels: Dictionary, effect: String) -> int:
	var sum := 0
	for f in facilities:
		if f["effect"] == effect:
			sum += value(f, int(levels.get(f["id"], 0)))
	return sum
