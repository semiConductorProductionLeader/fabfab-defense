extends GutTest
## 구현사항 09 §8 레시피북 재료 표시

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make(7, true)


func test_rows_filter_by_result_grade() -> void:
	for g in [2, 3, 4]:
		var rows := RecipeBookModel.rows(sim.state, sim.defs, 0, g)
		assert_eq(rows.size(), 6, "등급 %d" % g)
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


## 125 §4: 만들어 씀(2)·한 번에(deep)가 RecipeSystem.plan·combine과 같다
func test_deep_row_marks_crafted_material() -> void:
	var zt: Array = sim.defs.map.zone_tiles[0]
	for id in ["cpu", "gpu", "ram"]:
		TestSim.give(sim, 0, id)
	for i in 3:
		TestSim.put(sim, 0, ["capacitor", "diode", "pcb"][i], zt[i])
	var row := _row_for("gaming_pc")
	assert_eq(row["materials"].map(func(m: Dictionary) -> int: return m["state"]), [1, 1, 1, 2])
	assert_true(row["deep"])
	assert_true(row["can_combine"])
	assert_true(RecipeSystem.combine(sim.state, sim.defs, sim.state.players[0], row["recipe_index"], true))


func test_direct_row_is_not_deep() -> void:
	for id in ["silicon", "germanium", "silicon_wafer"]:
		TestSim.give(sim, 0, id)
	var row := _row_for("transistor")
	assert_false(row["deep"])
	assert_true(row["can_combine"])


func test_missing_subtree_cannot_combine() -> void:
	for id in ["cpu", "gpu", "ram", "diode"]:
		TestSim.give(sim, 0, id)
	var row := _row_for("gaming_pc")
	assert_eq(row["materials"][3]["state"], 0)
	assert_false(row["can_combine"])


## 리뷰 I1: 쓸 배치 유닛 수 (하위 재료 포함)를 미리 보여 준다
func test_row_counts_placed_units_used() -> void:
	var zt: Array = sim.defs.map.zone_tiles[0]
	for id in ["cpu", "gpu", "ram"]:
		TestSim.give(sim, 0, id)
	for i in 5:
		TestSim.put(sim, 0, ["diode", "pcb", "silicon", "indium", "substrate"][i], zt[i])
	assert_eq(_row_for("gaming_pc")["placed_used"], 5)
	assert_eq(_row_for("transistor")["placed_used"], 0, "못 만들면 0")


func test_row_uses_bench_fallback_when_full() -> void:
	var zt: Array = sim.defs.map.zone_tiles[0]
	for id in ["silicon", "germanium", "silicon_wafer", "gold", "gold"]:
		TestSim.give(sim, 0, id)
	for i in 3:
		TestSim.put(sim, 0, ["transistor", "ic", "pcb"][i], zt[i])
	var row := _row_for("cpu")
	assert_true(row["can_combine"])
	assert_eq(row["placed_used"], 2)
