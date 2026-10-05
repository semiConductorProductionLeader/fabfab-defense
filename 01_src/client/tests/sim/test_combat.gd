extends GutTest
## 위 루프 경로: 스폰 (7,0) → 왼쪽 → (0,0) → 아래 → (0,4) → 오른쪽 → (7,4) → 위

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _enemy_at(col: int, row: int, loop_id: int = 0, hp: int = 1000) -> EnemyState:
	return TestSim.add_enemy(sim, "basic", loop_id, TestSim.progress_at(sim, loop_id, col, row), hp)


func test_single_hits_nearest_in_range() -> void:
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))  # 사거리 2000, 데미지 10
	var far := _enemy_at(5, 0)   # 거리² = 2000² + 1000² > 2000²
	var near := _enemy_at(3, 0)  # 거리 1000
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(near.hp, 990)
	assert_eq(far.hp, 1000)


func test_tie_goes_to_lower_id() -> void:
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))
	var a := _enemy_at(2, 0)
	var b := _enemy_at(4, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(a.hp, 990)
	assert_eq(b.hp, 1000)


func test_attacks_enemies_of_either_loop() -> void:
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 3))
	var other_loop := _enemy_at(3, 4, 1)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(other_loop.hp, 990)


func test_no_target_out_of_range() -> void:
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))
	var e := _enemy_at(3, 4)  # 거리 3000
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 1000)


func test_cooldown_uses_attack_interval() -> void:
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))  # 1000ms = 20틱
	var e := _enemy_at(3, 0)
	for i in 41:
		CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 970, "0, 20, 40틱에 공격")
	assert_eq(u.cooldown, 20)


func test_grade_upgrade_adds_damage_for_owner_only() -> void:
	sim.state.players[0].grade_levels[SimConst.Grade.COMMON] = 2
	TestSim.put(sim, 0, "tungsten", TestSim.tile(sim, 3, 1))  # 16 × 1.2 = 19
	TestSim.put(sim, 1, "tungsten", TestSim.tile(sim, 3, 5))  # P2: 16
	var top := _enemy_at(3, 0)       # P1 유닛만 닿는다
	var mid := _enemy_at(3, 4, 1)    # P2 유닛만 닿는다 (P1에서 3000)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(top.hp, 1000 - 19)
	assert_eq(mid.hp, 1000 - 16)


func test_pierce_chains_with_decay() -> void:
	TestSim.put(sim, 0, "conductor", TestSim.tile(sim, 3, 1))  # 13, 체인 3, ×0.7, 사거리 2500 (307: ×0.35 → ×0.7)
	var a := _enemy_at(3, 0)
	var b := _enemy_at(2, 0)
	var c := _enemy_at(1, 0)
	var d := _enemy_at(0, 3)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(a.hp, 1000 - 13)
	assert_eq(b.hp, 1000 - 9)  # 13 × 0.7 = 9
	assert_eq(c.hp, 1000 - 6)  # 9 × 0.7 = 6
	assert_eq(d.hp, 1000, "체인 3회까지만")


func test_aoe_self_centered_hits_all_in_range() -> void:
	# 자기 중심 범위 (splash 0)는 이제 쓰는 유닛이 없다 (301). 정의를 복제해 확인한다.
	var def: UnitDef = TestSim._clone(sim.defs.unit_by_id["capacitor"], UnitDef.new())
	def.splash_radius = 0  # AOE 24, 사거리 2500
	def.skills.clear()
	def.all_skills.clear()
	TestSim.put_def(sim, 0, def, TestSim.tile(sim, 3, 1))
	var a := _enemy_at(3, 0)
	var b := _enemy_at(2, 0)
	var out := _enemy_at(3, 4)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(a.hp, 1000 - 19, "거리 1000/2500 → 80%")
	assert_eq(b.hp, 1000 - 17, "거리 1414/2500 → 71.7%")
	assert_eq(out.hp, 1000)


