extends GutTest
## 구현사항 07 §5 적 기믹: 재생, 2페이즈, 오라, 해킹, 분열

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _enemy_at(def_id: String, col: int, row: int) -> EnemyState:
	return TestSim.add_enemy(sim, def_id, 0, TestSim.progress_at(sim, 0, col, row))


func _gimmick_ticks(n: int) -> void:
	for i in n:
		GimmickSystem.step(sim.state, sim.defs)


func test_regen_accumulates_exactly() -> void:
	var e := TestSim.add_enemy(sim, "elite", 0, 0)
	e.hp = 100
	_gimmick_ticks(4)
	assert_eq(e.hp, 101, "5 × 4 = 20 → 1")
	_gimmick_ticks(16)
	assert_eq(e.hp, 105)


func test_regen_stops_at_max() -> void:
	var e := TestSim.add_enemy(sim, "elite", 0, 0)
	e.hp = e.max_hp - 1
	_gimmick_ticks(200)
	assert_eq(e.hp, e.max_hp)
	assert_eq(e.regen_acc, 0, "최대면 누적하지 않는다")


func test_phase2_activates_below_threshold() -> void:
	var e := TestSim.add_enemy(sim, "overheat", 0, 0)  # 180, 5000
	e.hp = 91
	_gimmick_ticks(1)
	assert_false(e.phase2)
	e.hp = 90
	_gimmick_ticks(3)
	assert_true(e.phase2)
	var n := 0
	for ev in sim.state.events:
		if ev["type"] == SimConst.Ev.ENEMY_PHASE2:
			n += 1
			assert_eq(ev["enemy_id"], e.id)
	assert_eq(n, 1)
	e.hp = 180
	_gimmick_ticks(1)
	assert_true(e.phase2, "영구")


func test_aura_heals_nearby_non_boss_only() -> void:
	var boss := _enemy_at("boss_commander", 3, 0)  # 반경 2000, 30/초
	var near := _enemy_at("basic", 4, 0)
	var far := _enemy_at("basic", 7, 0)
	var other_boss := _enemy_at("boss_scout", 2, 0)
	boss.hp -= 100
	near.hp = 50
	far.hp = 50
	other_boss.hp -= 100
	_gimmick_ticks(20)
	assert_eq(near.hp, 80)
	assert_eq(far.hp, 50)
	assert_eq(other_boss.hp, other_boss.max_hp - 100)
	assert_eq(boss.hp, boss.max_hp - 100, "자기 자신은 회복하지 않는다")


func test_hack_targets_nearest_non_support_unit() -> void:
	var hacker := _enemy_at("boss_hacker", 3, 0)
	var support := TestSim.put(sim, 0, "substrate", TestSim.tile(sim, 3, 1))
	var near := TestSim.put(sim, 1, "silicon", TestSim.tile(sim, 4, 1))
	var tie := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 2, 1))
	hacker.hack_cd = 2
	_gimmick_ticks(1)
	assert_eq(near.hack_ticks, 0, "아직 쿨다운")
	_gimmick_ticks(1)
	assert_eq([near.hack_bp, near.hack_ticks], [5000, 160], "거리 같으면 ID 작은 유닛")
	assert_eq([tie.hack_ticks, support.hack_ticks], [0, 0])
	assert_eq(hacker.hack_cd, 160)
	assert_true(TestSim.event_types(sim).has(SimConst.Ev.UNIT_HACKED))


func test_hack_without_targets_does_nothing() -> void:
	var hacker := _enemy_at("boss_hacker", 3, 0)
	TestSim.put(sim, 0, "substrate", TestSim.tile(sim, 3, 1))
	hacker.hack_cd = 1
	_gimmick_ticks(1)
	assert_eq(hacker.hack_cd, 160)
	assert_false(TestSim.event_types(sim).has(SimConst.Ev.UNIT_HACKED))


func _expected_hp(def_id: String, wave_number: int) -> int:
	var hp_bp := sim.defs.waves[wave_number - 1].hp_bp
	var diff_bp: int = sim.defs.rules.difficulty_hp_bp[sim.state.difficulty]
	return SimConst.ceil_div(SimConst.ceil_div(sim.defs.enemy_by_id[def_id].max_hp * hp_bp, SimConst.BP) * diff_bp, SimConst.BP)


func test_split_spawns_children_at_parent_position() -> void:
	var parent := TestSim.add_enemy(sim, "carrier", 1, 4321)
	parent.wave_number = 3
	parent.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	assert_eq(sim.state.enemies.size(), 2)
	for c in sim.state.enemies:
		assert_eq(c.def.id, "fast")
		assert_eq([c.loop_id, c.progress, c.wave_number], [1, 4321, 3])
		assert_eq(c.hp, _expected_hp("fast", 3))
		assert_eq(c.max_hp, c.hp)
	assert_eq(sim.state.players[0].coins, sim.defs.rules.start_coins + parent.def.reward)


func test_split_children_keep_id_order() -> void:
	var a := TestSim.add_enemy(sim, "carrier", 0, 0)
	var b := TestSim.add_enemy(sim, "basic", 0, 100)
	var c := TestSim.add_enemy(sim, "carrier", 0, 200)
	a.wave_number = 1
	c.wave_number = 1
	a.hp = 0
	c.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	var ids: Array = sim.state.enemies.map(func(e: EnemyState) -> int: return e.id)
	assert_eq(ids.size(), 5)
	assert_eq(ids[0], b.id)
	var sorted := ids.duplicate()
	sorted.sort()
	assert_eq(ids, sorted)
	assert_gt(ids[1], c.id)
	assert_eq([sim.state.enemies[1].progress, sim.state.enemies[3].progress], [0, 200])


func test_boss_wave_needs_split_children() -> void:
	var n := 1
	while not sim.defs.waves[n - 1].is_boss:
		n += 1
	WaveSystem.start_wave(sim.state, sim.defs, n)
	sim.state.wave.next = sim.state.wave.schedule.size()
	var boss := TestSim.add_enemy(sim, "boss_splitter", 0, 0)
	boss.wave_number = n
	boss.hp = 0
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	assert_eq(sim.state.enemies.size(), 2)
	assert_eq(sim.state.enemies[0].def.id, "boss_mini")
	OutcomeSystem.check(sim.state, sim.defs)
	assert_eq(sim.state.wave.number, n, "미니가 살아 있으면 클리어 아님")
	assert_false(TestSim.event_types(sim).has(SimConst.Ev.BOSS_CLEARED))
