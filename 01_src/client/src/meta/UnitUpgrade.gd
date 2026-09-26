class_name UnitUpgrade
extends RefCounted
## 유닛 영구 강화 (구현사항 13 §5). 커먼~유니크는 골드 + 유닛 카드, 전설은 골드 + 퀀텀 코어.


## 레벨 level → level+1 비용 {gold, cards, cores}. 최대 레벨이면 빈 딕셔너리
static func cost(meta: MetaDefs, unit: UnitDef, level: int) -> Dictionary:
	var ul := meta.unit_levels()
	if level < 1 or level >= ul["max_level"]:
		return {}
	var i := level - 1
	var gold: int = ul["upgrade_gold"][i] * ul["grade_gold_bp"][unit.grade] / 10000
	var legendary := unit.grade == SimConst.Grade.LEGENDARY
	# 카드 = 곡선 × 등급 배율, 올림 (구현사항 131 §2)
	var cards := 0 if legendary else (int(ul["upgrade_cards"][i]) * int(ul["grade_cards_bp"][unit.grade]) + 9999) / 10000
	return {
		"gold": gold,
		"cards": cards,
		"cores": ul["upgrade_cores"][i] if legendary else 0,
	}


static func can_upgrade(p: Profile, meta: MetaDefs, unit: UnitDef) -> bool:
	var c := cost(meta, unit, p.unit_level(unit.id))
	return not c.is_empty() and p.gold >= c["gold"] and p.card_count(unit.id) >= c["cards"] and p.cores >= c["cores"]


static func upgrade(p: Profile, meta: MetaDefs, unit: UnitDef) -> bool:
	if not can_upgrade(p, meta, unit):
		return false
	var c := cost(meta, unit, p.unit_level(unit.id))
	p.gold -= c["gold"]
	p.cores -= c["cores"]
	if c["cards"] > 0:
		p.cards[unit.id] = p.card_count(unit.id) - c["cards"]
	p.unit_levels[unit.id] = p.unit_level(unit.id) + 1
	return true


## 화면용 레벨 구간 목록 [{level, kind, bp, reached}]. 고유 강화 자리는 이 유닛의 실제 보너스로 바꿔 보여 준다
static func bonus_lines(meta: MetaDefs, unit: UnitDef, level: int) -> Array:
	var ul := meta.unit_levels()
	var out := []
	for m in ul["milestones"]:
		var kind: String = m[1]
		var bp: int = m[2]
		if kind == "unique1" or kind == "unique2":
			var pr: Array = ul["common_unique"]
			if ul["legendary_unique"].has(unit.id):
				pr = ul["legendary_unique"][unit.id][0 if kind == "unique1" else 1]
			kind = pr[0]
			bp = pr[1]
		out.append({"level": m[0], "kind": kind, "bp": bp, "reached": level >= m[0]})
	return out
