class_name UnitUpgrade
extends RefCounted
## 유닛 영구 강화 (구현사항 13 §5). 모든 등급이 골드 + 그 유닛 카드 (전설 카드는 294).
## 전설만 모자란 카드를 퀀텀 코어로 채울 수 있다 (293 §2 "코어로 채우기"): 모자란 장 s → 코어 ceil(s × 코어 값 / 카드 수).
## 코어 값 = upgrade_cores[L−1] (그 레벨을 코어만으로 올리는 값) — 8레벨까지는 싸고 그 뒤로 가파르다.


## 레벨 level → level+1 비용 {gold, cards, cores}. 최대 레벨이면 빈 딕셔너리. cores는 늘 0 (코어는 채우기로만 — fill_cost)
static func cost(meta: MetaDefs, unit: UnitDef, level: int) -> Dictionary:
	var ul := meta.unit_levels()
	if level < 1 or level >= ul["max_level"]:
		return {}
	var i := level - 1
	var gold: int = ul["upgrade_gold"][i] * ul["grade_gold_bp"][unit.grade] / 10000
	# 카드 = 곡선 × 등급 배율, 올림 (구현사항 131 §2, 전설은 293 §2)
	var cards := (int(ul["upgrade_cards"][i]) * int(ul["grade_cards_bp"][unit.grade]) + 9999) / 10000
	return {"gold": gold, "cards": cards, "cores": 0}


## 전설 레벨 level을 코어만으로 올리는 값 (293 §2). 전설이 아니거나 최대 레벨이면 0
static func core_price(meta: MetaDefs, unit: UnitDef, level: int) -> int:
	var ul := meta.unit_levels()
	if unit.grade != SimConst.Grade.LEGENDARY or level < 1 or level >= ul["max_level"]:
		return 0
	return int(ul["upgrade_cores"][level - 1])


## 코어로 채워 올릴 때의 비용 {gold, cards(가진 카드에서 쓰는 장), cores(모자란 장을 채우는 코어)} (293 §2).
## 전설이 아니거나 최대 레벨이면 빈 딕셔너리. 카드가 넉넉하면 cores 0 (= 그냥 강화)
static func fill_cost(p: Profile, meta: MetaDefs, unit: UnitDef) -> Dictionary:
	var lv := p.unit_level(unit.id)
	var c := cost(meta, unit, lv)
	if c.is_empty() or unit.grade != SimConst.Grade.LEGENDARY:
		return {}
	var need: int = c["cards"]
	var use := clampi(p.card_count(unit.id), 0, need)
	var short := need - use
	# 올림: 정수 (s × k + C − 1) / C — 서버 MetaRules.fillCost와 같다
	var cores := (short * core_price(meta, unit, lv) + need - 1) / maxi(1, need) if short > 0 else 0
	return {"gold": c["gold"], "cards": use, "cores": cores}


## fill = true면 전설의 모자란 카드를 코어로 채운다 (293 §2)
static func can_upgrade(p: Profile, meta: MetaDefs, unit: UnitDef, fill: bool = false) -> bool:
	var c := _pay(p, meta, unit, fill)
	return not c.is_empty() and not lacks(p.gold, c["gold"]) and not lacks(p.card_count(unit.id), c["cards"]) \
			and not lacks(p.cores, c["cores"])


## 실제로 낼 것: 채우기면 fill_cost, 아니면 cost
static func _pay(p: Profile, meta: MetaDefs, unit: UnitDef, fill: bool) -> Dictionary:
	if fill and unit.grade == SimConst.Grade.LEGENDARY:
		return fill_cost(p, meta, unit)
	return cost(meta, unit, p.unit_level(unit.id))


## 필요 > 0 이고 가진 것 < 필요. 비용 0인 재화는 음수여도 막지 않는다 (서버 MetaRules.lacks, 246 §4-2)
static func lacks(have: int, need: int) -> bool:
	return need > 0 and have < need


static func upgrade(p: Profile, meta: MetaDefs, unit: UnitDef, fill: bool = false) -> bool:
	if not can_upgrade(p, meta, unit, fill):
		return false
	var c := _pay(p, meta, unit, fill)
	p.gold -= c["gold"]
	p.cores -= c["cores"]
	if c["cards"] > 0:
		p.cards[unit.id] = p.card_count(unit.id) - c["cards"]
	p.unit_levels[unit.id] = p.unit_level(unit.id) + 1
	return true


## 화면용 레벨 구간 목록 [{level, kind, bp, reached}]. 고유 강화 자리는 이 유닛 등급의 실제 보너스로 바꿔 보여 준다.
## 스킬 해금 자리(143 §4)는 kind "skill"에 그 레벨의 해금 스킬 id(skill_id)를 더한다
static func bonus_lines(meta: MetaDefs, unit: UnitDef, level: int) -> Array:
	var ul := meta.unit_levels()
	var out := []
	for m in ul["milestones"]:
		var kind: String = m[1]
		var bp: int = m[2]
		if kind == "unique1" or kind == "unique2":
			var slots: Array = ul["legendary_unique"] if unit.grade == SimConst.Grade.LEGENDARY else ul["common_unique"]
			var pr: Array = slots[0 if kind == "unique1" else 1]
			kind = pr[0]
			bp = pr[1]
		var line := {"level": m[0], "kind": kind, "bp": bp, "reached": level >= m[0]}
		if kind == "skill":
			for i in range(unit.skills.size(), unit.all_skills.size()):
				if unit.skill_levels[i] == m[0]:
					line["skill_id"] = unit.all_skills[i].id
		out.append(line)
	return out
