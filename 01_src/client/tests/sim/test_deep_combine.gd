extends GutTest
## 구현사항 125 §2·§3: 한 번에 조합 (하위 레시피까지). 레시피 번호는 data/recipes.json 순서.
## 2 capacitor = silicon + indium + substrate, 6 cpu = transistor + ic + pcb,
## 11 psu = resistor + capacitor + diode, 12 gaming_pc = cpu + gpu + ram + psu (311)

const CAPACITOR := 2
const CPU := 6
const PSU := 11
const GAMING_PC := 12

var sim: Simulation
var p: PlayerState
var _next_tile := 0


func before_each() -> void:
	sim = TestSim.make()
	p = sim.state.players[0]
	sim.state.wave.number = 13  # 전설 조합은 13웨이브부터 (303 §2) — 잠금은 test_legendary_gate에서
	_next_tile = 0


## 내 구역 배치 칸에 차례로 놓는다
func _put(ids: Array) -> void:
	for id in ids:
		TestSim.put(sim, 0, id, sim.defs.map.zone_tiles[0][_next_tile])
		_next_tile += 1


func _give(ids: Array) -> void:
	for id in ids:
		TestSim.give(sim, 0, id)


func _deep(recipe: int) -> bool:
	return TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, recipe, 1))


func _combined() -> Dictionary:
	for e in sim.state.events:
		if e["type"] == SimConst.Ev.COMBINED:
			return e
	return {}


func _units() -> Array:
	var out := []
	for u in p.bench:
		if u != null:
			out.append(u.def.id)
	for t in p.tiles:
		out.append(p.tiles[t].def.id)
	out.sort()
	return out


func test_legendary_crafts_missing_unique() -> void:
	_give(["cpu", "gpu", "ram"])
	_put(["resistor", "capacitor", "diode"])
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)), "b=0은 지금 규칙: 재료가 다 있어야")
	assert_true(_deep(GAMING_PC))
	assert_eq(_units(), ["gaming_pc"], "재료·하위 재료 모두 쓰고 결과 하나")
	assert_eq(p.bench[0].def.id, "gaming_pc")
	assert_eq(_combined()["steps"], [PSU])
	assert_eq(_combined()["recipe"], GAMING_PC)


func test_two_levels_steps_post_order() -> void:
	_give(["cpu", "gpu", "ram"])
	_put(["resistor", "diode", "silicon", "indium", "substrate"])
	assert_true(_deep(GAMING_PC))
	assert_eq(_units(), ["gaming_pc"])
	assert_eq(_combined()["steps"], [CAPACITOR, PSU], "하위부터")


func test_owned_unit_used_before_crafting() -> void:
	_give(["transistor", "ic", "pcb"])
	_put(["silicon", "germanium", "silicon_wafer"])
	assert_true(_deep(CPU))
	assert_eq(_units(), ["cpu", "germanium", "silicon", "silicon_wafer"], "가진 트랜지스터를 쓰고 하위 재료는 남는다")
	assert_eq(_combined()["steps"], [])


func test_failed_subplan_releases_candidates() -> void:
	# transistor 하위(silicon + germanium + silicon_wafer)는 wafer가 없어 실패 → 잡았던 silicon을 ic 하위가 쓴다
	_give(["silicon", "germanium", "copper", "doping", "pcb"])
	var r := RecipeSystem.plan(p, sim.defs, sim.defs.recipes[CPU])
	assert_false(r["ok"])
	assert_eq(r["status"], [0, 2, 1])


func test_failure_leaves_state_unchanged() -> void:
	_give(["cpu", "gpu", "ram"])
	_put(["resistor", "diode", "silicon", "indium"])
	var before := _units()
	assert_false(_deep(GAMING_PC))
	assert_eq(_units(), before)
	assert_true(_combined().is_empty())


func test_bench_full_with_all_materials_placed_fails() -> void:
	_give(["gold", "gold", "gold", "gold", "gold"])
	_put(["transistor", "ic", "tungsten", "indium", "etching"])
	assert_false(_deep(CPU), "결과를 넣을 칸이 없다")


func test_intermediate_needs_no_bench_slot() -> void:
	_give(["gold", "gold", "gold", "gold", "transistor"])
	_put(["ic", "tungsten", "indium", "etching"])
	assert_true(_deep(CPU), "보관함 재료 하나가 빠지는 칸이면 충분 (중간 pcb는 보관함에 안 나온다)")
	assert_eq(_units(), ["cpu", "gold", "gold", "gold", "gold"])


func test_same_commands_same_hash() -> void:
	var hashes := []
	for k in 2:
		before_each()
		_give(["cpu", "gpu", "ram"])
		_put(["resistor", "diode", "silicon", "indium", "substrate"])
		_deep(GAMING_PC)
		hashes.append(sim.compute_hash())
	assert_eq(hashes[0], hashes[1])


## 리뷰 I2: 보관함이 가득하고 가진(배치된) 유닛을 쓰면 칸이 없을 때, 보관함 재료로 만들어 쓰는 계획으로 다시 찾는다
func test_full_bench_falls_back_to_crafting_from_bench() -> void:
	_give(["silicon", "germanium", "silicon_wafer", "gold", "gold"])
	_put(["transistor", "ic", "pcb"])
	assert_true(_deep(CPU))
	assert_eq(_units(), ["cpu", "gold", "gold", "transistor"], "배치된 트랜지스터는 남고 보관함 재료로 만든다")
	assert_eq(_combined()["steps"], [0])
