class_name WaveSystem
extends RefCounted
## 웨이브 진행 (요구사항 01 §3). 같은 구성이 두 루프에 동시에 스폰된다.
## 루프가 하나인 혼자 하기 맵은 한 루프에 두 줄로 스폰된다 (구현사항 75).


static func start_wave(state: MatchState, defs: Defs, number: int) -> void:
	var w := defs.waves[number - 1]
	var wv := state.wave
	wv.number = number
	wv.elapsed = 0
	wv.next = 0
	wv.is_boss = w.is_boss
	var sched: Array[PackedInt32Array] = []
	var extra := maxi(0, SimConst.SPAWN_STREAMS - defs.map.loop_paths.size())
	var limit := defs.rules.normal_wave_ticks
	for ei in w.entries.size():
		var e: Dictionary = w.entries[ei]
		var half := maxi(1, int(e["interval_ticks"]) / 2)
		for i in e["count"]:
			var t: int = e["delay_ticks"] + i * e["interval_ticks"]
			sched.append(PackedInt32Array([t, ei, i, e["enemy_index"]]))
			# 루프가 줄 수보다 적으면 같은 적을 반 간격 늦게 더 낸다 → 적 수는 협동과 같다
			for k in extra:
				var t2 := t + (k + 1) * half
				# 일반 웨이브는 제한 시간 안에 (넘으면 다음 웨이브가 스케줄을 바꿔 적이 빠진다, 7u 리뷰 I-1)
				if not w.is_boss and t < limit:
					t2 = mini(t2, limit - 1)
				sched.append(PackedInt32Array([t2, ei, i, e["enemy_index"]]))
	sched.sort_custom(_schedule_less)
	wv.schedule = sched
	state.emit(SimConst.Ev.WAVE_STARTED, {"wave": number, "boss": w.is_boss})


static func _schedule_less(x: PackedInt32Array, y: PackedInt32Array) -> bool:
	for k in 3:
		if x[k] != y[k]:
			return x[k] < y[k]
	return false


## 틱 처리 2단계: 첫 웨이브 시작, 이번 틱 스폰, 경과 틱 증가
static func spawn_step(state: MatchState, defs: Defs) -> void:
	if state.wave.number == 0:
		start_wave(state, defs, 1)
	var wv := state.wave
	var hp_bp := defs.waves[wv.number - 1].hp_bp
	while wv.next < wv.schedule.size() and wv.schedule[wv.next][0] <= wv.elapsed:
		var edef := defs.enemies[wv.schedule[wv.next][3]]
		for loop_id in defs.map.loop_paths.size():
			# 튜토리얼: 동료가 첫 슬롯을 돌리기 전엔 동료 루프(1)는 비운다 (구현사항 97 최종 리뷰 I-1)
			if state.tutorial and loop_id == 1 and state.players[1].spin_count == 0:
				continue
			spawn_enemy(state, defs, edef, loop_id, hp_bp)
		wv.next += 1
	wv.elapsed += 1


## wave_number < 0 이면 현재 웨이브. 분열 자식은 부모의 웨이브 번호·진행도를 넘긴다.
static func spawn_enemy(state: MatchState, defs: Defs, edef: EnemyDef, loop_id: int, wave_hp_bp: int, wave_number: int = -1, progress: int = 0) -> EnemyState:
	var e := EnemyState.new()
	e.id = state.next_entity_id
	state.next_entity_id += 1
	e.def = edef
	e.loop_id = loop_id
	e.progress = progress
	e.wave_number = wave_number if wave_number >= 0 else state.wave.number
	var diff_bp: int = defs.rules.difficulty_hp_bp[state.difficulty]
	var hp := SimConst.ceil_div(SimConst.ceil_div(edef.max_hp * wave_hp_bp, SimConst.BP) * diff_bp, SimConst.BP)
	# 협동 판 배율 (285 §2): 정해진 웨이브부터, 보스 웨이브(분열·소환으로 생긴 적 포함)는 보스 배율. 10000이면 그대로 곱하지 않는다
	if e.wave_number >= state.mode_hp_from_wave and e.wave_number <= defs.waves.size():
		var mode_bp := state.mode_boss_hp_bp if defs.waves[e.wave_number - 1].is_boss else state.mode_hp_bp
		if mode_bp != SimConst.BP:
			hp = SimConst.ceil_div(hp * mode_bp, SimConst.BP)
	e.hp = hp
	e.max_hp = hp
	EnemyOps.init_gimmick(e)
	state.enemies.append(e)
	state.emit(SimConst.Ev.ENEMY_SPAWNED, {"enemy_id": e.id, "def_id": edef.id, "loop": loop_id})
	return e


## 틱 처리 7단계 일부: 웨이브 종료 판정. 승리/보스 시간 초과는 state.outcome에 기록한다.
static func check_end(state: MatchState, defs: Defs) -> void:
	var wv := state.wave
	var r := defs.rules
	var done_spawning := wv.next >= wv.schedule.size()
	if wv.is_boss:
		var boss_alive := false
		for e in state.enemies:
			if e.def.is_boss:
				boss_alive = true
				break
		if done_spawning and not boss_alive:
			var fast := wv.elapsed <= r.boss_fast_kill_ticks
			if fast:
				state.fast_boss_kills += 1
			state.emit(SimConst.Ev.BOSS_CLEARED, {"wave": wv.number, "fast": fast})
			if wv.number >= r.wave_count:
				state.outcome = SimConst.Outcome.WIN
			else:
				start_wave(state, defs, wv.number + 1)
		elif wv.elapsed >= state.boss_time_limit_ticks:
			state.outcome = SimConst.Outcome.LOSE_BOSS_TIMEOUT
		return
	var alive_from_wave := false
	for e in state.enemies:
		if e.wave_number == wv.number:
			alive_from_wave = true
			break
	if wv.elapsed >= r.normal_wave_ticks or (done_spawning and not alive_from_wave):
		start_wave(state, defs, wv.number + 1)
