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
	assert_eq(c.pierce_decay_bp, 7000)  # 301: 9000 → 3500, 307: → 7000


func test_units_by_grade() -> void:
	for g in SimConst.Grade.size():
		assert_eq(defs.units_by_grade[g].size(), [6, 6, 6, 8, 9][g])  # 309: 유니크·전설 8종, 345: 전설 9종
	assert_eq(defs.units_by_grade[SimConst.Grade.COMMON][0].id, "silicon")


## 345 §4-1: 미니카 밀기·차 속도
func test_car_values() -> void:
	var s: SkillDef = defs.skill_by_id["electric_car_minicar"]
	assert_eq([s.effect, s.push, s.radius, s.hops, s.duration_ticks], [SimConst.Effect.CAR, 800, 450, 5, 30])
	assert_eq(defs.skill_by_id["silicon_refine"].push, 0)
	assert_eq(defs.rules.car_speed_per_tick, 200)  # 4000 / 20


func test_missing_push_and_car_speed_read_as_zero() -> void:
	var raw := DataFiles.load_raw()
	for s: Dictionary in raw["skills"]:
		s.erase("push")
	raw["rules"].erase("car_speed")
	var d := DefsLoader.build(raw)
	assert_eq(d.skill_by_id["electric_car_minicar"].push, 0)
	assert_eq(d.rules.car_speed_per_tick, 0)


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
	assert_eq(w1.hp_bp, 3000)  # 초반 완만 (구현사항 111 §1)
	# 211 §3: 1~10웨이브 그대로, 11~29웨이브 × (1 + 0.05 × (N − 10)) (113 §3 값 위에), 31~49웨이브는 29웨이브에서 웨이브마다 × 1.05
	assert_eq(defs.waves[9].hp_bp, 11200, "10웨이브 보스 — 307: 16300 × 3700/5400, 보스 체력 그대로")
	assert_eq(defs.waves[10].hp_bp, 17800, "17000 × 1.05")
	assert_eq(defs.waves[19].hp_bp, 15100, "20웨이브 보스 (285: 29000 → 22000, 307: × 3700/5400)")
	assert_eq(defs.waves[20].hp_bp, 42200, "27200 × 1.55")
	assert_eq(defs.waves[28].hp_bp, 133000, "68200 × 1.95")
	assert_eq(defs.waves[29].hp_bp, 38400, "30웨이브 보스 사령관 (285: 66000 → 56000, 307: × 3700/5400)")
	assert_eq(defs.waves[30].hp_bp, 146600, "133000 × 1.05²")
	assert_eq(defs.waves[39].hp_bp, 30000, "40웨이브 해커 (260 §1: 85000 → 70000 → 80000, 285: → 60000, 307: → 30000 — 실제 체력 −27%)")
	assert_eq(defs.waves[48].hp_bp, 352900, "133000 × 1.05²⁰")
	assert_eq(defs.waves[49].hp_bp, 50000, "최종 보스 (보스는 기본 HP가 커서 hp_bp가 낮다, 115 §2 — 307: 90000 → 50000, 실제 체력 −19%)")
	assert_eq(defs.waves.size(), 50)
	for n in [10, 20, 30, 40, 50]:
		assert_true(defs.waves[n - 1].is_boss, "보스 웨이브 %d" % n)
	assert_eq(w1.entries[0]["enemy_index"], defs.enemy_by_id["basic"].index)
	assert_true(defs.waves[9].is_boss)


func test_rules_times_in_ticks() -> void:
	assert_eq(defs.rules.normal_wave_ticks, 1200)
	assert_eq(defs.rules.boss_time_limit_ticks, 2400)
	assert_eq(defs.rules.boss_fast_kill_ticks, 1200)


