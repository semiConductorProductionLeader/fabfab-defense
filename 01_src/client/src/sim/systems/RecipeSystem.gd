class_name RecipeSystem
extends RefCounted
## 레시피 조합. 재료는 보관함(칸 순서) → 배치 유닛(타일 번호 순서)에서 찾는다.
## 결과는 보관함으로. 재료를 뺀 뒤에도 보관함 빈칸이 없으면 실패 (요구사항 01 §7-1).


## 레시피 재료로 쓸 유닛 목록. 부족하면 빈 배열.
static func find_ingredients(p: PlayerState, recipe: RecipeDef) -> Array[UnitState]:
	var candidates := _candidates(p)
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


## 재료 후보: 보관함(칸 순) → 배치 유닛(타일 번호 순)
static func _candidates(p: PlayerState) -> Array[UnitState]:
	var out: Array[UnitState] = []
	for u in p.bench:
		if u != null:
			out.append(u)
	var keys := p.tiles.keys()
	keys.sort()
	for k in keys:
		out.append(p.tiles[k])
	return out


## 한 번에 조합 계획 (구현사항 125 §2). 모자란 재료는 그 유닛의 레시피로 재귀해서 만든다.
## {ok, used: 쓸 유닛, steps: 하위 레시피 번호(하위부터), status: 최상위 재료마다 0 없음·1 가짐·2 만들어 씀}
## prefer_bench = 배치된 유닛보다 보관함 재료로 만들기를 먼저 (칸이 없을 때 다시 찾기, 리뷰 I2)
static func plan(p: PlayerState, defs: Defs, recipe: RecipeDef, prefer_bench: bool = false) -> Dictionary:
	var cands := _candidates(p)
	var used: Array[UnitState] = []
	var steps: Array[int] = []
	var status: Array[int] = []
	var ok := true
	for ing in recipe.ingredients:
		var st := _need(defs, cands, ing, used, steps, prefer_bench)
		status.append(st)
		if st == 0:
			ok = false
	return {"ok": ok, "used": used, "steps": steps, "status": status}


## id 하나를 구한다: 가진 것(1) → 레시피로 만들기(2) → 없음(0). 실패하면 used·steps를 되돌린다
static func _need(defs: Defs, cands: Array[UnitState], id: String, used: Array[UnitState], steps: Array[int], prefer_bench: bool = false) -> int:
	if _take(cands, id, used, prefer_bench):
		return 1
	var sub := _recipe_for(defs, id)
	if sub != null:
		var n_used := used.size()
		var n_steps := steps.size()
		var ok := true
		for ing in sub.ingredients:
			if _need(defs, cands, ing, used, steps, prefer_bench) == 0:
				ok = false
				break
		if ok:
			steps.append(sub.index)
			return 2
		used.resize(n_used)
		steps.resize(n_steps)
	if prefer_bench and _take(cands, id, used, false):
		return 1
	return 0


## 안 쓴 후보 중 id를 하나 잡는다. bench_only = 보관함 유닛만
static func _take(cands: Array[UnitState], id: String, used: Array[UnitState], bench_only: bool) -> bool:
	for u in cands:
		if u.def.id == id and not used.has(u) and (not bench_only or u.tile < 0):
			used.append(u)
			return true
	return false


## 한 번에 조합에 쓸 계획: 먼저 가진 것 우선, 결과 칸이 없으면 보관함 재료로 만들기 우선으로 다시 (리뷰 I2).
## plan 결과에 room(결과 넣을 칸 있음), placed(쓸 배치 유닛 수)를 더한다
static func choose(p: PlayerState, defs: Defs, recipe: RecipeDef) -> Dictionary:
	var pl := _with_room(p, plan(p, defs, recipe))
	if pl["ok"] and not pl["room"]:
		var alt := _with_room(p, plan(p, defs, recipe, true))
		if alt["ok"] and alt["room"]:
			return alt
	return pl


static func _with_room(p: PlayerState, pl: Dictionary) -> Dictionary:
	var freed := 0
	var placed := 0
	for u: UnitState in pl["used"]:
		if u.tile < 0:
			freed += 1
		else:
			placed += 1
	pl["room"] = p.empty_bench_count() + freed > 0
	pl["placed"] = placed
	return pl


static func _recipe_for(defs: Defs, id: String) -> RecipeDef:
	for r in defs.recipes:
		if r.result == id:
			return r
	return null


## 이 레시피를 열 웨이브 (구현사항 303 §2): 결과가 전설이면 rules.legendary_combine_wave, 아니면 0 (늘 열림)
static func unlock_wave(defs: Defs, recipe: RecipeDef) -> int:
	if defs.unit_by_id[recipe.result].grade != SimConst.Grade.LEGENDARY:
		return 0
	return defs.rules.legendary_combine_wave


## 아직 잠긴 레시피인가 — 지금 웨이브 번호가 unlock_wave보다 작으면 (13웨이브가 시작되면 열림, 303 §2)
static func is_locked(state: MatchState, defs: Defs, recipe: RecipeDef) -> bool:
	return state.wave.number < unlock_wave(defs, recipe)


## deep = 한 번에 조합 (COMBINE b = 1, 125 §3). 아니면 재료가 모두 있어야 한다.
## 잠긴 레시피(전설, 303 §2)는 아무것도 바꾸지 않고 COMBINE_LOCKED 이벤트만 낸다 (해시에 안 듦)
static func combine(state: MatchState, defs: Defs, p: PlayerState, recipe_idx: int, deep: bool = false) -> bool:
	if recipe_idx < 0 or recipe_idx >= defs.recipes.size():
		return false
	var recipe := defs.recipes[recipe_idx]
	if is_locked(state, defs, recipe):
		state.emit(SimConst.Ev.COMBINE_LOCKED, {"player": p.id, "recipe": recipe_idx, "wave": unlock_wave(defs, recipe)})
		return false
	var used: Array[UnitState] = []
	var steps: Array[int] = []
	if deep:
		var pl := choose(p, defs, recipe)
		if not pl["ok"]:
			return false
		used = pl["used"]
		steps = pl["steps"]
	else:
		used = find_ingredients(p, recipe)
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
		"def_id": result.def.id, "bench": slot, "consumed": consumed, "steps": steps,
	})
	return true
