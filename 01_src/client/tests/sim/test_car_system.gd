extends GutTest
## 구현사항 345 §4 미니카 (CAR). 유닛은 (3,1), 주 대상은 위 루프 (3,0) (진행 4000).
## 위 루프 경로: 스폰 (7,0) → 왼쪽 → (0,0) … 진행이 줄어드는 쪽 = 스폰 쪽 (오른쪽). 차는 그쪽으로 달린다.

const HP := 100000

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _ev(overrides: Dictionary = {}) -> UnitDef:
	var o := {"trigger": SimConst.Trigger.EVERY_N, "n": 1}
	o.merge(overrides, true)
	return TestSim.with_skill("electric_car", "electric_car_minicar", o)


func _put(def: UnitDef, col: int = 3, row: int = 1) -> UnitState:
	return TestSim.put_def(sim, 0, def, TestSim.tile(sim, col, row))


func _enemy(progress: int, def_id: String = "basic", loop_id: int = 0, hp: int = HP) -> EnemyState:
	return TestSim.add_enemy(sim, def_id, loop_id, progress, hp)


func _at(col: int, row: int, loop_id: int = 0) -> int:
	return TestSim.progress_at(sim, loop_id, col, row)


## 유닛 한 번 공격(+ 스킬) → 차 한 틱
func _attack_and_drive() -> void:
	CombatSystem.step(sim.state, sim.defs)
	CarSystem.step(sim.state, sim.defs)


func _drive(n: int = 1) -> void:
	for i in n:
		CarSystem.step(sim.state, sim.defs)


func _hits() -> Array:
	return sim.state.events.filter(func(e: Dictionary) -> bool: return e["type"] == SimConst.Ev.CAR_HIT)


func _car_dmg() -> int:
	var s: SkillDef = sim.defs.skill_by_id["electric_car_minicar"]
	return sim.defs.unit_by_id["electric_car"].damage * s.mult_bp / SimConst.BP


func test_data_rule_car_speed() -> void:
	assert_eq(sim.defs.rules.car_speed_per_tick, 200, "345 §4-1: 4000/초 → 200/틱")
	var s: SkillDef = sim.defs.skill_by_id["electric_car_minicar"]
	assert_eq([s.effect, s.push, s.radius, s.hops], [SimConst.Effect.CAR, 800, 450, 5])


func test_car_spawns_on_target_and_hits_same_tick() -> void:
	_put(_ev())
	var t := _enemy(_at(3, 0))
	_attack_and_drive()
	var dmg: int = sim.defs.unit_by_id["electric_car"].damage
	assert_eq(t.hp, HP - dmg - _car_dmg(), "주 공격(가운데 100%) + 미니카")
	assert_eq(t.progress, 4000 - 800, "뒤로 800 밀림")
	assert_eq(_hits().size(), 1)
	assert_eq(_hits()[0]["enemy_id"], t.id)
	assert_true(_hits()[0]["pushed"])
	assert_eq(sim.state.cars.size(), 1)
	var c := sim.state.cars[0]
	assert_eq([c.loop_id, c.progress, c.hits_left], [0, 4000 - 200, 4], "부딪힌 뒤 한 틱 달림")


func test_car_ids_share_entity_counter() -> void:
	var u := _put(_ev())
	var t := _enemy(_at(3, 0))
	var next := sim.state.next_entity_id
	_attack_and_drive()
	assert_eq(sim.state.cars[0].id, next)
	assert_eq(sim.state.next_entity_id, next + 1)
	assert_eq(sim.state.cars[0].unit_id, u.id)
	assert_ne(sim.state.cars[0].id, t.id)


func test_push_stops_at_spawn() -> void:
	_put(_ev(), 6, 1)
	var t := _enemy(300)
	_attack_and_drive()
	assert_eq(t.progress, 0, "345 §4-4: 첫 바퀴 적은 스폰 문까지만")


func test_second_lap_enemy_is_pushed_past_spawn() -> void:
	var lap: int = sim.defs.map.loop_length[0]
	_put(_ev(), 6, 1)
	var t := _enemy(lap + 300)
	_attack_and_drive()
	assert_eq(t.progress, lap + 300 - 800, "두 바퀴째는 진행이 커서 문 뒤로 그대로")


func test_boss_takes_damage_but_is_not_pushed() -> void:
	_put(_ev())
	var b := _enemy(_at(3, 0), "boss_scout")
	var hp0 := b.hp
	_attack_and_drive()
	assert_eq(b.progress, 4000, "보스는 밀리지 않는다")
	assert_eq(b.hp, hp0 - sim.defs.unit_by_id["electric_car"].damage - _car_dmg(), "피해는 받는다")
	assert_false(_hits()[0]["pushed"])


func test_each_enemy_hit_once_per_car() -> void:
	_put(_ev({"duration_ticks": 100}))
	var t := _enemy(_at(3, 0))
	_attack_and_drive()
	var hp1 := t.hp
	# 밀린 적(3200)은 차가 가는 쪽 — 차가 다시 지나가도 또 부딪히지 않는다
	_drive(6)
	assert_eq(t.hp, hp1)
	assert_eq(t.progress, 3200)


func test_car_hits_enemies_on_the_way() -> void:
	_put(_ev({"duration_ticks": 100}))
	var t := _enemy(_at(3, 0))
	var ahead := _enemy(_at(4, 0))  # 3000: 차가 3450 아래로 오면 부딪힘 (반경 450)
	CombatSystem.step(sim.state, sim.defs)
	var ahead_hp := ahead.hp  # 주 공격 범위 피해
	_drive(1)
	assert_eq(ahead.hp, ahead_hp, "차 4000 — 아직 멀다")
	_drive(2)  # 3800 → 3600: 3600 - 3000 = 600 > 450
	assert_eq(ahead.hp, ahead_hp)
	_drive(1)  # 3400
	assert_eq(ahead.hp, ahead_hp - _car_dmg())
	assert_eq(ahead.progress, 3000 - 800)
	assert_true(t.hp < HP)