func test_mode_cost_steps_and_coop_hp() -> void:
	# 303 §4 (전 294 §9 19·25): 슬롯 오름폭 협동 20/8, 혼자 26/8, 첫 값 11. 칩 뽑기는 303 §5 칩 수 4배와 함께 협동 20, 혼자 10
	assert_eq(defs.rules.slot_cost_base, 11)
	assert_eq(defs.rules.slot_cost_step, [20, 26])
	assert_eq(defs.rules.slot_cost_step_div, 8)
	assert_eq(defs.rules.chip_draw_cost_step, [40, 20])
	assert_eq(defs.rules.kill_reward_bp, [8000, 12000])
	assert_eq(defs.rules.legendary_combine_wave, 13)
	# 303 §5: 칩 수 4배 (전 6·10·16·40), 확률은 그대로
	assert_eq(defs.rules.chip_draw_table, [[24, 5000], [40, 3000], [64, 1500], [160, 500]])
	assert_eq(defs.rules.chip_draw_cost_step_div, 2)
	# 285 §3: 협동 판 적 체력 배율 (11웨이브부터, 보스는 따로)
	assert_eq(defs.rules.coop_hp_from_wave, 11)
	assert_gt(defs.rules.coop_hp_bp, 10000)
	assert_gt(defs.rules.coop_boss_hp_bp, defs.rules.coop_hp_bp)
	# 307: 보통 적 체력 5400 (301 3700, 294 §9 6000, 전 10000), 어려움은 보통의 1.5배 그대로
	assert_eq(defs.rules.difficulty_hp_bp, [5400, 8100])


func test_recipes() -> void:
	assert_eq(defs.recipes[0].ingredients, ["silicon", "germanium", "silicon_wafer"])
	assert_eq(defs.recipes[0].result, "transistor")


func test_unit_skills_resolved() -> void:
	var cpu: UnitDef = defs.unit_by_id["cpu"]
	assert_eq(cpu.skills.size(), 2)
	assert_eq(cpu.skills[0].id, "cpu_burst")
	assert_eq(cpu.skills[1].id, "cpu_turbo_boost")
	assert_eq(defs.unit_by_id["silicon"].skills.size(), 0)
	assert_eq(defs.skills.size(), 100)  # 309, 345
	assert_eq(defs.skill_by_id["cpu_turbo_boost"].effect, SimConst.Effect.SELF_HASTE)


func test_skill_ms_converted_to_ticks() -> void:
	var c: SkillDef = defs.skill_by_id["cooling_cryofield"]
	assert_eq(c.trigger, SimConst.Trigger.PERIODIC)
	assert_eq(c.interval_ticks, 30)
	assert_eq(c.duration_ticks, 36)
	assert_eq(c.radius, 2500, "282: 3000 → 2500")
	assert_eq(c.speed_bp, 6000)
	assert_eq(defs.skill_by_id["cpu_burst"].duration_ticks, 30)
	assert_eq(defs.skill_by_id["capacitor_discharge"].n, 4)


func test_enemy_gimmicks_parsed() -> void:
	var f: EnemyDef = defs.enemy_by_id["fast"]
	assert_eq([f.gimmick_type, f.g_speed_bp, f.g_ticks], [SimConst.Gimmick.DASH, 25000, 6])
	var t: EnemyDef = defs.enemy_by_id["tank"]
	assert_eq([t.gimmick_type, t.g_reduction_bp, t.g_charges], [SimConst.Gimmick.ARMOR, 7000, 5])
	var e: EnemyDef = defs.enemy_by_id["elite"]
	assert_eq([e.gimmick_type, e.g_hp_per_sec], [SimConst.Gimmick.REGEN, 5])
	var o: EnemyDef = defs.enemy_by_id["overheat"]
	assert_eq([o.gimmick_type, o.g_threshold_bp, o.g_speed_bp], [SimConst.Gimmick.PHASE2, 5000, 20000])
	var c: EnemyDef = defs.enemy_by_id["carrier"]
	assert_eq([c.gimmick_type, c.g_child_index, c.g_count], [SimConst.Gimmick.SPLIT, f.index, 2])
	var a: EnemyDef = defs.enemy_by_id["boss_commander"]
	assert_eq([a.gimmick_type, a.g_radius, a.g_hp_per_sec], [SimConst.Gimmick.AURA_REGEN, 2000, 30])
	var h: EnemyDef = defs.enemy_by_id["boss_hacker"]
	assert_eq([h.gimmick_type, h.g_interval_ticks, h.g_ticks, h.g_speed_bp], [SimConst.Gimmick.HACK, 160, 160, 5000])
	var s: EnemyDef = defs.enemy_by_id["boss_overlord"]
	assert_eq([s.gimmick_type, s.g_child_index, s.g_count, s.g_interval_ticks], [SimConst.Gimmick.SUMMON, e.index, 2, 200])
	assert_true(s.is_boss)
	assert_eq(defs.enemy_by_id["basic"].gimmick_type, SimConst.Gimmick.NONE)


