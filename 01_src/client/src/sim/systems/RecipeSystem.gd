class_name RecipeSystem
extends RefCounted
## 레시피 조합. 재료는 보관함(칸 순서) → 배치 유닛(타일 번호 순서)에서 찾는다.
## 결과는 보관함으로. 재료를 뺀 뒤에도 보관함 빈칸이 없으면 실패 (요구사항 01 §7-1).


## 레시피 재료로 쓸 유닛 목록. 부족하면 빈 배열.
static func find_ingredients(p: PlayerState, recipe: RecipeDef) -> Array[UnitState]:
	var candidates: Array[UnitState] = []
	for u in p.bench:
		if u != null:
			candidates.append(u)
	var keys := p.tiles.keys()
	keys.sort()
	for k in keys:
		candidates.append(p.tiles[k])
	var used: Array[UnitState] = []
	for ing in recipe.ingredients:
		var found: UnitState = null
		for u in candidates:
			if u.def.id == ing and not used.has(u):
				found = u
				break
		if found == null:
			return []
		used.append(found)
	return used


static func combine(state: MatchState, defs: Defs, p: PlayerState, recipe_idx: int) -> bool:
	if recipe_idx < 0 or recipe_idx >= defs.recipes.size():
		return false
	var recipe := defs.recipes[recipe_idx]
	var used := find_ingredients(p, recipe)
	if used.is_empty():
		return false
	var freed := 0
	for u in used:
		if u.tile < 0:
			freed += 1
	if p.empty_bench_count() + freed == 0:
		return false
	var consumed: Array[int] = []
	for u in used:
		consumed.append(u.id)
		if u.tile >= 0:
			p.tiles.erase(u.tile)
		else:
			p.bench[p.bench.find(u)] = null
	var result := state.new_unit(defs.unit_by_id[recipe.result], p.id)
	var slot := p.first_empty_bench()
	p.bench[slot] = result
	state.emit(SimConst.Ev.COMBINED, {
		"player": p.id, "recipe": recipe_idx, "unit_id": result.id,
		"def_id": result.def.id, "bench": slot, "consumed": consumed,
	})
	return true
