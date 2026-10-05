extends GutTest

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func test_first_tick_starts_wave_1_and_spawns_in_both_loops() -> void:
	sim.step_tick([])
	assert_eq(sim.state.wave.number, 1)
	assert_eq(sim.state.enemies.size(), 2)
	assert_eq(sim.state.enemies[0].loop_id, 0)
	assert_eq(sim.state.enemies[1].loop_id, 1)
	assert_true(TestSim.event_types(sim).has(SimConst.Ev.WAVE_STARTED))


func test_enemies_move_each_tick() -> void:
	sim.step_tick([])
	var e := sim.state.enemies[0]
	var before := e.progress
	sim.step_tick([])
	assert_eq(e.progress, before + 62)


func test_enemy_hp_scales_with_wave_and_difficulty() -> void:
	var c := TestSim.config()
	c.difficulty = 1
	var hard := Simulation.new()
	hard.init(c, TestSim.defs())
	hard.state.wave.number = 2
	var e := WaveSystem.spawn_enemy(hard.state, hard.defs, hard.defs.enemy_by_id["basic"], 0, 10700)
	assert_eq(e.hp, 87)  # ceil(ceil(100 × 1.07) × 0.81) = ceil(107 × 0.81) — 어려움 8100 (307, 301 5550)


func test_normal_wave_advances_after_time_limit() -> void:
	sim.state.counter_limit = 100000
	for i in 1200:
		sim.step_tick([])
	assert_eq(sim.state.wave.number, 2)


func test_normal_wave_advances_early_when_all_killed() -> void:
	WaveSystem.start_wave(sim.state, sim.defs, 1)
	sim.state.wave.next = sim.state.wave.schedule.size()  # 모두 스폰된 것으로
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.wave.number, 2)


func test_remaining_enemies_stay_after_wave_ends() -> void:
	WaveSystem.start_wave(sim.state, sim.defs, 1)
	TestSim.add_enemy(sim, "basic", 0, 0)
	sim.state.wave.elapsed = 1200
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.wave.number, 2)
	assert_eq(sim.state.enemies.size(), 1)


func test_counter_over_limit_loses() -> void:
	sim.state.counter_limit = 3
	WaveSystem.start_wave(sim.state, sim.defs, 1)
	for i in 4:
		TestSim.add_enemy(sim, "basic", i % 2, 0)
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.LOSE_COUNTER)


func test_counter_at_limit_does_not_lose() -> void:
	sim.state.counter_limit = 4
	WaveSystem.start_wave(sim.state, sim.defs, 1)
	for i in 4:
		TestSim.add_enemy(sim, "basic", 0, 0)
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.NONE)


func _start_boss_wave(number: int) -> void:
	WaveSystem.start_wave(sim.state, sim.defs, number)
	sim.state.wave.next = sim.state.wave.schedule.size()
	TestSim.add_enemy(sim, "boss_scout", 0, 0)
	TestSim.add_enemy(sim, "boss_scout", 1, 0)


func test_boss_timeout_loses_even_under_counter() -> void:
	_start_boss_wave(10)
	sim.state.wave.elapsed = 2400
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.LOSE_BOSS_TIMEOUT)


func test_boss_cleared_fast_advances_and_counts_bonus() -> void:
	_start_boss_wave(10)
	sim.state.wave.elapsed = 1000
	for e in sim.state.enemies:
		e.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.wave.number, 11)
	assert_eq(sim.state.fast_boss_kills, 1)


func test_boss_cleared_slow_no_bonus() -> void:
	_start_boss_wave(10)
	sim.state.wave.elapsed = 1300
	sim.state.enemies.clear()
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.wave.number, 11)
	assert_eq(sim.state.fast_boss_kills, 0)


func test_boss_wave_needs_all_bosses_dead() -> void:
	_start_boss_wave(10)
	sim.state.enemies[0].hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.wave.number, 10)


func test_final_boss_cleared_wins_and_stops() -> void:
	_start_boss_wave(sim.defs.rules.wave_count)
	sim.state.enemies.clear()
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.WIN)
	var tick := sim.state.tick
	sim.step_tick([])
	assert_eq(sim.state.tick, tick, "판이 끝나면 더 진행하지 않는다")


func test_kill_rewards_both_players() -> void:
	var e := TestSim.add_enemy(sim, "tank", 0, 0)
	e.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	assert_eq(sim.state.players[0].coins, 29)  # 25 + 탱크 5 × 0.8 (303 §3)
	assert_eq(sim.state.players[1].coins, 29)
	assert_true(sim.state.enemies.is_empty())


func test_kills_this_tick_count_before_counter_check() -> void:
	sim.state.counter_limit = 1
	WaveSystem.start_wave(sim.state, sim.defs, 1)
	TestSim.add_enemy(sim, "basic", 0, 0)
	TestSim.add_enemy(sim, "basic", 1, 0, 0)  # 이번 틱에 죽은 적
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.NONE)
