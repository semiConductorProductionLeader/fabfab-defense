class_name DefsLoader
extends RefCounted
## 정수로 변환된 JSON 딕셔너리(DataFiles.load_raw()) → Defs.
## 파일을 직접 읽지 않는다 (Sim 코어는 파일 I/O 금지).


static func ms_to_ticks(ms: int) -> int:
	return ms / SimConst.TICK_MS


## 사거리·스킬 범위 상한 (282 §1). 데이터도 상한 안이어야 한다 (test_data_files) — 여기서는 지킴만
static func _capped(v: int, cap: int) -> int:
	return mini(v, cap) if cap > 0 else v


static func build(raw: Dictionary) -> Defs:
	var defs := Defs.new()
	defs.rules = _rules(raw["rules"])
	defs.map = MapModel.from_dict(raw["map"])
	defs.solo_map = MapModel.from_dict(raw["solo_map"]) if raw.has("solo_map") else null
	for d in raw["skills"]:
		var s := SkillDef.new()
		s.index = defs.skills.size()
		s.id = d["id"]
		s.trigger = d["trigger"]
		s.n = d["n"]
		s.interval_ticks = maxi(1, ms_to_ticks(d["interval_ms"])) if d["interval_ms"] > 0 else 0
		s.proc_bp = d["proc_bp"]
		s.effect = d["effect"]
		s.mult_bp = d["mult_bp"]
		s.radius = _capped(d["radius"], defs.rules.range_max)
		s.duration_ticks = ms_to_ticks(d["duration_ms"])
		s.speed_bp = d["speed_bp"]
		s.dmg_bp = d["dmg_bp"]
		s.hops = d["hops"]
		s.decay_bp = d["decay_bp"]
		s.coin = d["coin"]
		s.threshold_bp = d["threshold_bp"]
		s.push = int(d.get("push", 0))  # 345 §4-1: 없으면 0 (옛 시험 데이터)
		defs.skills.append(s)
		defs.skill_by_id[s.id] = s
	for g in SimConst.Grade.size():
		defs.units_by_grade.append([])
	for d in raw["units"]:
		var u := UnitDef.new()
		u.index = defs.units.size()
		u.id = d["id"]
		u.grade = d["grade"]
		u.attack_type = d["attack_type"]
		u.damage = d["damage"]
		u.attack_range = _capped(d["range"], defs.rules.range_max)
		u.attack_interval_ticks = maxi(1, ms_to_ticks(d["attack_interval_ms"]))
		u.pierce_chain = d["pierce_chain"]
		u.pierce_decay_bp = d["pierce_decay_bp"]
		u.splash_radius = d["splash_radius"]
		u.sell_price = d["sell_price"]
		u.skill_ids = d["skill_ids"]
		for sid in u.skill_ids:
			u.skills.append(defs.skill_by_id[sid])
			u.all_skills.append(defs.skill_by_id[sid])
			u.skill_levels.append(1)
		# 레벨 해금 스킬 (143 §2·§3): 기본 스킬 뒤, 레벨 순
		for e in d.get("unlocks", []):
			u.all_skills.append(defs.skill_by_id[e[1]])
			u.skill_levels.append(e[0])
		defs.units.append(u)
		defs.unit_by_id[u.id] = u
		defs.units_by_grade[u.grade].append(u)
	for d in raw["enemies"]:
		var e := EnemyDef.new()
		e.index = defs.enemies.size()
		e.id = d["id"]
		e.max_hp = d["max_hp"]
		e.speed_per_tick = d["speed"] / SimConst.TICKS_PER_SEC
		e.reward = d["reward"]
		e.is_boss = d["is_boss"]
		e.gimmick = d["gimmick"] if d["gimmick"] != null else {}
		defs.enemies.append(e)
		defs.enemy_by_id[e.id] = e
	for e in defs.enemies:
		_gimmick(e, defs)
	for d in raw["recipes"]:
		var r := RecipeDef.new()
		r.index = defs.recipes.size()
		r.ingredients = d["ingredients"]
		r.result = d["result"]
		defs.recipes.append(r)
	for d in raw["waves"]:
		var w := WaveDef.new()
		w.number = d["wave"]
		w.is_boss = d["is_boss"]
		w.hp_bp = d["hp_bp"]
		for e in d["entries"]:
			w.entries.append({
				"enemy_index": defs.enemy_by_id[e["enemy"]].index,
				"count": e["count"],
				"interval_ticks": maxi(1, ms_to_ticks(e["interval_ms"])),
				"delay_ticks": ms_to_ticks(e["delay_ms"]),
			})
		defs.waves.append(w)
	defs.unit_levels = UnitLevelDef.from_dict(raw["meta"]["unit_levels"], defs.unit_by_id)
	defs.relics = raw["meta"].get("facilities", [])
	return defs


