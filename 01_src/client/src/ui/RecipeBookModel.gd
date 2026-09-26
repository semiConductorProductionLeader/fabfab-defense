class_name RecipeBookModel
extends RefCounted
## 레시피북 한 줄: 재료 표시와 조합 가능 여부 (구현사항 09 §8, 125 §4).
## 계산은 RecipeSystem.plan 그대로 (한 번에 조합: 모자란 재료는 하위 레시피로 만든다).


static func rows(state: MatchState, defs: Defs, zone: int, result_grade: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in defs.recipes:
		if defs.unit_by_id[r.result].grade == result_grade:
			out.append(row(state.players[zone], defs, r))
	return out


## materials[j] = {id, state: 0 없음·1 가짐·2 만들어 씀, owned: state == 1}. deep = 하위 조합이 들어감
static func row(p: PlayerState, defs: Defs, recipe: RecipeDef) -> Dictionary:
	var pl := RecipeSystem.plan(p, defs, recipe)
	var status: Array[int] = pl["status"]
	var materials: Array[Dictionary] = []
	for j in recipe.ingredients.size():
		materials.append({"id": recipe.ingredients[j], "state": status[j], "owned": status[j] == 1})
	var freed := 0
	for u: UnitState in pl["used"]:
		if u.tile < 0:
			freed += 1
	return {
		"recipe_index": recipe.index,
		"result": recipe.result,
		"materials": materials,
		"deep": pl["ok"] and not (pl["steps"] as Array).is_empty(),
		"can_combine": pl["ok"] and p.empty_bench_count() + freed > 0,
	}
