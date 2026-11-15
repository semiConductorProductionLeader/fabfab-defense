class_name VerifyReplay
extends RefCounted
## 녹화 재생 검증 (구현사항 37 §5). 서버가 tools/verify_replay.gd로 부른다.
## 형식이 틀린 녹화는 멈추지 않고 {error}를 돌려준다 (서버 입력이다).


## d = 정수로 바꾼 녹화 dict → {outcome, wave, fast_boss_kills, turns, final_hash, units} 또는 {error}.
## units = 자리별 쓴 유닛 id (213 §3).
## 판이 끝나면(outcome) 거기서 멈춘다. turns = 실제로 실행한 턴 수
static func run(defs: Defs, d: Dictionary) -> Dictionary:
	var err := check(d)
	if err != "":
		return {"error": err}
	var rec := Recording.from_dict(d)
	var sim := Simulation.new()
	sim.init(rec.config, defs)
	var ev := []
	var t := 0
	while t < rec.final_turn and sim.state.outcome == SimConst.Outcome.NONE:
		LockstepDriver.execute_turn(sim, rec.commands_for(t), ev)
		ev.clear()
		t += 1
	return {
		"outcome": sim.state.outcome, "wave": sim.state.wave.number, "fast_boss_kills": sim.state.fast_boss_kills,
		"turns": t, "final_hash": sim.compute_hash(), "units": MatchRewards.used_units(sim.state),
	}


## 형식 검사. 맞으면 ""
static func check(d: Dictionary) -> String:
	var c: Variant = d.get("config")
	if not c is Dictionary:
		return "config"
	for k in ["seed_value", "difficulty"]:
		if not c.get(k) is int:
			return "config." + k
	if not c.get("solo") is bool:
		return "config.solo"
	if c.has("tutorial") and not c["tutorial"] is bool:
		return "config.tutorial"
	for k in ["facility_bonus", "max_speed"]:
		if not _ints(c.get(k), SimConst.PLAYER_COUNT):
			return "config." + k
	if not _level_maps(c.get("unit_meta_levels")):
		return "config.unit_meta_levels"
	# 유물 레벨 (151 §3): 옛 녹화에는 없어도 된다
	if c.has("relic_levels") and not _level_maps(c["relic_levels"]):
		return "config.relic_levels"
	# 오늘의 도전 수정자 (342 §1): 없어도 된다. 있으면 이 앱이 아는 id만, 겹치지 않게 — 모르는 효과로는 재생할 수 없다
	if c.has("modifiers") and not _modifiers(c["modifiers"]):
		return "config.modifiers"
	if not d.get("final_turn") is int or d["final_turn"] < 0:
		return "final_turn"
	var turns: Variant = d.get("turns")
	if not turns is Array:
		return "turns"
	for row in turns:
		if not _ints(row, -1) or row.size() < 2 or (row.size() - 2) % Cmd.SIZE != 0:
			return "turns"
	return ""


## 아는 수정자 id 배열인가 (DailyRules, 겹침 없이 MAX_COUNT개까지)
static func _modifiers(v: Variant) -> bool:
	if not v is Array or v.size() > DailyRules.MAX_COUNT:
		return false
	var seen := {}
	for m in v:
		if not m is String or not DailyRules.known(m) or seen.has(m):
			return false
		seen[m] = true
	return true


## 모두 정수인 배열인가 (n ≥ 0이면 길이도)
static func _ints(v: Variant, n: int) -> bool:
	if not v is Array or (n >= 0 and v.size() != n):
		return false
	for x in v:
		if not x is int:
			return false
	return true


## 플레이어 수 길이의 [{문자열: 정수}] 배열인가
static func _level_maps(lv: Variant) -> bool:
	if not lv is Array or lv.size() != SimConst.PLAYER_COUNT:
		return false
	for m in lv:
		if not m is Dictionary:
			return false
		for k in m:
			if not k is String or not m[k] is int:
				return false
	return true