static func _rules(d: Dictionary) -> RulesDef:
	var r := RulesDef.new()
	r.counter_base = d["counter_base"]
	r.difficulty_hp_bp = d["difficulty_hp_bp"]
	r.wave_count = d["wave_count"]
	r.normal_wave_ticks = ms_to_ticks(d["normal_wave_time_ms"])
	r.boss_waves = d["boss_waves"]
	r.boss_time_limit_ticks = ms_to_ticks(d["boss_time_limit_ms"])
	r.boss_fast_kill_ticks = ms_to_ticks(d["boss_fast_kill_ms"])
	r.start_coins = d["start_coins"]
	r.slot_cost_base = d["slot_cost_base"]
	r.slot_cost_step = d["slot_cost_step"]
	r.slot_cost_step_div = maxi(1, d["slot_cost_step_div"])
	r.slot_grade_bp = d["slot_grade_bp"]
	r.bench_size = d["bench_size"]
	r.range_max = d["range_max"]
	r.splash_edge_bp = clampi(int(d.get("splash_edge_bp", SimConst.BP)), 0, SimConst.BP)
	r.grade_upgrade_max = d["grade_upgrade_max"]
	r.grade_upgrade_bp = d["grade_upgrade_bp"]
	r.grade_upgrade_chip_costs = d["grade_upgrade_chip_costs"]
	r.chip_draw_cost_base = d["chip_draw_cost_base"]
	r.chip_draw_cost_step = d["chip_draw_cost_step"]
	r.chip_draw_cost_step_div = maxi(1, d["chip_draw_cost_step_div"])
	r.coop_hp_bp = d["coop_hp_bp"]
	r.coop_boss_hp_bp = d["coop_boss_hp_bp"]
	r.coop_hp_from_wave = d["coop_hp_from_wave"]
	r.legendary_combine_wave = d["legendary_combine_wave"]
	r.kill_reward_bp = d["kill_reward_bp"]
	r.chip_draw_table = d["chip_draw_table"]
	r.default_speed = d["default_speed"]
	r.turn_ticks_per_speed = d["turn_ticks_per_speed"]
	r.free_max_speed = d["free_max_speed"]
	r.pass_max_speed = d["pass_max_speed"]
	r.input_delay_turns = d["input_delay_turns"]
	r.reconnect_wait_ms = d["reconnect_wait_ms"]
	r.skill_proc_bp_per_level = d["skill_proc_bp_per_level"]
	r.skill_power_bp_per_level = d["skill_power_bp_per_level"]
	r.car_speed_per_tick = int(d.get("car_speed", 0)) / SimConst.TICKS_PER_SEC  # 345 §4-1
	return r


## enemies.json 기믹 딕셔너리 → EnemyDef 정수 필드. 분열 자식은 모든 적을 읽은 뒤에 찾는다.
static func _gimmick(e: EnemyDef, defs: Defs) -> void:
	var g := e.gimmick
	if g.is_empty():
		return
	match g["type"]:
		"dash":
			e.gimmick_type = SimConst.Gimmick.DASH
			e.g_speed_bp = g["speed_bp"]
			e.g_ticks = ms_to_ticks(g["duration_ms"])
		"armor":
			e.gimmick_type = SimConst.Gimmick.ARMOR
			e.g_reduction_bp = g["reduction_bp"]
			e.g_charges = g["charges"]
		"regen":
			e.gimmick_type = SimConst.Gimmick.REGEN
			e.g_hp_per_sec = g["hp_per_sec"]
		"phase2":
			e.gimmick_type = SimConst.Gimmick.PHASE2
			e.g_threshold_bp = g["threshold_bp"]
			e.g_speed_bp = g["speed_bp"]
		"split":
			e.gimmick_type = SimConst.Gimmick.SPLIT
			e.g_child_index = defs.enemy_by_id[g["child"]].index
			e.g_count = g["count"]
		"aura_regen":
			e.gimmick_type = SimConst.Gimmick.AURA_REGEN
			e.g_radius = g["radius"]
			e.g_hp_per_sec = g["hp_per_sec"]
		"hack":
			e.gimmick_type = SimConst.Gimmick.HACK
			e.g_interval_ticks = maxi(1, ms_to_ticks(g["interval_ms"]))
			e.g_ticks = ms_to_ticks(g["duration_ms"])
			e.g_speed_bp = g["speed_bp"]
		"summon":  # 230 §2
			e.gimmick_type = SimConst.Gimmick.SUMMON
			e.g_child_index = defs.enemy_by_id[g["child"]].index
			e.g_count = g["count"]
			e.g_interval_ticks = maxi(1, ms_to_ticks(g["interval_ms"]))
