extends GutTest
## 구현사항 151 §3·§4: 판 안 유물 효과 (config.relic_levels → Sim)

const BP := SimConst.BP


func _sim(r0: Dictionary, r1: Dictionary = {}, solo: bool = false) -> Simulation:
	var c := TestSim.config(5, solo)
	c.relic_levels = [r0, r1]
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	return sim


func test_default_config_has_empty_relics() -> void:
	var c := MatchConfig.new()
	assert_eq(Array(c.relic_levels), [{}, {}])
	var sim := TestSim.make()
	var r := sim.defs.rules
	assert_eq(sim.state.boss_time_limit_ticks, r.boss_time_limit_ticks)
	assert_eq(Array(sim.state.loop_speed_bp), [BP, BP])
	for p in sim.state.players:
		assert_eq([p.relic_dmg_bp, p.relic_boss_bp, p.bench.size()], [0, 0, r.bench_size])


func test_probe_card_raises_own_unit_damage() -> void:
	var base := _sim({})
	var d0 := CombatSystem.unit_damage(base.state, base.defs, TestSim.give(base, 0, "silicon"))
	var sim := _sim({"probe_card": 50})
	assert_eq(sim.state.players[0].relic_dmg_bp, 1000)
	var mine := CombatSystem.unit_damage(sim.state, sim.defs, TestSim.give(sim, 0, "silicon"))
	var partner := CombatSystem.unit_damage(sim.state, sim.defs, TestSim.give(sim, 1, "silicon"))
	assert_eq(mine, d0 * (BP + 1000) / BP, "레벨 50 = +10%")
	assert_eq(partner, d0, "동료 유닛은 그대로")


func test_ion_implanter_only_hits_bosses_harder() -> void:
	var sim := _sim({"ion_implanter": 50})
	var u := TestSim.give(sim, 0, "silicon")
	assert_eq(CombatSystem.boss_bp(sim.state, u), BP + 2000)
	assert_eq(CombatSystem.boss_bp(sim.state, TestSim.give(sim, 1, "silicon")), BP)
	var boss := TestSim.add_enemy(sim, "boss_scout", 0, 0, 100000)
	var grunt := TestSim.add_enemy(sim, "basic", 0, 0, 100000)
	assert_eq(EnemyOps.damage(boss, 1000, CombatSystem.boss_bp(sim.state, u)), 1200)
	assert_eq(EnemyOps.damage(grunt, 1000, CombatSystem.boss_bp(sim.state, u)), 1000)
	assert_eq(EnemyOps.damage(boss, 1000), 1000, "기본값은 배율 없음")


func test_chiller_extends_boss_time_coop_average() -> void:
	var r := TestSim.defs().rules
	var sim := _sim({"chiller": 50}, {"chiller": 25})
	assert_eq(sim.state.boss_time_limit_ticks, r.boss_time_limit_ticks + DefsLoader.ms_to_ticks((10000 + 5000) / 2))
	var solo := _sim({"chiller": 50}, {"chiller": 50}, true)
	assert_eq(solo.state.boss_time_limit_ticks, r.boss_time_limit_ticks + DefsLoader.ms_to_ticks(10000))
	var solo0 := _sim({}, {"chiller": 50}, true)
	assert_eq(solo0.state.boss_time_limit_ticks, r.boss_time_limit_ticks, "혼자 하기는 [0]만")


func test_boss_timeout_uses_extended_limit() -> void:
	var sim := _sim({"chiller": 50}, {"chiller": 50})
	var wv := sim.state.wave
	wv.is_boss = true
	wv.next = wv.schedule.size()
	TestSim.add_enemy(sim, "boss_scout", 0, 0)
	wv.elapsed = sim.defs.rules.boss_time_limit_ticks
	WaveSystem.check_end(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.NONE, "기본 시간은 지났어도 칠러 보너스 안")
	wv.elapsed = sim.state.boss_time_limit_ticks
	WaveSystem.check_end(sim.state, sim.defs)
	assert_eq(sim.state.outcome, SimConst.Outcome.LOSE_BOSS_TIMEOUT)


func test_etch_chamber_slows_own_loop() -> void:
	var sim := _sim({"etch_chamber": 50}, {})
	var m := sim.defs.map
	var mine := m.loop_owner.find(0)
	var theirs := m.loop_owner.find(1)
	assert_eq(sim.state.loop_speed_bp[mine], BP - 1000)
	assert_eq(sim.state.loop_speed_bp[theirs], BP)
	var a := TestSim.add_enemy(sim, "basic", mine, 0)
	var b := TestSim.add_enemy(sim, "basic", theirs, 0)
	MovementSystem.step(sim.state)
	var v: int = a.def.speed_per_tick
	assert_eq(a.progress, v * (BP - 1000) / BP)
	assert_eq(b.progress, v)


