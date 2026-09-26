extends GutTest
## 구현사항 07 §2·§3·§5: 피해 경로, 감속·기절, 회복, 새 상태의 해시

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func test_damage_ignores_dead_enemy() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0, 0)
	assert_eq(EnemyOps.damage(e, 50), 0)
	assert_eq(e.hp, 0)


func test_damage_reduces_hp() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	assert_eq(EnemyOps.damage(e, 30), 30)
	assert_eq(e.hp, 70)


func test_armor_reduces_and_consumes_charges() -> void:
	var e := TestSim.add_enemy(sim, "tank", 0, 0, 1000)
	assert_eq(e.armor_charges, 5)
	assert_eq(EnemyOps.damage(e, 100), 30)
	assert_eq(e.armor_charges, 4)
	for i in 4:
		EnemyOps.damage(e, 100)
	assert_eq(e.armor_charges, 0)
	assert_eq(EnemyOps.damage(e, 100), 100)
	assert_eq(e.hp, 1000 - 30 * 5 - 100)


func test_dash_triggers_on_hit() -> void:
	var e := TestSim.add_enemy(sim, "fast", 0, 0)
	assert_eq(e.dash_ticks, 0)
	EnemyOps.damage(e, 1)
	assert_eq(e.dash_ticks, 6)


func test_slow_keeps_stronger_and_longer() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	EnemyOps.slow(e, 7000, 30)
	EnemyOps.slow(e, 8000, 40)
	assert_eq([e.slow_bp, e.slow_ticks], [7000, 40])
	EnemyOps.slow(e, 6000, 10)
	assert_eq([e.slow_bp, e.slow_ticks], [6000, 40])


func test_expired_slow_is_replaced_by_weaker() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	EnemyOps.slow(e, 5000, 3)
	e.slow_ticks = 0
	EnemyOps.slow(e, 9000, 5)
	assert_eq([e.slow_bp, e.slow_ticks], [9000, 5])


func test_stun_takes_max() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	EnemyOps.stun(e, 8)
	EnemyOps.stun(e, 5)
	assert_eq(e.stun_ticks, 8)


func test_heal_caps_at_max() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	e.hp = 95
	EnemyOps.heal(e, 30)
	assert_eq(e.hp, 100)


func test_heal_ignores_dead() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	e.hp = 0
	EnemyOps.heal(e, 30)
	assert_eq(e.hp, 0)


func test_hacker_spawns_with_full_hack_cooldown() -> void:
	var e := TestSim.add_enemy(sim, "boss_hacker", 0, 0)
	assert_eq(e.hack_cd, 160)


func test_new_unit_has_periodic_slot_per_skill() -> void:
	var u := TestSim.give(sim, 0, "cooling_sys")
	assert_eq(u.periodic_acc, [0, 0, 0, 0, 0] as Array[int], "해금 스킬 칸까지 (143 §3)")
	assert_eq([u.buff_dmg_bp, u.buff_spd_bp, u.hack_bp], [10000, 10000, 10000])


func test_hash_covers_new_fields() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	var u := TestSim.put(sim, 0, "cooling_sys", TestSim.tile(sim, 2, 2))
	var h0 := sim.compute_hash()
	e.slow_ticks = 3
	var h1 := sim.compute_hash()
	assert_ne(h1, h0, "적 감속")
	u.buff_ticks = 4
	var h2 := sim.compute_hash()
	assert_ne(h2, h1, "유닛 버프")
	u.periodic_acc[2] = 1
	var h3 := sim.compute_hash()
	assert_ne(h3, h2, "주기 누적")
	sim.state.combat_rng.next_u32()
	assert_ne(sim.compute_hash(), h3, "combat_rng")


func test_combat_damage_goes_through_armor() -> void:
	var e := TestSim.add_enemy(sim, "tank", 0, TestSim.progress_at(sim, 0, 3, 0), 1000)
	TestSim.put(sim, 0, "tungsten", TestSim.tile(sim, 3, 1))
	CombatSystem.step(sim.state, sim.defs)
	assert_eq(e.hp, 1000 - 16 * 3000 / 10000)
	assert_eq(e.armor_charges, 4)
