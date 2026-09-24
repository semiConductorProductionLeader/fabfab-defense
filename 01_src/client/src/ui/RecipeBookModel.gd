class_name RecipeBookModel
extends RefCounted
## 레시피북 한 줄: 재료 보유 표시와 조합 가능 여부 (구현사항 09 §8).
## 재료 찾기는 RecipeSystem.find_ingredients와 같은 순서(보관함 칸 순 → 배치 칸 번호 순)다.


static func rows(state: MatchState, defs: Defs, zone: int, result_grade: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in defs.recipes:
		if defs.unit_by_id[r.result].grade == result_grade:
			out.append(row(state.players[zone], r))
	return out


static func row(p: PlayerState, recipe: RecipeDef) -> Dictionary:
	var candidates: Array[UnitState] = []
	for u in p.bench:
		if u != null:
			candidates.append(u)
	var keys := p.tiles.keys()
	keys.sort()
	for k in keys:
		candidates.append(p.tiles[k])
	var used: Array[UnitState] = []
	var materials: Array[Dictionary] = []
	var all_owned := true
	var freed := 0
	for ing in recipe.ingredients:
		var found: UnitState = null
		for u in candidates:
			if u.def.id == ing and not used.has(u):
				found = u
				break
		if found != null:
			used.append(found)
			if found.tile < 0:
				freed += 1
		else:
			all_owned = false
		materials.append({"id": ing, "owned": found != null})
	return {
		"recipe_index": recipe.index,
		"result": recipe.result,
		"materials": materials,
		"can_combine": all_owned and p.empty_bench_count() + freed > 0,
	}
