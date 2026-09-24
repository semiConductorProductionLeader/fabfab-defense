extends GutTest

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func test_cmd_layout() -> void:
	assert_eq(Cmd.make(Cmd.PLACE, 1, 0, 2, 9), PackedInt32Array([Cmd.PLACE, 1, 0, 2, 9]))
	assert_eq(Cmd.bench_location(0), -1)
	assert_eq(Cmd.bench_location(4), -5)


func test_spin_costs_and_count() -> void:
	var p := sim.state.players[0]
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(p.coins, 20)
	assert_eq(p.pending_slot.size(), 3)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 1)))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(p.coins, 12)  # 5 + 1×3 = 8
	assert_eq(p.spin_count, 2)


func test_spin_rejected_without_coins() -> void:
	sim.state.players[0].coins = 4
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(sim.state.players[0].coins, 4)


func test_spin_rejected_when_bench_full() -> void:
	for i in 5:
		TestSim.give(sim, 0, "silicon")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(sim.state.players[0].coins, 25)


func test_spin_rejected_while_result_pending() -> void:
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))


func test_pick_puts_unit_in_bench_and_others_become_chips() -> void:
	var p := sim.state.players[0]
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	var reels := p.pending_slot.duplicate()
	var expected_chips := 0
	for i in [0, 2]:
		expected_chips += sim.defs.rules.chip_drop[sim.defs.unit_by_id[reels[i]].grade]
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 1)))
	assert_eq(p.bench[0].def.id, reels[1])
	assert_eq(p.chips, expected_chips)
	assert_true(p.pending_slot.is_empty())


func test_pick_invalid_index_or_nothing_pending() -> void:
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 0)))
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 3)))


func test_cannot_command_zone_you_do_not_control() -> void:
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 1, 0)))
	assert_eq(sim.state.players[0].coins, 25)


func test_slot_grade_odds_close_to_75_25() -> void:
	var rng := DetRng.new(2024, 9)
	var commons := 0
	for i in 4000:
		var id := SlotSystem._roll(sim.defs, rng)
		if sim.defs.unit_by_id[id].grade == SimConst.Grade.COMMON:
			commons += 1
	assert_between(commons, 2850, 3150)


func test_each_player_has_own_slot_stream() -> void:
	sim.state.players[1].controlled_by = 1
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	var other := TestSim.make()
	TestSim.apply(other, Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	assert_eq(sim.state.players[1].pending_slot, other.state.players[1].pending_slot, "P1 슬롯이 P2 결과에 영향을 주면 안 된다")

func test_pick_waits_when_bench_filled_after_spin() -> void:
	var p := sim.state.players[0]
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	for i in 5:
		TestSim.give(sim, 0, "gold")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 0)), "보관함이 차면 고를 수 없다")
	assert_eq(p.pending_slot.size(), 3, "결과는 사라지지 않는다")
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SELL, 0, 0, Cmd.bench_location(2))))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 0)))
	assert_not_null(p.bench[2])
