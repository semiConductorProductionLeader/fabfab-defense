class_name Facility
extends RefCounted
## 설비 (구현사항 13 §6). 레벨 0 = 미보유, 0 → 1이 획득.


## 레벨 level → level+1 비용 {parts, gold}. 없는 설비·최대 레벨이면 빈 딕셔너리
static func cost(meta: MetaDefs, id: String, level: int) -> Dictionary:
	var f := meta.facility(id)
	if f.is_empty() or level < 0 or level >= f["max_level"]:
		return {}
	return {"parts": f["parts_base"] + f["parts_step"] * level, "gold": f["gold_base"] + f["gold_step"] * level}


static func level_up(p: Profile, meta: MetaDefs, id: String) -> bool:
	var c := cost(meta, id, p.facility_level(id))
	if c.is_empty() or p.parts < c["parts"] or p.gold < c["gold"]:
		return false
	p.parts -= c["parts"]
	p.gold -= c["gold"]
	p.facility_levels[id] = p.facility_level(id) + 1
	return true


## 공동 카운터 한도 보너스 = 설비마다 레벨 × counter_per_level
static func counter_bonus(p: Profile, meta: MetaDefs) -> int:
	var total := 0
	for f in meta.raw["facilities"]:
		total += mini(p.facility_level(f["id"]), f["max_level"]) * f.get("counter_per_level", 0)
	return total
