class_name Recording
extends RefCounted
## 한 판의 설정 + 턴별 입력 (구현사항 11 §7). 같은 녹화를 재생하면 판 전체가 똑같이 재현된다.

const VERSION := 1

var config: MatchConfig
var data_hash := 0
## 실행한 턴 수
var final_turn := 0
## final_turn 턴을 실행한 뒤의 compute_hash()
var final_hash := 0
## turn → {player_id: PackedInt32Array}. 빈 입력은 넣지 않는다
var _turns := {}


## 입력 기록. 빈 입력은 무시한다. 같은 (턴, 플레이어)는 처음 것만 남긴다.
func add(turn: int, player: int, commands: PackedInt32Array) -> void:
	if commands.is_empty():
		return
	var row: Dictionary = _turns.get_or_add(turn, {})
	if not row.has(player):
		row[player] = commands.duplicate()


func inputs_for(turn: int, player: int) -> PackedInt32Array:
	var row: Dictionary = _turns.get(turn, {})
	return row.get(player, PackedInt32Array())


## 턴 하나의 명령 목록 (시스템 → 0 → 1)
func commands_for(turn: int) -> Array:
	var out := []
	for p in [SimConst.SENDER_SYSTEM, 0, 1]:
		out.append_array(split(inputs_for(turn, p)))
	return out


## 턴 t에서 자른 녹화 (339 §4): 같은 설정·data_hash, 턴 < t인 입력만, final_turn = t.
## 다시 도전은 이 녹화에 이어 둔다 — 서버가 받는 녹화는 늘 처음부터 이어진 한 줄이다 (339 §2)
func prefix(t: int) -> Recording:
	var r := Recording.new()
	r.config = config
	r.data_hash = data_hash
	r.final_turn = t
	for turn: int in _turns:
		if turn < t:
			var row: Dictionary = _turns[turn]
			for p: int in row:
				r.add(turn, p, row[p])
	return r


## 처음부터 final_turn까지 재생한 Sim
func replay(defs: Defs) -> Simulation:
	var sim := Simulation.new()
	sim.init(config, defs)
	var ev := []
	for t in final_turn:
		LockstepDriver.execute_turn(sim, commands_for(t), ev)
		ev.clear()
	return sim


func to_dict() -> Dictionary:
	var rows := []
	var keys := _turns.keys()
	keys.sort()
	for t in keys:
		for p in [SimConst.SENDER_SYSTEM, 0, 1]:
			var c := inputs_for(t, p)
			if c.size() > 0:
				var row := [t, p]
				row.append_array(Array(c))
				rows.append(row)
	return {
		"version": VERSION, "data_hash": data_hash, "config": config_to_dict(config),
		"final_turn": final_turn, "final_hash": final_hash, "turns": rows,
	}


static func from_dict(d: Dictionary) -> Recording:
	d = DataFiles.to_ints(d)
	var r := Recording.new()
	r.data_hash = d.get("data_hash", 0)
	r.config = config_from_dict(d["config"])
	r.final_turn = d.get("final_turn", 0)
	r.final_hash = d.get("final_hash", 0)
	for row in d["turns"]:
		r.add(row[0], row[1], PackedInt32Array(row.slice(2)))
	return r


func save(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(to_dict()))


static func load_file(path: String) -> Recording:
	return from_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func config_to_dict(c: MatchConfig) -> Dictionary:
	var d := {
		"seed_value": c.seed_value, "difficulty": c.difficulty, "solo": c.solo,
		"facility_bonus": Array(c.facility_bonus), "max_speed": Array(c.max_speed),
		"unit_meta_levels": Array(c.unit_meta_levels), "tutorial": c.tutorial,
		"relic_levels": Array(c.relic_levels),
	}
	# 오늘의 도전 (342 §1): 있을 때만 — 보통 판 녹화는 글자 하나 바뀌지 않는다
	if not c.modifiers.is_empty():
		d["modifiers"] = Array(c.modifiers)
	return d


static func config_from_dict(d: Dictionary) -> MatchConfig:
	var c := MatchConfig.new()
	c.seed_value = d["seed_value"]
	c.difficulty = d["difficulty"]
	c.solo = d["solo"]
	c.facility_bonus.assign(d["facility_bonus"])
	c.max_speed.assign(d["max_speed"])
	c.unit_meta_levels.assign(d["unit_meta_levels"])
	c.tutorial = d.get("tutorial", false) == true
	# 옛 녹화에는 없다 → 빈 값 (구현사항 151 §3)
	if d.get("relic_levels") is Array:
		c.relic_levels.assign(d["relic_levels"])
	# 오늘의 도전 수정자 (342 §1). 글자가 아닌 칸은 버린다 (서버 녹화는 VerifyReplay.check가 먼저 거른다)
	if d.get("modifiers") is Array:
		for m in d["modifiers"]:
			if m is String:
				c.modifiers.append(m)
	return c


## 이어 붙인 명령 배열 → 명령 5개씩
static func split(flat: PackedInt32Array) -> Array:
	var out := []
	var i := 0
	while i + Cmd.SIZE <= flat.size():
		out.append(flat.slice(i, i + Cmd.SIZE))
		i += Cmd.SIZE
	return out
