class_name RecipeBookModel
extends RefCounted
## 레시피북 한 줄: 재료 표시와 조합 가능 여부 (구현사항 09 §8, 127 §3).
## 재료 state는 RecipeSystem.plan (2 = 하위 재료로 만들 수 있음 — 눌러서 쌓인 창에서 조합),
## 조합은 재료가 모두 있을 때만 (RecipeSystem.combine b = 0과 같은 규칙).
## 전설 레시피는 rules.legendary_combine_wave 전이면 잠김 (구현사항 303 §7) — 재료 표시는 그대로, 버튼만 막힘.


static func rows(state: MatchState, defs: Defs, zone: int, result_grade: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in defs.recipes:
		if defs.unit_by_id[r.result].grade == result_grade:
			out.append(row(state.players[zone], defs, r, state.wave.number))
	return out


## materials[j] = {id, state: 0 없음·1 가짐·2 만들 수 있음, owned: state == 1}
## wave = 지금 웨이브 번호 (state.wave.number). locked = 아직 못 여는 전설 레시피, unlock_wave = 열리는 웨이브
## (잠글 일 없는 레시피는 0). wave가 −1이면 잠금을 보지 않는다 (판 밖에서 재료만 볼 때)
static func row(p: PlayerState, defs: Defs, recipe: RecipeDef, wave: int = -1) -> Dictionary:
	var status: Array[int] = RecipeSystem.plan(p, defs, recipe)["status"]
	var materials: Array[Dictionary] = []
	for j in recipe.ingredients.size():
		materials.append({"id": recipe.ingredients[j], "state": status[j], "owned": status[j] == 1})
	var unlock := RecipeSystem.unlock_wave(defs, recipe)
	var locked := wave >= 0 and wave < unlock
	var used := RecipeSystem.find_ingredients(p, recipe)
	var freed := 0
	for u in used:
		if u.tile < 0:
			freed += 1
	return {
		"recipe_index": recipe.index,
		"result": recipe.result,
		"materials": materials,
		"can_combine": not locked and not used.is_empty() and p.empty_bench_count() + freed > 0,
		"locked": locked,
		"unlock_wave": unlock,
	}
