class_name LockstepDriver
extends RefCounted
## 락스텝 드라이버 (구현사항 11 §4). 턴마다 두 플레이어의 입력을 모아 Sim을 진행한다.
## 2단계 LocalSession(3단계에서 지움)과 같은 공개 API를 가진다. 혼자 하기는 LocalTransport + 지연 0.

signal desync(turn: int, mine: int, theirs: int)

const TURN_USEC := 50000
const MAX_TURNS_PER_FRAME := 4
## 해시 교환 주기 (턴)
const HASH_INTERVAL := 20
## 이 시간 이상 멈추면 "동료 기다리는 중"
const WAIT_NOTICE_USEC := 1000000
## 비교하지 못한 해시를 이만큼 오래된 것부터 버린다 (턴)
const HASH_KEEP_TURNS := 2000

var sim: Simulation
var local_player := 0
## 판 전체 처치 수 (결과 화면)
var kills := 0
## 다음에 실행할 턴
var turn := 0
var delay_turns := 0
var transport: Transport
## 실행한 턴의 입력 기록. 최종 해시는 finalize_recording()에서 채운다
var recording: Recording
var desynced := false
var desync_turn := -1
## 비교한 해시 수 (테스트·디버그)
var hashes_compared := 0
## desync를 보면 더 진행하지 않는다 (개발 빌드)
var halt_on_desync := OS.is_debug_build()

var _defs: Defs
var _solo := false
var _acc_usec := 0
var _stall_usec := 0
var _queue: Array = []
var _events: Array = []
## 적 id → 마지막 턴 시작 때 진행도
var _prev := {}
## turn → {player: PackedInt32Array}
var _inputs := {}
## turn → Array[PackedInt32Array] 시스템 명령
var _system := {}
var _next_send := 0
## 플레이어가 이 턴부터 다시 필요하다 (재접속)
var _required_from: Array[int] = [0, 0]
## 끊김 턴 X (−1 = 연결됨). X 전까지는 받은 입력을 쓴다 (구현사항 27 §5)
var _disc_turn: Array[int] = [-1, -1]
## 받았지만 아직 정하지 않은 신호 [종류, 플레이어], 받은 순서대로. 이번 poll 묶음의 입력을 다 모은 뒤 정한다.
## 끊김·재접속·끊김이 한 묶음에 와도 하나도 잃지 않게 순서대로 둔다 (6b-1 최종 리뷰 I1)
var _signals: Array = []
## 대기 시간이 지나 스스로 포기했다 (서버 판이 아닐 때)
var _timed_out: Array[bool] = [false, false]
var _abandoned: Array[bool] = [false, false]
## 서버가 알린 나감의 포기 턴 A (구현사항 11 §5). −1 = 없음. A 전까지는 받은 입력을 쓴다
var _left_at: Array[int] = [-1, -1]
var _wait_turns := 1200
var _my_hashes := {}
var _peer_hashes := {}
var _snapshot := {}


func init(config: MatchConfig, defs: Defs, p_local_player: int, p_transport: Transport, p_delay_turns: int) -> void:
	_setup(config, defs, p_local_player, p_transport, p_delay_turns)
	_send_empty_until(p_delay_turns)


## 재접속 (구현사항 11 §6): 스냅샷의 녹화를 빠르게 재생해 따라잡은 뒤 합류한다.
func rejoin(snapshot: Dictionary, defs: Defs, p_local_player: int, p_transport: Transport) -> void:
	var rec := Recording.from_dict(snapshot["recording"])
	_setup(rec.config, defs, p_local_player, p_transport, snapshot["delay"])
	var ev := []
	for t in rec.final_turn:
		execute_turn(sim, rec.commands_for(t), ev)
		for e in ev:
			if e["type"] == SimConst.Ev.ENEMY_KILLED:
				kills += 1
		ev.clear()
	recording = rec
	turn = snapshot["resume_turn"]
	for row in snapshot["pending"]:
		_store_input(row[0], row[1], PackedInt32Array(row.slice(2)))
	for row in snapshot["system"]:
		_add_system(row[0], PackedInt32Array(row.slice(1)))
	# R 전 내 입력은 pending에 있다. R부터 빈 입력으로 합류 (시작 지연과 같다)
	_next_send = snapshot.get("rejoin_turn", turn)
	_send_empty_until(_next_send + delay_turns)


## 다시 도전 (339 §4): 그림자 Sim(RetryKeeper)이 서 있는 턴 p_turn에서 이어 둔다. Sim은 새로 만들지 않고 받은 것을 쓴다.
## rec = 판 녹화를 p_turn에서 자른 것 (Recording.prefix) — 이어서 실행하는 턴이 그 뒤에 붙는다. 처치 수는 그림자가 센 값
func resume_at(p_sim: Simulation, rec: Recording, p_turn: int, p_kills: int, defs: Defs, p_local_player: int,
		p_transport: Transport, p_delay: int) -> void:
	_setup(rec.config, defs, p_local_player, p_transport, p_delay, p_sim)
	recording = rec
	turn = p_turn
	kills = p_kills
	# 재접속 끝과 같다: 이 턴부터 빈 입력으로 지연만큼 채운다
	_next_send = p_turn
	_send_empty_until(p_turn + delay_turns)


