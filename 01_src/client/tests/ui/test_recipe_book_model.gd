extends GutTest
## 구현사항 09 §8 레시피북 재료 표시

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make(7, true)


func test_rows_filter_by_result_grade() -> void:
	for g in [2, 3, 4]:
		var rows := RecipeBookModel.rows(sim.state, sim.defs, 0, g)
		assert_eq(rows.size(), [6, 6, 6, 8, 9][g], "등급 %d" % g)  # 309, 345
		for r in rows:
			assert_eq(sim.defs.unit_by_id[r["result"]].grade, g)


func test_rows_match_recipe_system() -> void:
	# transistor = silicon + germanium + silicon_wafer
	TestSim.give(sim, 0, "silicon", 0)
	TestSim.put(sim, 0, "germanium", sim.defs.map.zone_tiles[0][0])
	var row := _row_for("transistor")
	assert_eq(row["materials"].map(func(m: Dictionary) -> bool: return m["owned"]), [true, true, false])
	assert_false(row["can_combine"])
	TestSim.give(sim, 0, "silicon_wafer", 1)
	row = _row_for("transistor")
	assert_true(row["can_combine"])
	var recipe: RecipeDef = sim.defs.recipes[row["recipe_index"]]
	assert_false(RecipeSystem.find_ingredients(sim.state.players[0], recipe).is_empty())


func test_other_zone_units_not_counted() -> void:
	TestSim.give(sim, 1, "silicon", 0)
	var row := _row_for("transistor")
	assert_false(row["materials"][0]["owned"])


func test_full_bench_without_bench_material_cannot_combine() -> void:
	var p := sim.state.players[0]
	var zt: Array = sim.defs.map.zone_tiles[0]
	TestSim.put(sim, 0, "silicon", zt[0])
	TestSim.put(sim, 0, "germanium", zt[1])
	TestSim.put(sim, 0, "silicon_wafer", zt[2])
	for i in p.bench.size():
		TestSim.give(sim, 0, "gold", i)
	assert_false(_row_for("transistor")["can_combine"], "결과 넣을 칸 없음")


func test_duplicate_materials_need_two_units() -> void:
	var r := RecipeDef.new()
	r.index = 0
	r.ingredients = ["silicon", "silicon", "copper"]
	r.result = "transistor"
	TestSim.give(sim, 0, "silicon", 0)
	var row := RecipeBookModel.row(sim.state.players[0], sim.defs, r)
	assert_eq(row["materials"].map(func(m: Dictionary) -> bool: return m["owned"]), [true, false, false])


func _row_for(result: String) -> Dictionary:
	for r in RecipeBookModel.rows(sim.state, sim.defs, 0, sim.defs.unit_by_id[result].grade):
		if r["result"] == result:
			return r
	return {}


## 127 §3: 재료 state는 plan (2 = 하위 재료로 만들 수 있음), can_combine은 직접 조합 규칙
func test_craftable_material_marked_but_row_needs_all_materials() -> void:
	var zt: Array = sim.defs.map.zone_tiles[0]
	for id in ["cpu", "gpu", "ram"]:
		TestSim.give(sim, 0, id)
	for i in 3:
		TestSim.put(sim, 0, ["resistor", "capacitor", "diode"][i], zt[i])
	var row := _row_for("gaming_pc")
	assert_eq(row["materials"].map(func(m: Dictionary) -> int: return m["state"]), [1, 1, 1, 2])
	assert_false(row["can_combine"], "PSU를 먼저 조합해야 한다")
	assert_true(_row_for("psu")["can_combine"])


func test_missing_subtree_state_zero() -> void:
	for id in ["cpu", "gpu", "ram", "diode"]:
		TestSim.give(sim, 0, id)
	var row := _row_for("gaming_pc")
	assert_eq(row["materials"][3]["state"], 0)
	assert_false(row["can_combine"])


## 303 §4: 전설 레시피는 13웨이브 전 locked, 재료가 다 있어도 can_combine 거짓
func test_legendary_row_locked_before_wave13() -> void:
	for id in ["cpu", "gpu", "ram", "psu"]:
		TestSim.give(sim, 0, id)
	sim.state.wave.number = 12
	var row := _row_for("gaming_pc")
	assert_true(row["locked"])
	assert_eq(row["unlock_wave"], 13)
	assert_false(row["can_combine"])
	assert_eq(row["materials"].map(func(m: Dictionary) -> int: return m["state"]), [1, 1, 1, 1], "재료 표시는 그대로")
	sim.state.wave.number = 13
	row = _row_for("gaming_pc")
	assert_false(row["locked"])
	assert_true(row["can_combine"])
	assert_false(_row_for("cpu")["locked"], "유니크는 잠기지 않음")
