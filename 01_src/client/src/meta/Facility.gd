class_name Facility
extends RefCounted
## 유물 (구현사항 13 §6, 149 — 코드 이름은 설비). 레벨 0 = 미보유, 0 → 1이 획득. 비용은 그 유물의 조각 + 골드.


## 레벨 level → level+1 비용 {shards, gold}. 없는 유물·최대 레벨이면 빈 딕셔너리
static func cost(meta: MetaDefs, id: String, level: int) -> Dictionary:
	var f := meta.facility(id)
	if f.is_empty() or level < 0 or level >= f["max_level"]:
		return {}
	return {"shards": f["shards_base"] + f["shards_step"] * level, "gold": f["gold_base"] + f["gold_step"] * level}


static func level_up(p: Profile, meta: MetaDefs, id: String) -> bool:
	var c := cost(meta, id, p.facility_level(id))
	if c.is_empty() or p.shard_count(id) < c["shards"] or p.gold < c["gold"]:
		return false
	p.facility_shards[id] = p.shard_count(id) - c["shards"]
	p.gold -= c["gold"]
	p.facility_levels[id] = p.facility_level(id) + 1
	return true


## 공동 카운터 한도 보너스 = 유물마다 레벨 × counter_per_level
static func counter_bonus(p: Profile, meta: MetaDefs) -> int:
	return _sum(p, meta, "counter_per_level")


## 판 보상 골드 보너스 bp (149 §3)
static func gold_bp(p: Profile, meta: MetaDefs) -> int:
	return _sum(p, meta, "gold_bp_per_level")


## 판 보상 패스 경험치 보너스 bp (149 §3)
static func xp_bp(p: Profile, meta: MetaDefs) -> int:
	return _sum(p, meta, "xp_bp_per_level")


static func _sum(p: Profile, meta: MetaDefs, field: String) -> int:
	var total := 0
	for f in meta.raw["facilities"]:
		total += mini(p.facility_level(f["id"]), f["max_level"]) * f.get(field, 0)
	return total
