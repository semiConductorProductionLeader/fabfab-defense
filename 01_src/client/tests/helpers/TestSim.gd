class_name TestSim
extends RefCounted
## 테스트 도우미. 상태를 직접 고쳐 원하는 상황을 만든다 (테스트에서만 허용).

static var _defs: Defs = null


static func defs() -> Defs:
	if _defs == null:
		_defs = DefsLoader.build(DataFiles.load_raw())
	return _defs


static func config(seed_value: int = 7, solo: bool = false) -> MatchConfig:
	var c := MatchConfig.new()
	c.seed_value = seed_value
	c.solo = solo
	return c


static func make(seed_value: int = 7, solo: bool = false) -> Simulation:
	var sim := Simulation.new()
	sim.init(config(seed_value, solo), defs())
	return sim


## 보관함에 유닛을 직접 넣는다. bench_idx < 0 이면 첫 빈칸.
static func give(sim: Simulation, player: int, def_id: String, bench_idx: int = -1) -> UnitState:
	var p := sim.state.players[player]
	var slot := bench_idx if bench_idx >= 0 else p.first_empty_bench()
	var u := sim.state.new_unit(sim.defs.unit_by_id[def_id], player)
	p.bench[slot] = u
	return u


## 타일에 유닛을 직접 놓는다.
static func put(sim: Simulation, player: int, def_id: String, tile: int) -> UnitState:
	var u := sim.state.new_unit(sim.defs.unit_by_id[def_id], player)
	u.tile = tile
	sim.state.players[player].tiles[tile] = u
	return u


static func tile(sim: Simulation, col: int, row: int) -> int:
	return sim.defs.map.tile_index(col, row)


## 적을 직접 만든다. hp < 0 이면 정의의 최대 HP.
static func add_enemy(sim: Simulation, def_id: String, loop_id: int, progress: int, hp: int = -1) -> EnemyState:
	var e := EnemyState.new()
	e.id = sim.state.next_entity_id
	sim.state.next_entity_id += 1
	e.def = sim.defs.enemy_by_id[def_id]
	e.loop_id = loop_id
	e.progress = progress
	e.hp = hp if hp >= 0 else e.def.max_hp
	e.max_hp = e.hp
	e.wave_number = sim.state.wave.number
	EnemyOps.init_gimmick(e)
	sim.state.enemies.append(e)
	return e


## 경로 칸 (col, row)에 해당하는 진행 거리 (스폰 칸 = 0)
static func progress_at(sim: Simulation, loop_id: int, col: int, row: int) -> int:
	var path: Array = sim.defs.map.loop_paths[loop_id]
	var idx := path.find(Vector2i(col, row))
	assert(idx >= 0)
	return posmod(idx - sim.defs.map.loop_spawn_index[loop_id], path.size()) * SimConst.TILE


static func event_types(sim: Simulation) -> Array:
	return sim.state.events.map(func(e: Dictionary) -> int: return e["type"])

static func apply(sim: Simulation, cmd: PackedInt32Array) -> bool:
	return CommandApplier.apply(sim.state, sim.defs, cmd)


## 정의 복제 (스크립트 변수만). 공유 정의를 테스트에서 고치지 않기 위해 쓴다.
static func _clone(src: Object, dst: Object) -> Object:
	for prop in src.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = src.get(prop["name"])
			dst.set(prop["name"], v.duplicate() if v is Array else v)
	return dst


## unit_id 정의를 복제해 스킬을 skill_id 하나로 바꾼다. 스킬도 복제하고 proc_bp = 10000 에 overrides를 덮는다.
static func with_skill(unit_id: String, skill_id: String, overrides: Dictionary = {}) -> UnitDef:
	return with_skills(unit_id, [skill_id], overrides)


static func with_skills(unit_id: String, skill_ids: Array, overrides: Dictionary = {}) -> UnitDef:
	var d: UnitDef = _clone(defs().unit_by_id[unit_id], UnitDef.new())
	d.skill_ids = skill_ids.duplicate()
	d.skills.clear()
	for sid in skill_ids:
		var s: SkillDef = _clone(defs().skill_by_id[sid], SkillDef.new())
		s.proc_bp = SimConst.BP
		for k in overrides:
			s.set(k, overrides[k])
		d.skills.append(s)
	# 해금 스킬은 뺀다 (143 §3): 이 정의의 스킬은 기본 스킬뿐
	d.all_skills = d.skills.duplicate()
	d.skill_levels.clear()
	for i in d.skills.size():
		d.skill_levels.append(1)
	return d


## 정의 객체로 유닛을 타일에 직접 놓는다.
static func put_def(sim: Simulation, player: int, def: UnitDef, tile: int) -> UnitState:
	var u := sim.state.new_unit(def, player)
	u.tile = tile
	sim.state.players[player].tiles[tile] = u
	return u