func test_rules_skill_scaling_loaded() -> void:
	assert_eq(defs.rules.skill_proc_bp_per_level, 500)
	assert_eq(defs.rules.skill_power_bp_per_level, 1000)


func test_unit_level_def_parsed() -> void:
	var ul: UnitLevelDef = defs.unit_levels
	assert_eq(ul.max_level, 20, "161 §1")
	assert_eq(ul.milestones.size(), 6)
	assert_eq(ul.milestones.map(func(m: Array) -> int: return m[0]), [4, 8, 12, 16, 20, 20], "161 §1: 4레벨 간격")
	assert_eq(ul.milestones[0], [4, SimConst.MetaBonus.DMG, 1000])
	var K := SimConst.MetaBonus
	assert_eq(ul.legendary_unique, [[K.SKILL, 0], [K.SKILL, 0]], "143 §2")
	assert_eq(ul.common_unique, [[K.SKILL, 0], [K.POWER, 2000]])
	assert_eq(ul.per_level_late, [[SimConst.Grade.LEGENDARY, 9, 500]], "297: 전설은 9레벨부터 레벨마다 +5%")


## 143 §3: 기본 스킬 뒤에 해금 스킬을 레벨 순으로
func test_all_skills_and_unlock_levels() -> void:
	var g: UnitDef = defs.unit_by_id["gaming_pc"]
	assert_eq(g.all_skills.map(func(s: SkillDef) -> String: return s.id),
		["gaming_pc_overheat", "gaming_pc_gpu_flare", "gaming_pc_fan_failure", "gaming_pc_rgb", "gaming_pc_meltdown"])
	assert_eq(g.skill_levels, [1, 1, 1, 8, 16])
	assert_eq(g.skills.size(), 3, "기본 스킬은 그대로")
	var si: UnitDef = defs.unit_by_id["silicon"]
	assert_eq(si.skills.size(), 0)
	assert_eq(si.all_skills.map(func(s: SkillDef) -> String: return s.id), ["silicon_refine"])
	assert_eq(si.skill_levels, [8])


## 282 §1: 상한은 rules.range_max 한 곳. 데이터 값이 넘어도 불러올 때 상한으로 자른다
func test_range_max_caps_unit_range_and_skill_radius() -> void:
	assert_eq(defs.rules.range_max, 2500)
	for u in defs.units:
		assert_true(u.attack_range <= 2500, u.id)
	var raw := DataFiles.load_raw().duplicate(true)
	raw["rules"]["range_max"] = 2000
	var d := DefsLoader.build(raw)
	assert_eq(d.unit_by_id["server"].attack_range, 2000, "2500 → 2000")
	assert_eq(d.unit_by_id["copper"].attack_range, 1500, "상한 아래는 그대로")
	assert_eq(d.skill_by_id["gaming_pc_fan_failure"].radius, 2000)
	assert_eq(d.skill_by_id["server_dataflood"].radius, 1000, "상한 아래는 그대로 (307: 1500 → 1000)")
