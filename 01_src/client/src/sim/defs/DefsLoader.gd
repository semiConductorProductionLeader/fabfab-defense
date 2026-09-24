class_name DefsLoader
extends RefCounted
## 정수로 변환된 JSON 딕셔너리(DataFiles.load_raw()) → Defs.
## 파일을 직접 읽지 않는다 (Sim 코어는 파일 I/O 금지).


static func ms_to_ticks(ms: int) -> int:
	return ms / SimConst.TICK_MS


static func build(raw: Dictionary) -> Defs:
	var defs := Defs.new()
	defs.rules = _rules(raw["rules"])
	defs.map = MapModel.from_dict(raw["map"])
	for g in SimConst.Grade.size():
		defs.units_by_grade.append([])
	for d in raw["units"]:
		var u := UnitDef.new()
		u.index = defs.units.size()
		u.id = d["id"]
		u.grade = d["grade"]
		u.attack_type = d["attack_type"]
		u.damage = d["damage"]
		u.attack_range = d["range"]
		u.attack_interval_ticks = maxi(1, ms_to_ticks(d["attack_interval_ms"]))
		u.pierce_chain = d["pierce_chain"]
		u.pierce_decay_bp = d["pierce_decay_bp"]
		u.splash_radius = d["splash_radius"]
		u.sell_price = d["sell_price"]
		u.skill_ids = d["skill_ids"]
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
	r.slot_grade_bp = d["slot_grade_bp"]
	r.bench_size = d["bench_size"]
	r.grade_upgrade_max = d["grade_upgrade_max"]
	r.grade_upgrade_bp = d["grade_upgrade_bp"]
	r.grade_upgrade_chip_costs = d["grade_upgrade_chip_costs"]
	r.chip_drop = d["chip_drop"]
	r.default_speed = d["default_speed"]
	r.free_max_speed = d["free_max_speed"]
	r.pass_max_speed = d["pass_max_speed"]
	r.input_delay_turns = d["input_delay_turns"]
	r.reconnect_wait_ms = d["reconnect_wait_ms"]
	return r
