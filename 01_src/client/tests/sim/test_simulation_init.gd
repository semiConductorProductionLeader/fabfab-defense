extends GutTest


func test_players_start_state() -> void:
	var sim := TestSim.make()
	assert_eq(sim.state.players.size(), 2)
	for p in sim.state.players:
		assert_eq(p.coins, 25)
		assert_eq(p.bench.size(), 5)
		assert_eq(p.first_empty_bench(), 0)
		assert_eq(p.controlled_by, p.id)
	assert_eq(sim.state.tick, 0)
	assert_eq(sim.state.outcome, SimConst.Outcome.NONE)


func test_counter_limit_coop_uses_floored_average() -> void:
	var c := TestSim.config()
	c.facility_bonus = [20, 5]
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	assert_eq(sim.state.counter_limit, 112)  # 100 + (20+5)/2 버림


func test_counter_limit_solo_uses_own_bonus() -> void:
	var c := TestSim.config(7, true)
	c.facility_bonus = [20, 0]
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	assert_eq(sim.state.counter_limit, 120)


func test_solo_player_2_is_controlled_by_nobody() -> void:
	var sim := TestSim.make(7, true)
	assert_eq(sim.state.players[0].controlled_by, 0)
	assert_eq(sim.state.players[1].controlled_by, -1, "혼자 하기 맵은 구역이 하나 (구현사항 75)")


func test_room_max_speed_is_higher_entitlement() -> void:
	var c := TestSim.config()
	c.max_speed = [2, 4]
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	assert_eq(sim.state.max_speed, 4)
	assert_eq(sim.state.speed, 1, "211 §2: 기본 배속 1")


func test_hash_same_seed_equal_different_seed_differs() -> void:
	assert_eq(TestSim.make(5).compute_hash(), TestSim.make(5).compute_hash())
	assert_ne(TestSim.make(5).compute_hash(), TestSim.make(6).compute_hash())


func test_hash_changes_with_state() -> void:
	var sim := TestSim.make()
	var before := sim.compute_hash()
	sim.state.players[0].coins += 1
	assert_ne(sim.compute_hash(), before)


func test_step_after_game_end_clears_events_and_keeps_tick() -> void:
	var sim := TestSim.make()
	sim.state.outcome = SimConst.Outcome.WIN
	sim.state.emit(SimConst.Ev.OUTCOME)
	sim.step_tick([])
	assert_eq(sim.state.events.size(), 0, "끝난 판의 이벤트가 다음 틱에 다시 보이면 안 된다")
	assert_eq(sim.state.tick, 0)
