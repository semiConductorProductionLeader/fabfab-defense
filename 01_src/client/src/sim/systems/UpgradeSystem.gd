class_name UpgradeSystem
extends RefCounted
## 칩으로 등급별 강화 (요구사항 01 §7-2). 단계당 데미지 +grade_upgrade_bp.


static func upgrade(state: MatchState, defs: Defs, p: PlayerState, grade: int) -> bool:
	if grade < 0 or grade >= p.grade_levels.size():
		return false
	var lv := p.grade_levels[grade]
	if lv >= defs.rules.grade_upgrade_max:
		return false
	var c: int = defs.rules.grade_upgrade_chip_costs[grade][lv]
	if p.chips < c:
		return false
	p.chips -= c
	p.grade_levels[grade] = lv + 1
	state.emit(SimConst.Ev.GRADE_UPGRADED, {"player": p.id, "grade": grade, "level": lv + 1})
	return true
