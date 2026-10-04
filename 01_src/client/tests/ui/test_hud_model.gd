extends GutTest
## 구현사항 09 §6 HUD 값

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make(7, true)
	WaveSystem.start_wave(sim.state, sim.defs, 1)


func _boss_wave() -> void:
	WaveSystem.start_wave(sim.state, sim.defs, 10)


func test_seconds_left_rounds_up() -> void:
	sim.state.wave.elapsed = 1
	assert_eq(HudModel.seconds_left(sim.state, sim.defs), 60)
	sim.state.wave.elapsed = 1199
	assert_eq(HudModel.seconds_left(sim.state, sim.defs), 1)
	sim.state.wave.elapsed = 1300
	assert_eq(HudModel.seconds_left(sim.state, sim.defs), 0)


func test_boss_timer_and_fast_kill() -> void:
	_boss_wave()
	sim.state.wave.elapsed = 20
	assert_eq(HudModel.seconds_left(sim.state, sim.defs), 119)
	assert_eq(HudModel.fast_kill_seconds_left(sim.state, sim.defs), 59)
	sim.state.wave.elapsed = 1200
	assert_eq(HudModel.fast_kill_seconds_left(sim.state, sim.defs), -1)


func test_fast_kill_hidden_on_normal_wave() -> void:
	assert_eq(HudModel.fast_kill_seconds_left(sim.state, sim.defs), -1)


func test_counter_levels() -> void:
	sim.state.counter_limit = 100
	for i in 79:
		TestSim.add_enemy(sim, "basic", 0, 0)
	assert_eq(HudModel.counter_level(sim.state), 0)
	TestSim.add_enemy(sim, "basic", 0, 0)
	assert_eq(HudModel.counter_level(sim.state), 1)
	for i in 10:
		TestSim.add_enemy(sim, "basic", 0, 0)
	assert_eq(HudModel.counter_level(sim.state), 2)


func test_slot_button_states() -> void:
	var p := sim.state.players[0]
	var b := HudModel.slot_button(sim.state, sim.defs, 0)
	assert_eq([b["state"], b["cost"]], [HudModel.SLOT_READY, 11])  # 303 §4 (전 10)
	p.coins = 10
	assert_eq(HudModel.slot_button(sim.state, sim.defs, 0)["state"], HudModel.SLOT_NO_COINS)
	p.coins = 100
	for i in p.bench.size():
		TestSim.give(sim, 0, "silicon", i)
	assert_eq(HudModel.slot_button(sim.state, sim.defs, 0)["state"], HudModel.SLOT_FULL)


## 11j (260 §2): 혼자 하기 판은 공통 defs로 불러도 혼자 하기 값 (화면은 판 정의가 아닌 공통 defs를 넘긴다)
func test_slot_button_solo_cost_with_shared_defs() -> void:
	var s := TestSim.make(7, true)
	s.state.players[0].spin_count = 3
	assert_eq(HudModel.slot_button(s.state, TestSim.defs(), 0)["cost"], 20, "303 §4: 혼자 하기 11 + (3 × 26) / 8")
	var c := TestSim.make(7, false)
	c.state.players[0].spin_count = 3
	assert_eq(HudModel.slot_button(c.state, TestSim.defs(), 0)["cost"], 18, "303 §4: 협동 11 + (3 × 20) / 8")


func test_slot_button_pending_state() -> void:
	var p := sim.state.players[0]
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0)))
	assert_eq(HudModel.slot_button(sim.state, sim.defs, 0)["state"], HudModel.SLOT_PENDING)
	for i in p.bench.size():
		if p.bench[i] == null:
			TestSim.give(sim, 0, "silicon", i)
	assert_eq(HudModel.slot_button(sim.state, sim.defs, 0)["state"], HudModel.SLOT_PENDING, "가득 차도 결과는 다시 볼 수 있다")


func test_speed_cycles_within_max() -> void:
	sim.state.max_speed = 2
	sim.state.speed = 1
	assert_eq(HudModel.next_speed(sim.state), 2)
	sim.state.speed = 2
	assert_eq(HudModel.next_speed(sim.state), 1)
	sim.state.max_speed = 4
	assert_eq(HudModel.next_speed(sim.state), 3)


func test_controlled_zones_solo_and_coop() -> void:
	assert_eq(HudModel.controlled_zones(sim.state, 0), [0], "혼자 하기 맵은 구역 하나 (구현사항 75)")
	var coop := TestSim.make(7, false)
	assert_eq(HudModel.controlled_zones(coop.state, 1), [1])
	coop.state.players[0].controlled_by = 1
	assert_eq(HudModel.controlled_zones(coop.state, 1), [0, 1])