func test_etch_chamber_solo_uses_slot_zero() -> void:
	var sim := _sim({"etch_chamber": 10}, {"etch_chamber": 50}, true)
	for bp in sim.state.loop_speed_bp:
		assert_eq(bp, BP - 200)


func test_wafer_cassette_bench() -> void:
	var r := TestSim.defs().rules
	var sim := _sim({"wafer_cassette": 3}, {"wafer_cassette": 1})
	assert_eq(sim.state.players[0].bench.size(), r.bench_size + 3, "226: 레벨마다 +1칸")
	assert_eq(sim.state.players[1].bench.size(), r.bench_size + 1)
	assert_eq(_sim({"wafer_cassette": 5}).state.players[0].bench.size(), r.bench_size + 5, "만렙 5 → 10칸")
	assert_eq(_sim({"wafer_cassette": 9}).state.players[0].bench.size(), r.bench_size + 5, "옛 저장 레벨은 5로 자름")
	var solo := _sim({"wafer_cassette": 1}, {}, true)
	assert_eq(solo.state.players[0].bench.size(), r.bench_size + 1)


func test_bigger_bench_can_hold_more_spins() -> void:
	var sim := _sim({"wafer_cassette": 5})
	var p := sim.state.players[0]
	for i in p.bench.size():
		TestSim.give(sim, 0, "silicon")
	assert_eq(p.first_empty_bench(), -1)
	assert_eq(p.bench.filter(func(u: Variant) -> bool: return u != null).size(), 10)


func test_hash_depends_on_relics() -> void:
	var h0 := _sim({}).compute_hash()
	for r in [{"chiller": 5}, {"probe_card": 5}, {"ion_implanter": 5}, {"etch_chamber": 5}, {"wafer_cassette": 5}]:
		assert_ne(_sim(r).compute_hash(), h0, str(r))
	assert_eq(_sim({"gold_wire": 5}).compute_hash(), h0, "판 밖 유물은 판에 영향 없음")


## 최종 리뷰 I1: 작은 수에서도 평균이 표시값과 같다 (나머지 누적, 151 §4)
func test_probe_card_level_one_adds_on_average() -> void:
	var sim := _sim({"probe_card": 1})
	var u := TestSim.give(sim, 0, "silicon")
	var d: int = CombatSystem.unit_damage(_sim({}).state, sim.defs, TestSim.give(_sim({}), 0, "silicon"))
	var total := 0
	for i in 5000:
		total += CombatSystem.roll_damage(sim.state, sim.defs, u)
	assert_eq(total, d * 5000 * (BP + 20) / BP, "+0.2%가 쌓여서 들어간다")


func test_roll_damage_without_relic_matches_unit_damage() -> void:
	var sim := _sim({})
	var u := TestSim.give(sim, 0, "silicon")
	for i in 10:
		assert_eq(CombatSystem.roll_damage(sim.state, sim.defs, u), CombatSystem.unit_damage(sim.state, sim.defs, u))
	assert_eq(u.dmg_rem, 0)


func test_ion_implanter_small_hits_add_on_average() -> void:
	var boss := TestSim.add_enemy(_sim({}), "boss_scout", 0, 0, 10000000)
	var total := 0
	for i in 250:
		total += EnemyOps.damage(boss, 30, BP + 40)
	assert_eq(total, 30 * 250 * (BP + 40) / BP, "+0.4%가 쌓여서 들어간다")


func test_etch_chamber_level_one_slows_exactly() -> void:
	var sim := _sim({"etch_chamber": 1}, {})
	var mine := sim.defs.map.loop_owner.find(0)
	var a := TestSim.add_enemy(sim, "basic", mine, 0, 10000000)
	var v: int = a.def.speed_per_tick
	for i in 1000:
		MovementSystem.step(sim.state)
	assert_eq(a.progress, v * 1000 * (BP - 20) / BP, "-0.2%만 느려진다 (내림으로 -4%가 되지 않음)")


func test_hash_includes_remainders() -> void:
	var sim := _sim({})
	var h0 := sim.compute_hash()
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	var h1 := sim.compute_hash()
	e.move_rem = 7
	assert_ne(sim.compute_hash(), h1)
	e.move_rem = 0
	e.boss_rem = 7
	assert_ne(sim.compute_hash(), h1)
	var u := TestSim.give(sim, 0, "silicon")
	var h2 := sim.compute_hash()
	u.dmg_rem = 7
	assert_ne(sim.compute_hash(), h2)
	assert_ne(h0, h1)