func test_max_hits_then_car_ends() -> void:
	_put(_ev({"hops": 2}))
	var a := _enemy(_at(3, 0))
	var b := _enemy(_at(3, 0))
	var c := _enemy(_at(3, 0))
	_attack_and_drive()
	assert_eq([a.progress, b.progress, c.progress], [3200, 3200, 4000], "id 차례로 둘까지")
	assert_eq(sim.state.cars.size(), 0, "다 부딪히면 사라짐")


func test_shared_lane_hits_both_loops() -> void:
	# 8자 맵 가운데 줄 (3,4)는 두 루프가 같이 지나는 칸 — 다른 루프 적도 자기 루프를 따라 밀린다
	_put(_ev(), 3, 3)
	var t := _enemy(_at(3, 4, 0), "basic", 0)
	var other := _enemy(_at(3, 4, 1), "basic", 1)
	CombatSystem.step(sim.state, sim.defs)
	var other_hp := other.hp
	_drive(1)
	assert_eq(t.progress, _at(3, 4, 0) - 800)
	assert_eq(other.progress, _at(3, 4, 1) - 800)
	assert_eq(other.hp, other_hp - _car_dmg())
	assert_eq(sim.defs.map.enemy_pos(1, other.progress), sim.defs.map.enemy_pos(0, t.progress), "같은 길에서 같은 쪽으로")


func test_car_ends_outside_unit_range() -> void:
	var d := _ev({"duration_ticks": 100})
	d.attack_range = 1000
	_put(d)
	_enemy(_at(3, 0))
	_attack_and_drive()
	assert_eq(sim.state.cars.size(), 1, "(3,0)은 사거리 1000 끝")
	_drive(1)
	assert_eq(sim.state.cars.size(), 0, "한 틱 달려 원 밖 → 사라짐")


func test_car_ends_when_time_runs_out() -> void:
	_put(_ev({"duration_ticks": 3}))
	_enemy(_at(3, 0))
	_attack_and_drive()
	_drive(2)
	assert_eq(sim.state.cars.size(), 1)
	assert_eq(sim.state.cars[0].ticks_left, 0)
	_drive(1)
	assert_eq(sim.state.cars.size(), 0)


func test_car_keeps_going_after_unit_is_sold() -> void:
	var u := _put(_ev({"duration_ticks": 100}))
	_enemy(_at(3, 0))
	var ahead := _enemy(_at(4, 0))
	CombatSystem.step(sim.state, sim.defs)
	sim.state.players[0].tiles.erase(u.tile)
	var hp := ahead.hp
	_drive(4)
	assert_eq(ahead.hp, hp - _car_dmg(), "차는 만들 때 값으로 끝까지")


func test_periodic_car_does_nothing() -> void:
	_put(_ev({"trigger": SimConst.Trigger.PERIODIC, "interval_ticks": 1}))
	_enemy(_at(3, 0))
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(sim.state.cars.size(), 0, "345 §4-2: 대상 없는 발동")


func test_on_kill_car_spawns_at_dead_target() -> void:
	_put(_ev({"trigger": SimConst.Trigger.ON_KILL, "hops": 3}))
	var t := _enemy(_at(3, 0), "basic", 0, 10)
	var near := _enemy(_at(3, 0) - 300)
	_attack_and_drive()
	assert_true(t.hp <= 0)
	assert_eq(sim.state.cars.size(), 1)
	assert_eq(near.progress, _at(3, 0) - 300 - 800, "죽은 대상은 건너뛰고 둘레 적을 민다")
	assert_eq(t.progress, _at(3, 0), "죽은 적은 밀지 않음")


func test_cars_in_hash() -> void:
	_put(_ev({"duration_ticks": 100}))
	_enemy(_at(3, 0))
	var h0 := sim.compute_hash()
	_attack_and_drive()
	var h1 := sim.compute_hash()
	sim.state.cars[0].progress += 1
	assert_ne(sim.compute_hash(), h1, "차 진행이 해시에")
	sim.state.cars[0].progress -= 1
	sim.state.cars[0].hit.append(999)
	assert_ne(sim.compute_hash(), h1, "부딪힌 목록이 해시에")
	assert_ne(h0, h1)


## 같은 입력 두 번 = 같은 해시 (전기차를 놓고 웨이브를 돌림)
func test_full_run_is_deterministic() -> void:
	var hashes := []
	var cars_seen := []
	for k in 2:
		var s := TestSim.make(11)
		TestSim.put(s, 0, "electric_car", TestSim.tile(s, 3, 1))
		TestSim.put(s, 0, "electric_car", TestSim.tile(s, 5, 3))
		var seen := 0
		var spawned := 0
		for t in 6000:
			s.step_tick([])
			for e in s.state.events:
				if e["type"] == SimConst.Ev.CAR_HIT:
					seen += 1
				elif e["type"] == SimConst.Ev.SKILL_TRIGGERED and e["skill_id"] == "electric_car_minicar":
					spawned += 1
		hashes.append(s.compute_hash())
		cars_seen.append([spawned, seen, s.state.wave.number])
	assert_eq(hashes[0], hashes[1])
	assert_eq(cars_seen[0], cars_seen[1])
	gut.p("미니카 [만듦, 부딪힘, 웨이브] %s" % [cars_seen[0]])
	assert_gt(cars_seen[0][1], 0, "판에서 미니카가 실제로 부딪힘")
