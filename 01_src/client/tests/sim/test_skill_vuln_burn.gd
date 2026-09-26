extends GutTest
## 구현사항 141 §3: 새 효과 VULN(취약)·BURN(과열). 유닛은 (3,1), 주 대상은 위 루프 (3,0).

const E := SimConst.Effect
var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _enemy_at(col: int, row: int, hp: int = 10000, kind := "basic") -> EnemyState:
	return TestSim.add_enemy(sim, kind, 0, TestSim.progress_at(sim, 0, col, row), hp)


func _put(def: UnitDef) -> UnitState:
	return TestSim.put_def(sim, 0, def, TestSim.tile(sim, 3, 1))


func _vuln(over := {}) -> UnitDef:
	var o := {"effect": E.VULN, "dmg_bp": 12000, "duration_ticks": 60, "radius": 0, "mult_bp": 0}
	o.merge(over, true)
	return TestSim.with_skill("transistor", "transistor_overclock", o)  # 35


func _burn(over := {}) -> UnitDef:
	var o := {"effect": E.BURN, "mult_bp": 20000, "duration_ticks": 40, "radius": 0}
	o.merge(over, true)
	return TestSim.with_skill("transistor", "transistor_overclock", o)


func test_vuln_marks_target_and_raises_damage_taken() -> void:
	_put(_vuln())
	var e := _enemy_at(3, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 10000 - 35, "표식은 주 공격 뒤")
	assert_eq([e.vuln_bp, e.vuln_ticks], [12000, 60])
	assert_eq(EnemyOps.damage(e, 100), 120)


func test_vuln_applies_before_armor() -> void:
	var e := _enemy_at(3, 0, 10000, "tank")
	assert_gt(e.armor_charges, 0)
	EnemyOps.vuln(e, 15000, 10)
	var want := 1000 * 15000 / 10000 * (10000 - e.def.g_reduction_bp) / 10000
	assert_eq(EnemyOps.damage(e, 1000), want)


func test_vuln_refresh_keeps_stronger_and_longer() -> void:
	var e := _enemy_at(3, 0)
	EnemyOps.vuln(e, 13000, 20)
	EnemyOps.vuln(e, 11000, 50)
	assert_eq([e.vuln_bp, e.vuln_ticks], [13000, 50], "약한 표식은 배율을 못 바꾸고 시간만 늘림")
	EnemyOps.vuln(e, 14000, 5)
	assert_eq([e.vuln_bp, e.vuln_ticks], [14000, 50])


func test_vuln_wears_off_in_movement_step() -> void:
	var e := _enemy_at(3, 0)
	EnemyOps.vuln(e, 12000, 2)
	MovementSystem.step(sim.state)
	assert_eq([e.vuln_bp, e.vuln_ticks], [12000, 1])
	MovementSystem.step(sim.state)
	assert_eq([e.vuln_bp, e.vuln_ticks], [10000, 0])
	assert_eq(EnemyOps.damage(e, 100), 100)


func test_vuln_radius_marks_around_target() -> void:
	_put(_vuln({"radius": 1500}))
	var t := _enemy_at(3, 0)
	var near := _enemy_at(4, 0)
	var far := _enemy_at(6, 0)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq([t.vuln_ticks, near.vuln_ticks, far.vuln_ticks], [60, 60, 0])


func test_periodic_vuln_marks_around_self() -> void:
	var d := TestSim.with_skill("psu", "psu_overdrive", {"effect": E.VULN, "dmg_bp": 12500, "duration_ticks": 30, "radius": 1500, "interval_ticks": 1})
	TestSim.put_def(sim, 0, d, TestSim.tile(sim, 3, 1))
	var near := _enemy_at(3, 0)
	var far := _enemy_at(7, 4)
	CombatSystem.step(sim.state, sim.defs)
	assert_eq([near.vuln_bp, near.vuln_ticks, far.vuln_ticks], [12500, 30, 0])


func test_burn_deals_total_over_duration_ignoring_armor() -> void:
	_put(_burn())
	var e := _enemy_at(3, 0, 10000, "tank")
	CombatSystem.step(sim.state, sim.defs)
	var after_hit := e.hp
	assert_eq([e.burn_left, e.burn_ticks], [70, 40], "35 × 2.0")
	var charges := e.armor_charges
	for i in 40:
		GimmickSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, after_hit - 70)
	assert_eq([e.burn_left, e.burn_ticks], [0, 0])
	assert_eq(e.armor_charges, charges, "과열은 장갑을 소모하지 않는다")


func test_burn_stacks_amount_and_keeps_longer_time() -> void:
	var e := _enemy_at(3, 0)
	EnemyOps.burn(e, 100, 40)
	EnemyOps.burn(e, 50, 10)
	assert_eq([e.burn_left, e.burn_ticks], [150, 40])


func test_burn_can_finish_enemy() -> void:
	var e := _enemy_at(3, 0, 5)
	EnemyOps.burn(e, 100, 1)
	GimmickSystem.step(sim.state, sim.defs)
	assert_lte(e.hp, 0)


func test_burn_uses_skill_power() -> void:
	sim.state.players[0].grade_levels[2] = 2  # 위력 +20%
	_put(_burn())
	var e := _enemy_at(3, 0)
	CombatSystem.step(sim.state, sim.defs)
	var base := CombatSystem.unit_damage(sim.state, sim.defs, sim.state.players[0].tiles.values()[0])
	assert_eq(e.burn_left, base * 20000 / 10000 * 12000 / 10000)


func test_event_lists_marked_and_burned() -> void:
	_put(_vuln({"radius": 1500}))
	var t := _enemy_at(3, 0)
	var near := _enemy_at(4, 0)
	CombatSystem.step(sim.state, sim.defs)
	var ev: Dictionary = sim.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.SKILL_TRIGGERED)[0]
	assert_eq(ev["hit_ids"], [t.id, near.id])


func test_hash_covers_vuln_and_burn() -> void:
	var e := _enemy_at(3, 0)
	var h0 := sim.compute_hash()
	e.vuln_ticks = 3
	var h1 := sim.compute_hash()
	assert_ne(h1, h0)
	e.burn_left = 9
	assert_ne(sim.compute_hash(), h1)
