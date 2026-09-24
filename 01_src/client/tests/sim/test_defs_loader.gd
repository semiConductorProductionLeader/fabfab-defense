extends GutTest

var defs: Defs


func before_all() -> void:
	defs = DefsLoader.build(DataFiles.load_raw())


func test_unit_conversion() -> void:
	var u: UnitDef = defs.unit_by_id["tungsten"]
	assert_eq(u.grade, SimConst.Grade.COMMON)
	assert_eq(u.attack_type, SimConst.AttackType.SINGLE)
	assert_eq(u.damage, 16)
	assert_eq(u.attack_range, 2000)
	assert_eq(u.attack_interval_ticks, 33)  # 1667ms / 50
	var c: UnitDef = defs.unit_by_id["conductor"]
	assert_eq(c.attack_type, SimConst.AttackType.PIERCE)
	assert_eq(c.pierce_chain, 3)
	assert_eq(c.pierce_decay_bp, 9000)


func test_units_by_grade() -> void:
	for g in SimConst.Grade.size():
		assert_eq(defs.units_by_grade[g].size(), 6)
	assert_eq(defs.units_by_grade[SimConst.Grade.COMMON][0].id, "silicon")


func test_enemy_conversion() -> void:
	var e: EnemyDef = defs.enemy_by_id["basic"]
	assert_eq(e.max_hp, 100)
	assert_eq(e.speed_per_tick, 62)  # 1250 / 20
	assert_false(e.is_boss)
	assert_true(defs.enemy_by_id["boss_hacker"].is_boss)
	assert_eq(defs.enemy_by_id["fast"].gimmick["type"], "dash")


func test_wave_conversion() -> void:
	var w1 := defs.waves[0]
	assert_eq(w1.number, 1)
	assert_eq(w1.hp_bp, 10000)
	assert_eq(w1.entries[0]["enemy_index"], defs.enemy_by_id["basic"].index)
	assert_true(defs.waves[9].is_boss)


func test_rules_times_in_ticks() -> void:
	assert_eq(defs.rules.normal_wave_ticks, 1200)
	assert_eq(defs.rules.boss_time_limit_ticks, 2400)
	assert_eq(defs.rules.boss_fast_kill_ticks, 1200)


func test_recipes() -> void:
	assert_eq(defs.recipes[0].ingredients, ["silicon", "germanium", "silicon_wafer"])
	assert_eq(defs.recipes[0].result, "transistor")
