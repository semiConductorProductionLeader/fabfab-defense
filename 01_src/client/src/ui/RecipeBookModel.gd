class_name RecipeBookModel
extends RefCounted
## 레시피북 한 줄: 재료 표시와 조합 가능 여부 (구현사항 09 §8, 127 §3).
## 재료 state는 RecipeSystem.plan (2 = 하위 재료로 만들 수 있음 — 눌러서 쌓인 창에서 조합),
## 조합은 재료가 모두 있을 때만 (RecipeSystem.combine b = 0과 같은 규칙).


static func rows(state: MatchState, defs: Defs, zone: int, result_grade: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in defs.recipes:
		if defs.unit_by_id[r.result].grade == result_grade:
			out.append(row(state.players[zone], defs, r))
	return out


## materials[j] = {id, state: 0 없음·1 가짐·2 만들 수 있음, owned: state == 1}
static func row(p: PlayerState, defs: Defs, recipe: RecipeDef) -> Dictionary:
	var status: Array[int] = RecipeSystem.plan(p, defs, recipe)["status"]
	var materials: Array[Dictionary] = []
	for j in recipe.ingredients.size():
		materials.append({"id": recipe.ingredients[j], "state": status[j], "owned": status[j] == 1})
	var used := RecipeSystem.find_ingredients(p, recipe)
	var freed := 0
	for u in used:
		if u.tile < 0:
			freed += 1
	return {
		"recipe_index": recipe.index,
		"result": recipe.result,
		"materials": materials,
		"can_combine": not used.is_empty() and p.empty_bench_count() + freed > 0,
	}
