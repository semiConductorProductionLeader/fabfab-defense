extends GutTest

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func test_place_into_own_zone() -> void:
	var u := TestSim.give(sim, 0, "silicon", 2)
	var t := TestSim.tile(sim, 1, 1)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 2, t)))
	assert_eq(sim.state.players[0].tiles[t], u)
	assert_eq(u.tile, t)
	assert_null(sim.state.players[0].bench[2])


func test_place_rejected_outside_own_zone() -> void:
	TestSim.give(sim, 0, "silicon", 0)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 0, TestSim.tile(sim, 1, 5))), "상대 구역")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 0, TestSim.tile(sim, 0, 0))), "경로 칸")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 0, 999)), "맵 밖")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, -1, TestSim.tile(sim, 1, 1))), "음수 보관함 칸")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 5, TestSim.tile(sim, 1, 1))), "보관함 범위 밖")


func test_place_rejected_on_occupied_tile_or_empty_bench() -> void:
	var t := TestSim.tile(sim, 1, 1)
	TestSim.put(sim, 0, "gold", t)
	TestSim.give(sim, 0, "silicon", 0)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 0, t)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLACE, 0, 0, 1, TestSim.tile(sim, 2, 1))))


func test_move_to_empty_tile() -> void:
	var a := TestSim.tile(sim, 1, 1)
	var b := TestSim.tile(sim, 6, 3)
	var u := TestSim.put(sim, 0, "gold", a)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.MOVE, 0, 0, a, b)))
	assert_false(sim.state.players[0].tiles.has(a))
	assert_eq(sim.state.players[0].tiles[b], u)
	assert_eq(u.tile, b)


func test_move_swaps_with_occupied_tile() -> void:
	var a := TestSim.tile(sim, 1, 1)
	var b := TestSim.tile(sim, 2, 1)
	var ua := TestSim.put(sim, 0, "gold", a)
	var ub := TestSim.put(sim, 0, "copper", b)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.MOVE, 0, 0, a, b)))
	assert_eq(sim.state.players[0].tiles[a], ub)
	assert_eq(sim.state.players[0].tiles[b], ua)
	assert_eq(ua.tile, b)
	assert_eq(ub.tile, a)


func test_move_rejected_outside_zone_or_same_tile() -> void:
	var a := TestSim.tile(sim, 1, 1)
	TestSim.put(sim, 0, "gold", a)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.MOVE, 0, 0, a, TestSim.tile(sim, 1, 5))))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.MOVE, 0, 0, a, a)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.MOVE, 0, 0, TestSim.tile(sim, 2, 1), a)), "빈 칸에서 출발")


func test_unplace_returns_to_first_empty_bench() -> void:
	var t := TestSim.tile(sim, 1, 1)
	var u := TestSim.put(sim, 0, "gold", t)
	TestSim.give(sim, 0, "silicon", 0)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.UNPLACE, 0, 0, t)))
	assert_eq(sim.state.players[0].bench[1], u)
	assert_eq(u.tile, -1)


func test_unplace_rejected_when_bench_full() -> void:
	var t := TestSim.tile(sim, 1, 1)
	TestSim.put(sim, 0, "gold", t)
	for i in 5:
		TestSim.give(sim, 0, "silicon")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.UNPLACE, 0, 0, t)))


func test_sell_from_tile_and_bench() -> void:
	var p := sim.state.players[0]
	var t := TestSim.tile(sim, 1, 1)
	TestSim.put(sim, 0, "gold", t)
	TestSim.give(sim, 0, "silicon_wafer", 3)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SELL, 0, 0, t)))
	assert_eq(p.coins, 25 + 8)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SELL, 0, 0, Cmd.bench_location(3))))
	assert_eq(p.coins, 25 + 8 + 18)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SELL, 0, 0, Cmd.bench_location(3))))


func test_unplace_resets_unit_combat_state() -> void:
	var t := TestSim.tile(sim, 2, 2)
	var u := TestSim.put(sim, 0, "cpu", t)
	u.cooldown = 5
	u.atk_count = 3
	u.periodic_acc[0] = 7
	u.buff_ticks = 9
	u.buff_spd_bp = 15000
	u.hack_ticks = 4
	u.hack_bp = 5000
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.UNPLACE, 0, 0, t)))
	assert_eq([u.cooldown, u.atk_count, u.periodic_acc[0], u.buff_ticks, u.buff_spd_bp, u.hack_ticks, u.hack_bp], [0, 0, 0, 0, 10000, 0, 10000])


func test_move_keeps_combat_state() -> void:
	var t := TestSim.tile(sim, 2, 2)
	var u := TestSim.put(sim, 0, "cpu", t)
	u.cooldown = 5
	u.buff_ticks = 9
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.MOVE, 0, 0, t, TestSim.tile(sim, 3, 2))))
	assert_eq([u.cooldown, u.buff_ticks], [5, 9])
