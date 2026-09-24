extends GutTest
## 레시피 0 = silicon + germanium + silicon_wafer → transistor

var sim: Simulation
var p: PlayerState


func before_each() -> void:
	sim = TestSim.make()
	p = sim.state.players[0]


func test_combine_from_bench() -> void:
	TestSim.give(sim, 0, "silicon")
	TestSim.give(sim, 0, "germanium")
	TestSim.give(sim, 0, "silicon_wafer")
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 0)))
	assert_eq(p.bench[0].def.id, "transistor")
	assert_eq(p.empty_bench_count(), 4)


func test_combine_uses_placed_units_too() -> void:
	TestSim.give(sim, 0, "silicon")
	TestSim.put(sim, 0, "germanium", TestSim.tile(sim, 1, 1))
	TestSim.put(sim, 0, "silicon_wafer", TestSim.tile(sim, 2, 1))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 0)))
	assert_true(p.tiles.is_empty())
	assert_eq(p.bench[0].def.id, "transistor")


func test_combine_prefers_bench_over_tiles() -> void:
	var on_tile := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 1, 1))
	TestSim.give(sim, 0, "silicon")
	TestSim.give(sim, 0, "germanium")
	TestSim.give(sim, 0, "silicon_wafer")
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 0)))
	assert_eq(p.tiles.get(TestSim.tile(sim, 1, 1)), on_tile, "배치된 실리콘은 남는다")


func test_combine_rejected_when_missing_ingredient() -> void:
	TestSim.give(sim, 0, "silicon")
	TestSim.give(sim, 0, "germanium")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 0)))
	assert_eq(p.empty_bench_count(), 3)


func test_combine_rejected_when_bench_stays_full() -> void:
	for i in 5:
		TestSim.give(sim, 0, "gold")
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 1, 1))
	TestSim.put(sim, 0, "germanium", TestSim.tile(sim, 2, 1))
	TestSim.put(sim, 0, "silicon_wafer", TestSim.tile(sim, 3, 1))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 0)))
	assert_eq(p.tiles.size(), 3)


func test_combine_ok_when_bench_full_but_ingredient_on_bench() -> void:
	for i in 4:
		TestSim.give(sim, 0, "gold")
	TestSim.give(sim, 0, "silicon")
	TestSim.put(sim, 0, "germanium", TestSim.tile(sim, 2, 1))
	TestSim.put(sim, 0, "silicon_wafer", TestSim.tile(sim, 3, 1))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 0)))
	assert_eq(p.bench[4].def.id, "transistor")


func test_combine_invalid_recipe_index() -> void:
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, 18)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, -1)))


func test_upgrade_grade_spends_chips() -> void:
	p.chips = 20
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.UPGRADE_GRADE, 0, 0, SimConst.Grade.COMMON)))
	assert_eq(p.grade_levels[SimConst.Grade.COMMON], 1)
	assert_eq(p.chips, 12)  # 커먼 0→1 비용 8
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.UPGRADE_GRADE, 0, 0, SimConst.Grade.COMMON)), "1→2 비용 12 = 칩 12")
	assert_eq(p.chips, 0)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.UPGRADE_GRADE, 0, 0, SimConst.Grade.COMMON)), "2→3 비용 18 > 칩 0")
	assert_eq(p.grade_levels[SimConst.Grade.COMMON], 2)


func test_upgrade_grade_max_level() -> void:
	p.chips = 10000
	for i in 5:
		assert_true(TestSim.apply(sim, Cmd.make(Cmd.UPGRADE_GRADE, 0, 0, SimConst.Grade.RARE)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.UPGRADE_GRADE, 0, 0, SimConst.Grade.RARE)))
	assert_eq(p.grade_levels[SimConst.Grade.RARE], 5)
	assert_eq(p.chips, 10000 - (20 + 30 + 44 + 60 + 80))
