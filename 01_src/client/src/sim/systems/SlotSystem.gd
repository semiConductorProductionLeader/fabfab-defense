class_name SlotSystem
extends RefCounted
## 슬롯: 돌리기(3개 결과) → 고르기(1개 보관함, 2개 칩). 요구사항 01 §6.


## 첫 판 슬롯 (구현사항 91)
const TUTORIAL_SPINS := 3
const TUTORIAL_RECIPE := "transistor"


static func cost(defs: Defs, p: PlayerState) -> int:
	return defs.rules.slot_cost_base + p.spin_count * defs.rules.slot_cost_step


static func spin(state: MatchState, defs: Defs, p: PlayerState) -> bool:
	if not p.pending_slot.is_empty():
		return false
	if p.first_empty_bench() < 0:
		return false
	var c := cost(defs, p)
	if p.coins < c:
		return false
	p.coins -= c
	p.spin_count += 1
	var missing := _tutorial_missing(state, defs, p)
	for i in 3:
		p.pending_slot.append(missing[i % missing.size()] if not missing.is_empty() else _roll(defs, p.slot_rng))
	state.emit(SimConst.Ev.SLOT_RESULT, {"player": p.id, "units": p.pending_slot.duplicate()})
	return true


## 튜토리얼 슬롯 (구현사항 91 §2·93 §2, 플레이어 0만): 처음 3번은 트랜지스터 재료 중 아직 없는 것 (재료 순서). 해당 없으면 []
static func _tutorial_missing(state: MatchState, defs: Defs, p: PlayerState) -> Array:
	if not state.tutorial or p.id != 0 or p.spin_count > TUTORIAL_SPINS:
		return []
	var owned: Array[String] = []
	for u in p.bench:
		if u != null:
			owned.append(u.def.id)
	for t in p.tiles:
		owned.append((p.tiles[t] as UnitState).def.id)
	for r in defs.recipes:
		if r.result == TUTORIAL_RECIPE:
			var missing := []
			for ing in r.ingredients:
				var i := owned.find(ing)
				if i >= 0:
					owned.remove_at(i)
				else:
					missing.append(ing)
			return missing
	return []


static func _roll(defs: Defs, rng: DetRng) -> String:
	var grade := SimConst.Grade.UNCOMMON
	if rng.next_int(SimConst.BP) < defs.rules.slot_grade_bp[0]:
		grade = SimConst.Grade.COMMON
	var pool: Array = defs.units_by_grade[grade]
	var picked: UnitDef = pool[rng.next_int(pool.size())]
	return picked.id


static func pick(state: MatchState, defs: Defs, p: PlayerState, idx: int) -> bool:
	if idx < 0 or idx >= p.pending_slot.size():
		return false
	var slot := p.first_empty_bench()
	if slot < 0:
		return false
	for i in p.pending_slot.size():
		if i != idx:
			var other: UnitDef = defs.unit_by_id[p.pending_slot[i]]
			p.chips += defs.rules.chip_drop[other.grade]
	var u := state.new_unit(defs.unit_by_id[p.pending_slot[idx]], p.id)
	p.bench[slot] = u
	p.pending_slot.clear()
	state.emit(SimConst.Ev.SLOT_PICKED, {"player": p.id, "unit_id": u.id, "def_id": u.def.id, "bench": slot})
	return true