## 한 턴 = 턴을 시작할 때의 speed × turn_ticks_per_speed만큼 step_tick. 명령은 첫 틱에만 (구현사항 11 §2, 211 §2).
static func execute_turn(p_sim: Simulation, commands: Array, events_out: Array) -> void:
	var n := p_sim.state.speed * p_sim.defs.rules.turn_ticks_per_speed
	for i in n:
		if p_sim.state.outcome != SimConst.Outcome.NONE:
			return
		p_sim.step_tick(commands if i == 0 else [])
		events_out.append_array(p_sim.state.events)


## 다음에 보낼 턴 입력에 담는다. 보낸 사람은 이 기기의 플레이어로 고정한다.
func submit(cmd: PackedInt32Array) -> void:
	var c := cmd.duplicate()
	if c.size() == Cmd.SIZE:
		c[1] = local_player
		_queue.append(c)


func advance(delta_sec: float) -> int:
	if _stopped():
		# 더 진행하지 않지만 늦게 온 상대 해시(마지막 해시 포함)는 계속 비교한다
		_collect(true)
		return 0
	var usec := int(round(delta_sec * 1000000.0))
	_acc_usec += usec
	var turns := 0
	var stalled := false
	while _acc_usec >= TURN_USEC and turns < MAX_TURNS_PER_FRAME:
		_send_local()
		_collect()
		if not _ready(turn):
			stalled = true
			break
		_acc_usec -= TURN_USEC
		turns += 1
		_stall_usec = 0
		_run_turn()
		if _stopped():
			_acc_usec = 0
			break
	if stalled:
		_stall_usec += usec
		_acc_usec = mini(_acc_usec, TURN_USEC)
	elif _acc_usec >= TURN_USEC:
		_acc_usec %= TURN_USEC
	return turns


func alpha() -> float:
	return float(mini(_acc_usec, TURN_USEC - 1)) / TURN_USEC


func take_events() -> Array:
	var out := _events
	_events = []
	return out


func prev_progress(e: EnemyState) -> int:
	return _prev.get(e.id, e.progress)


## 미니카의 턴 앞 진행 (345 §5). 차 id는 적 id와 같은 번호 줄이라 겹치지 않는다
func prev_car_progress(c: CarState) -> int:
	return _prev.get(c.id, c.progress)


func is_waiting() -> bool:
	return _stall_usec >= WAIT_NOTICE_USEC


## 끊긴 플레이어의 재접속 대기 남은 초 (올림). 끊기지 않았으면 −1
func reconnect_seconds_left(p: int) -> int:
	_resolve_pending()
	if _disc_turn[p] < 0:
		return -1
	var left := maxi(0, _disc_turn[p] + _wait_turns - turn)
	return SimConst.ceil_div(left, SimConst.TICKS_PER_SEC) if left > 0 else 0


func is_abandoned(p: int) -> bool:
	return _abandoned[p]


## 녹화에 지금까지 실행한 턴 수와 현재 해시를 채워 돌려준다.
func finalize_recording() -> Recording:
	recording.final_turn = turn
	recording.final_hash = sim.compute_hash()
	return recording


## 마지막 재접속 처리 때 만든 스냅샷 (구현사항 11 §6). 없으면 빈 딕셔너리
func snapshot_for_rejoin() -> Dictionary:
	_resolve_pending()
	return _snapshot


# ── 내부 ────────────────────────────────────────────────────

## p_sim이 있으면 새 Sim 대신 그것을 쓴다 (다시 도전, 339 §4)
func _setup(config: MatchConfig, defs: Defs, p_local_player: int, p_transport: Transport, p_delay: int,
		p_sim: Simulation = null) -> void:
	_defs = defs
	if p_sim != null:
		sim = p_sim
	else:
		sim = Simulation.new()
		sim.init(config, defs)
	local_player = p_local_player
	transport = p_transport
	delay_turns = p_delay
	_solo = config.solo
	_wait_turns = defs.rules.reconnect_wait_ms / SimConst.TICK_MS
	recording = Recording.new()
	recording.config = config
	transport.peer_disconnected.connect(_on_peer_disconnected)
	transport.peer_reconnected.connect(_on_peer_reconnected)
	transport.peer_left.connect(_on_peer_left)


func _stopped() -> bool:
	return sim.state.outcome != SimConst.Outcome.NONE or (desynced and halt_on_desync)


