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
	assert_eq(p.coins, 14)  # 첫 슬롯 11 (303 §4, 전 10)
	assert_eq(p.pending_slot.size(), 3)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 1)))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(p.coins, 1)  # 협동 11 + (1×20)/8 = 13 (303 §4, 전 294 §9 12)
	assert_eq(p.spin_count, 2)


func test_spin_rejected_without_coins() -> void:
	sim.state.players[0].coins = 9
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(sim.state.players[0].coins, 9)


func test_spin_rejected_when_bench_full() -> void:
	for i in 5:
		TestSim.give(sim, 0, "silicon")
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(sim.state.players[0].coins, 25)


func test_spin_rejected_while_result_pending() -> void:
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))


func test_pick_puts_unit_in_bench() -> void:
	var p := sim.state.players[0]
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	var reels := p.pending_slot.duplicate()
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 1)))
	assert_eq(p.bench[0].def.id, reels[1])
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


# ── 오름폭은 협동·혼자 하기 따로 (285 §2, 전: 11j 혼자 하기 절반 260 §2) ──

func _spin_costs(s: Simulation, n: int) -> Array:
	var p := s.state.players[0]
	p.coins = 10000
	var out := []
	for i in n:
		var c := SlotSystem.cost(s.defs, p)
		assert_eq(SlotSystem.cost(TestSim.defs(), p), c, "공통 defs로 불러도 같은 값 (화면)")
		var before := p.coins
		assert_true(TestSim.apply(s, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
		assert_eq(before - p.coins, c, "실제로 빠지는 코인 = 값")
		p.pending_slot.clear()
		out.append(c)
	return out


func test_solo_slot_cost_rises_by_solo_step_rounded_down() -> void:
	var s := TestSim.make(7, true)
	assert_eq(s.state.players[0].slot_step, s.defs.rules.slot_cost_step[1])
	assert_eq(_spin_costs(s, 6), [11, 14, 17, 20, 24, 27])  # 11 + (n × 26) / 8 (303 §4, 전 294 §9 10 + n×25/8)


func test_coop_slot_cost_rises_by_coop_step() -> void:
	assert_eq(sim.state.players[0].slot_step, sim.defs.rules.slot_cost_step[0])
	assert_eq(sim.state.players[1].slot_step, sim.defs.rules.slot_cost_step[0])
	assert_eq(_spin_costs(sim, 7), [11, 13, 16, 18, 21, 23, 26])  # 11 + (n × 20) / 8 (303 §4, 전 294 §9 10 + n×19/8)


func test_solo_slot_cost_at_many_spins() -> void:
	var s := TestSim.make(7, true)
	var p := s.state.players[0]
	p.spin_count = 50
	assert_eq(SlotSystem.cost(s.defs, p), 173)  # 303 §4 (전 166)
	p.spin_count = 100
	assert_eq(SlotSystem.cost(s.defs, p), 336)  # 전 322


func test_coop_slot_cost_at_many_spins() -> void:
	var p := sim.state.players[0]
	p.spin_count = 50
	assert_eq(SlotSystem.cost(sim.defs, p), 136)  # 303 §4 (전 128)
	p.spin_count = 100
	assert_eq(SlotSystem.cost(sim.defs, p), 261)  # 전 247