func test_aoe_splash_centered_on_target() -> void:
	TestSim.put(sim, 0, "pcb", TestSim.tile(sim, 3, 1))  # AOE 28, 사거리 2500, splash 1100 (307: 250 → 1100)
	var target := _enemy_at(3, 0)
	var beside := TestSim.add_enemy(sim, "basic", 0, TestSim.progress_at(sim, 0, 3, 0) + 200, 1000)
	var far := _enemy_at(4, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(target.hp + beside.hp, 2000 - 28 - 25, "중심 28, 200 떨어진 적 28 × 90.9% = 25")
	assert_eq(far.hp, 1000 - 15, "1000 떨어진 적 28 × 54.5% = 15 (가장자리 1100에서 50%)")


func test_splash_falloff_rule() -> void:
	assert_eq(MapModel.isqrt(0), 0)
	assert_eq(MapModel.isqrt(15), 3)
	assert_eq(MapModel.isqrt(16), 4)
	assert_eq(MapModel.isqrt(2000000), 1414)
	assert_eq(MapModel.falloff(100, 0, 1000, 5000), 100, "중심은 그대로")
	assert_eq(MapModel.falloff(100, 500 * 500, 1000, 5000), 75)
	assert_eq(MapModel.falloff(100, 1000 * 1000, 1000, 5000), 50, "가장자리 50%")
	assert_eq(MapModel.falloff(100, 2000 * 2000, 1000, 5000), 50, "반지름 밖도 가장자리 값")
	assert_eq(MapModel.falloff(1, 1000 * 1000, 1000, 5000), 1, "최소 1")
	assert_eq(MapModel.falloff(100, 1000 * 1000, 1000, SimConst.BP), 100, "10000이면 끔")
	assert_eq(sim.defs.rules.splash_edge_bp, 5000)


func test_support_does_not_attack_yet() -> void:
	TestSim.put(sim, 0, "substrate", TestSim.tile(sim, 3, 1))
	var e := _enemy_at(3, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 1000)


func test_dead_enemy_not_targeted_in_same_tick() -> void:
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 4, 1))
	var weak := _enemy_at(3, 0, 0, 5)
	var next := _enemy_at(5, 0)  # 두 번째 유닛 (4,1)에서 weak와 같은 거리
	CombatSystem.step(sim.state, sim.defs)
	assert_true(weak.hp <= 0)
	assert_eq(next.hp, 990, "두 번째 유닛은 죽은 적 대신 다음 적을 친다")


func test_units_act_in_id_order_across_players() -> void:
	var first := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 3))
	var second := TestSim.put(sim, 1, "silicon", TestSim.tile(sim, 3, 5))
	assert_lt(first.id, second.id)
	_enemy_at(3, 4, 0, 5)  # 둘 다 닿고, 한 방에 죽는다
	CombatSystem.step(sim.state, sim.defs)
	var attacks := sim.state.events.filter(func(e: Dictionary) -> bool: return e["type"] == SimConst.Ev.UNIT_ATTACK)
	assert_eq(attacks.size(), 1)
	assert_eq(attacks[0]["unit_id"], first.id)


func test_enemy_exactly_at_range_is_targeted() -> void:
	TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 2, 2))  # 중심 (2500, 2500), 사거리 2000
	var e := _enemy_at(0, 2)  # 중심 (500, 2500), 거리 정확히 2000
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 990)


func test_unit_damage_includes_grade_and_buff() -> void:
	sim.state.players[0].grade_levels[SimConst.Grade.COMMON] = 2
	var u := TestSim.put(sim, 0, "tungsten", TestSim.tile(sim, 3, 1))
	assert_eq(CombatSystem.unit_damage(sim.state, sim.defs, u), 19)
	u.buff_dmg_bp = 12000
	assert_eq(CombatSystem.unit_damage(sim.state, sim.defs, u), 22)


func test_buff_raises_damage_and_speed() -> void:
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))  # 10, 20틱
	u.buff_dmg_bp = 12000
	u.buff_spd_bp = 15000
	u.buff_ticks = 100
	var e := _enemy_at(3, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 988)
	assert_eq(u.cooldown, 13, "20 × 10000 / 15000")


func test_hack_slows_attack_interval() -> void:
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))
	u.hack_bp = 5000
	u.hack_ticks = 100
	_enemy_at(3, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(u.cooldown, 40)


func test_buff_and_hack_expire() -> void:
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 1))
	u.buff_dmg_bp = 12000
	u.buff_spd_bp = 15000
	u.buff_ticks = 2
	u.hack_bp = 5000
	u.hack_ticks = 1
	CombatSystem.step(sim.state, sim.defs)
	assert_eq([u.hack_bp, u.buff_dmg_bp], [10000, 12000])
	CombatSystem.step(sim.state, sim.defs)
	assert_eq([u.buff_dmg_bp, u.buff_spd_bp, u.buff_ticks], [10000, 10000, 0])