func _send_empty_until(end_turn: int) -> void:
	while _next_send < end_turn:
		transport.send_turn(_next_send, PackedInt32Array())
		_next_send += 1


func _send_local() -> void:
	while _next_send <= turn + delay_turns:
		var flat := PackedInt32Array()
		for c in _queue:
			flat.append_array(c)
		_queue = []
		transport.send_turn(_next_send, flat)
		_next_send += 1


func _collect(hashes_only: bool = false) -> void:
	for m in transport.poll():
		if m["kind"] == "turn":
			if hashes_only:
				continue
			_store_input(m["turn"], m["player_id"], m["commands"])
		elif m["kind"] == "hash" and m["player_id"] != local_player:
			_peer_hashes[m["turn"]] = m["hash"]
			_check_hash(m["turn"])
	_resolve_pending()


## 같은 (턴, 플레이어)는 처음 것만 쓴다. 이미 지난 턴은 버린다.
func _store_input(t: int, p: int, commands: PackedInt32Array) -> void:
	if t < turn or p < 0 or p >= SimConst.PLAYER_COUNT:
		return
	var row: Dictionary = _inputs.get_or_add(t, {})
	if not row.has(p):
		row[p] = commands


## 턴 t에 플레이어 p의 입력이 필요한가 (구현사항 11 §4 필요한 플레이어)
func _needs(p: int, t: int) -> bool:
	if p == local_player:
		return true
	if _solo:
		return false
	if _left_at[p] >= 0:
		return t < _left_at[p] and t >= _required_from[p]
	if _abandoned[p]:
		return false
	if _disc_turn[p] >= 0:
		return t < _disc_turn[p] and t >= _required_from[p]
	return t >= _required_from[p]


func _ready(t: int) -> bool:
	var row: Dictionary = _inputs.get(t, {})
	for p in SimConst.PLAYER_COUNT:
		if _needs(p, t) and not row.has(p):
			return false
	return true


func _add_system(t: int, cmd: PackedInt32Array) -> void:
	_system.get_or_add(t, []).append(cmd)


func _run_turn() -> void:
	var st := sim.state
	_check_abandon()
	var cmds := []
	var sys_flat := PackedInt32Array()
	for c in _system.get(turn, []):
		cmds.append(c)
		sys_flat.append_array(c)
	recording.add(turn, SimConst.SENDER_SYSTEM, sys_flat)
	var row: Dictionary = _inputs.get(turn, {})
	for p in SimConst.PLAYER_COUNT:
		if _needs(p, turn) and row.has(p):
			var flat: PackedInt32Array = row[p]
			recording.add(turn, p, flat)
			cmds.append_array(Recording.split(flat))
	_inputs.erase(turn)
	_system.erase(turn)
	_prev.clear()
	for e in st.enemies:
		_prev[e.id] = e.progress
	for c in st.cars:
		_prev[c.id] = c.progress
	var start := _events.size()
	execute_turn(sim, cmds, _events)
	for i in range(start, _events.size()):
		if _events[i]["type"] == SimConst.Ev.ENEMY_KILLED:
			kills += 1
	turn += 1
	if turn % HASH_INTERVAL == 0 or st.outcome != SimConst.Outcome.NONE:
		var h := sim.compute_hash()
		_my_hashes[turn - 1] = h
		_my_hashes.erase(turn - 1 - HASH_KEEP_TURNS)
		_peer_hashes.erase(turn - 1 - HASH_KEEP_TURNS)
		transport.send_hash(turn - 1, h)
		_check_hash(turn - 1)


func _check_hash(t: int) -> void:
	if not (_my_hashes.has(t) and _peer_hashes.has(t)):
		return
	var mine: int = _my_hashes[t]
	var theirs: int = _peer_hashes[t]
	_my_hashes.erase(t)
	_peer_hashes.erase(t)
	hashes_compared += 1
	if mine == theirs or desynced:
		return
	desynced = true
	desync_turn = t
	printerr("DESYNC turn %d: mine %d, theirs %d" % [t, mine, theirs])
	if OS.is_debug_build():
		var d := finalize_recording().to_dict()
		d["desync"] = {"turn": t, "mine": mine, "theirs": theirs, "local_player": local_player}
		var f := FileAccess.open("user://desync_%d_p%d.json" % [t, local_player], FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(d))
	desync.emit(t, mine, theirs)


# ── 이어받기 (구현사항 11 §5) ───────────────────────────────

func _check_abandon() -> void:
	if transport.server_decides_abandon:
		return
	for p in SimConst.PLAYER_COUNT:
		if _disc_turn[p] >= 0 and turn - _disc_turn[p] >= _wait_turns:
			_disc_turn[p] = -1
			_abandoned[p] = true
			_timed_out[p] = true
			_add_system(turn, Cmd.make(Cmd.PLAYER_ABANDONED, SimConst.SENDER_SYSTEM, p))


func _on_peer_disconnected(p: int) -> void:
	if _solo or p == local_player or p < 0 or p >= SimConst.PLAYER_COUNT:
		return
	_signals.append(["disc", p])


## 서버가 알린 나감 (구현사항 11 §5, 25 §6): 재접속 대기 없이 포기.
## 순서 약속 덕분에 p의 입력은 모두 와 있다. p가 앞서 실행한 턴은 p의 입력으로 실행해야 하므로
## 포기 턴은 _collect가 이번 poll 묶음을 다 모은 뒤 _resolve_pending에서 정한다.
func _on_peer_left(p: int) -> void:
	if _solo or p == local_player or p < 0 or p >= SimConst.PLAYER_COUNT:
		return
	if _abandoned[p] or sim.state.outcome != SimConst.Outcome.NONE:
		return
	_abandoned[p] = true
	_signals.append(["left", p])


func _on_peer_reconnected(p: int) -> void:
	if _solo or p == local_player or p < 0 or p >= SimConst.PLAYER_COUNT or _abandoned[p]:
		return
	_signals.append(["reco", p])


## 받은 신호를 받은 순서대로 정한다 (27 §5, 11 §5).
func _resolve_pending() -> void:
	var sigs := _signals
	_signals = []
	for sg: Array in sigs:
		var p: int = sg[1]
		match sg[0]:
			"disc":
				# peer_left가 같은 묶음 뒤에 있어도 끊김은 먼저 정한다 (예전 순서: 끊김 → 재접속 → 나감)
				if _timed_out[p] or _left_at[p] >= 0 or _disc_turn[p] >= 0:
					continue
				# 끊김 턴 X = max(다음 턴, 받은 p 입력 마지막 턴 + 1): p가 앞서 실행한 턴은 p 입력으로.
				# 재접속 뒤 다시 끊겨도 X ≥ 재접속 턴 R이다 (돌아오는 쪽은 R 전 입력을 보내지 않는다)
				var x := _after_last_input(p)
				_disc_turn[p] = x
				_add_system(x, Cmd.make(Cmd.PLAYER_DISCONNECTED, SimConst.SENDER_SYSTEM, p))
			"reco":
				if not _abandoned[p] and _disc_turn[p] >= 0:
					_reconnect(p)
			"left":
				if _left_at[p] >= 0:
					continue
				var at := _after_last_input(p)
				_disc_turn[p] = -1
				_left_at[p] = at
				_add_system(at, Cmd.make(Cmd.PLAYER_ABANDONED, SimConst.SENDER_SYSTEM, p))


## max(다음 턴, 받아 둔 p 입력의 마지막 턴 + 1)
func _after_last_input(p: int) -> int:
	var at := turn
	for t in _inputs:
		if (_inputs[t] as Dictionary).has(p):
			at = maxi(at, t + 1)
	return at


## 재접속 턴 R = max(다음 턴, X). R부터 p 입력을 다시 기다리고 스냅샷을 보낸다 (27 §5).
## 판이 끝났어도 스냅샷은 만든다 (돌아온 쪽이 재생해서 결과를 본다).
func _reconnect(p: int) -> void:
	var r := maxi(turn, _disc_turn[p])
	_disc_turn[p] = -1
	if sim.state.outcome == SimConst.Outcome.NONE:
		# 앞으로 모든 턴에 p가 필요하다: [turn, R)는 받아 둔 옛 입력(X 전), R부터는 돌아온 쪽의 새 입력
		_required_from[p] = turn
		# 옛 p 입력은 모두 X 전이고 R ≥ X라 지울 것이 없다. 이 신호와 같은 묶음으로 온 입력은
		# 돌아온 쪽의 새 입력이다 (ReplayTransport) — 지우면 멈춘다
		_add_system(r, Cmd.make(Cmd.PLAYER_RECONNECTED, SimConst.SENDER_SYSTEM, p))
	_snapshot = _make_snapshot(r)
	transport.send_snapshot(_snapshot)


func _make_snapshot(rejoin_turn: int) -> Dictionary:
	var rec := Recording.from_dict(finalize_recording().to_dict())
	var pending := []
	var keys := _inputs.keys()
	keys.sort()
	for t in keys:
		for p in SimConst.PLAYER_COUNT:
			if (_inputs[t] as Dictionary).has(p):
				var r := [t, p]
				r.append_array(Array(_inputs[t][p]))
				pending.append(r)
	var system := []
	var sys_keys := _system.keys()
	sys_keys.sort()
	for t in sys_keys:
		for c in _system[t]:
			var row := [t]
			row.append_array(Array(c))
			system.append(row)
	return {
		"recording": rec.to_dict(), "resume_turn": turn, "rejoin_turn": rejoin_turn, "delay": delay_turns,
		"pending": pending, "system": system,
	}
