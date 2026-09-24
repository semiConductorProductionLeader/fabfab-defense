extends GutTest
## 구현사항 11 §5·§6: 끊김 → 이어받기 → 포기 / 재접속 → 따라잡기

var d: Array  # [a, b, transports]


func before_each() -> void:
	var cfg := TestSim.config(8, false)
	cfg.facility_bonus = [100000, 100000]  # 판이 끝나지 않게
	var tr := LoopbackPairTransport.create_pair()
	var a := LockstepDriver.new()
	var b := LockstepDriver.new()
	a.init(cfg, TestSim.defs(), 0, tr[0], 2)
	b.init(cfg, TestSim.defs(), 1, tr[1], 2)
	d = [a, b, tr]


func _run(turns: int, both: bool = true) -> void:
	for i in turns:
		d[0].advance(0.05)
		if both:
			d[1].advance(0.05)
			d[0].advance(0.0)


func _a() -> LockstepDriver:
	return d[0]


func _types(events: Array) -> Array:
	return events.map(func(e: Dictionary) -> int: return e["type"])


## 시스템 명령 cmd가 들어간 턴 (없으면 −1)
func _system_turn(drv: LockstepDriver, cmd: PackedInt32Array, upto: int = 400) -> int:
	for tt in upto:
		var sys := drv.recording.inputs_for(tt, SimConst.SENDER_SYSTEM)
		for i in range(0, sys.size(), Cmd.SIZE):
			if sys.slice(i, i + Cmd.SIZE) == cmd:
				return tt
	return -1


func test_disconnect_inserts_system_command_and_continues_alone() -> void:
	_run(10)
	d[2][0].cut(1)
	var t := _a().turn
	_a().take_events()
	_run(30, false)
	assert_gte(_a().turn, t + 29, "혼자 계속 진행")
	assert_true(_types(_a().take_events()).has(SimConst.Ev.CONTROL_CHANGED))
	assert_eq(_a().sim.state.players[1].controlled_by, 0)
	# 끊김 턴 X = max(다음 턴, 받은 동료 입력 마지막 턴 + 1) (27 §5)
	var x := _system_turn(_a(), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	assert_between(x, t, t + _a().delay_turns + 1)
	# 동료 구역을 조작할 수 있다
	var u := _a().sim.state.new_unit(TestSim.defs().unit_by_id["silicon"], 1)
	_a().sim.state.players[1].bench[0] = u
	_a().submit(Cmd.make(Cmd.PLACE, 0, 1, 0, TestSim.defs().map.zone_tiles[1][0]))
	_run(5, false)
	assert_eq(u.tile, TestSim.defs().map.zone_tiles[1][0])


func test_inputs_after_disconnect_ignored() -> void:
	_run(5)
	# 동료가 끊기기 직전에 미래 턴 입력을 보냈다
	# (EMOTE는 구역 조작 권한과 무관해서 Sim이 거르지 않는다 → 드라이버가 걸러야 한다)
	var t := _a().turn
	d[2][1].send_turn(t + 5, Cmd.make(Cmd.EMOTE, 1, -1, 4))
	d[2][0].cut(1)
	_a().take_events()
	_run(20, false)
	assert_false(_types(_a().take_events()).has(SimConst.Ev.EMOTE))
	assert_eq(_a().recording.inputs_for(t + 5, 1).size(), 0)


func test_abandon_after_wait() -> void:
	_run(3)
	d[2][0].cut(1)
	var wait := TestSim.defs().rules.reconnect_wait_ms / 50
	for i in wait + 10:
		_a().advance(0.05)
	assert_true(_a().is_abandoned(1))
	assert_true(_a().sim.state.players[1].abandoned)
	var x := _system_turn(_a(), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1), wait + 20)
	assert_eq(_system_turn(_a(), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1), wait + 20), x + wait, "끊김 턴 X + 대기 턴")
	d[2][0].restore(1)
	_run(3, false)
	assert_eq(_a().sim.state.players[1].controlled_by, 0, "포기 뒤 재접속은 무시")
	assert_eq(_a().reconnect_seconds_left(1), -1)


func test_reconnect_seconds_left() -> void:
	assert_eq(_a().reconnect_seconds_left(1), -1)
	d[2][0].cut(1)
	assert_eq(_a().reconnect_seconds_left(1), 60)
	for i in 21:
		_a().advance(0.05)
	assert_eq(_a().reconnect_seconds_left(1), 59)


func test_rejoin_matches_host() -> void:
	d[0].submit(Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	_run(40)
	d[2][0].cut(1)
	_a().submit(Cmd.make(Cmd.PICK_SLOT, 0, 1, 2))  # 이어받은 구역의 슬롯 결과를 대신 고른다
	_run(50, false)
	d[2][0].restore(1)
	var snap := _a().snapshot_for_rejoin()
	assert_eq(snap["resume_turn"], _a().turn)
	var b2 := LockstepDriver.new()
	b2.rejoin(JSON.parse_string(JSON.stringify(snap)), TestSim.defs(), 1, d[2][1])
	assert_eq(b2.turn, _a().turn)
	d[1] = b2
	_run(100)
	assert_gt(_a().hashes_compared, 3)
	assert_false(_a().desynced or b2.desynced)
	assert_eq(b2.sim.compute_hash(), _a().sim.compute_hash())
	assert_eq(_a().sim.state.players[1].controlled_by, 1, "구역을 돌려받음")
	# 돌아온 동료의 입력이 다시 반영된다
	b2.submit(Cmd.make(Cmd.EMOTE, 1, -1, 3))
	_run(5)
	assert_eq(b2.sim.compute_hash(), _a().sim.compute_hash())
	assert_eq(b2.kills, _a().kills)


func test_quick_cut_restore_with_latency_stays_in_sync() -> void:
	# 지연 중인 동료 메시지가 끊김 뒤에 도착해도 재접속 뒤 입력으로 쓰지 않는다
	var cfg := TestSim.config(8, false)
	cfg.facility_bonus = [100000, 100000]
	var tr := LoopbackPairTransport.create_pair(3)
	var a := LockstepDriver.new()
	var b := LockstepDriver.new()
	a.init(cfg, TestSim.defs(), 0, tr[0], 2)
	b.init(cfg, TestSim.defs(), 1, tr[1], 2)
	d = [a, b, tr]
	_run(30)
	b.submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	_run(1)
	tr[0].cut(1)
	tr[0].restore(1)
	var b2 := LockstepDriver.new()
	b2.rejoin(JSON.parse_string(JSON.stringify(a.snapshot_for_rejoin())), TestSim.defs(), 1, tr[1])
	d[1] = b2
	_run(100)
	assert_gt(a.hashes_compared, 3)
	assert_false(a.desynced or b2.desynced)
	assert_eq(b2.sim.compute_hash(), a.sim.compute_hash())



# ── 구현사항 25 §6: 서버의 peer_left = 바로 포기 ──

func test_peer_left_abandons_next_turn() -> void:
	_run(10)
	var t := _a().turn
	d[2][0].cut(1)  # 동료 입력이 더 오지 않는다 (cut은 peer_disconnected도 낸다 → 아래는 끊김 대기 중 peer_left)
	d[2][0].peer_left.emit(1)
	_run(5, false)
	assert_true(_a().is_abandoned(1))
	assert_eq(_a().reconnect_seconds_left(1), -1, "재접속 대기 없음")
	assert_true(_a().sim.state.players[1].abandoned)
	var x := _system_turn(_a(), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	assert_gte(x, t)
	assert_eq(_system_turn(_a(), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1)), x, "끊김 턴과 같은 턴에 포기")


func test_peer_left_while_connected_abandons() -> void:
	_run(10)
	var t := _a().turn
	var last: int = d[1].turn - 1 + d[1].delay_turns  # b가 보낸 마지막 입력 턴 (실행 전에 turn + D까지 보냈다)
	d[2][0].peer_left.emit(1)
	assert_true(_a().is_abandoned(1), "화면 알림은 바로")
	_run(20, false)
	assert_gte(_a().turn, t + 19, "동료 입력 없이 진행")
	assert_true(_a().sim.state.players[1].abandoned)
	assert_eq(_a().sim.state.players[1].controlled_by, 0)
	# 포기 턴 = max(다음 턴, 받은 동료 입력의 마지막 턴 + 1) (11 §5)
	assert_eq(_a().recording.inputs_for(last + 1, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1))
	for tt in range(t, last + 1):
		assert_eq(_a().recording.inputs_for(tt, SimConst.SENDER_SYSTEM), PackedInt32Array(), "포기 전 턴 %d" % tt)


## 6a 최종 리뷰 심각 1: 떠난 동료가 앞서 실행하고 해시까지 보냈으면, 그 턴들을 동료 입력으로 실행해야 한다
func test_peer_left_after_partner_ran_ahead_keeps_sync() -> void:
	_a().halt_on_desync = false
	# a는 턴 17까지(다음 18), b는 턴 19까지 실행해 해시(턴 19)를 보낸다. b는 a가 아직 안 한 턴에 명령을 넣는다
	while _a().turn < 18:
		_run(1)
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	for i in 10:
		if d[1].turn >= 20:
			break
		d[1].advance(0.05)
	assert_eq(d[1].turn, 20, "b가 앞서 턴 19 해시를 보냈다")
	var a_turn := _a().turn
	d[2][0].peer_left.emit(1)
	_run(10, false)
	var spin_turn := -1
	for tt in 40:
		if _a().recording.inputs_for(tt, 1).size() > 0:
			spin_turn = tt
	assert_gte(spin_turn, a_turn, "a가 아직 실행하지 않은 턴의 명령을 받아 실행했다")
	assert_gte(_a().hashes_compared, 1, "턴 19 해시를 비교했다")
	assert_false(_a().desynced, "가짜 desync 없음")
	assert_eq(_a().recording.inputs_for(spin_turn, 1), Cmd.make(Cmd.SPIN_SLOT, 1, 1), "떠난 동료의 입력을 썼다")
	assert_true(_a().sim.state.players[1].abandoned)


func test_peer_left_ignored_for_self_and_after_end() -> void:
	_run(5)
	d[2][0].peer_left.emit(0)
	_run(3, false)
	assert_false(_a().is_abandoned(0))
	_a().sim.state.outcome = SimConst.Outcome.WIN
	d[2][0].peer_left.emit(1)
	assert_false(_a().is_abandoned(1), "판이 끝난 뒤에는 무시")


## 서버 Transport는 poll 도중에 peer_left를 낸다. 같은 묶음에 온 동료 입력(peer_left 앞)까지 쓰고 포기해야 한다
func test_peer_left_in_same_batch_as_inputs_over_server_transport() -> void:
	var conn := FakeServerConnection.new()
	var ws := WebSocketTransport.new(conn, 0)
	var a := LockstepDriver.new()
	a.init(TestSim.config(8, false), TestSim.defs(), 0, ws, 2)
	# 서버가 되돌려 준 내 입력과 동료 입력 (턴 0…5), 그 뒤 peer_left
	for n in 6:
		conn.push({"t": "turn", "p": 0, "n": n, "c": []})
		conn.push({"t": "turn", "p": 1, "n": n, "c": [9, 1, -1, 1, 0] if n == 4 else []})
	conn.push({"t": "peer_left", "player": 1})
	for i in 10:
		a.advance(0.05)
		for n in range(6 + i, 8 + i):
			conn.push({"t": "turn", "p": 0, "n": n, "c": []})
	assert_gte(a.turn, 8)
	assert_eq(a.recording.inputs_for(4, 1), PackedInt32Array([9, 1, -1, 1, 0]), "peer_left 앞 입력을 썼다")
	assert_eq(a.recording.inputs_for(6, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1), "포기 턴 = 마지막 입력 턴 + 1")


# ── 구현사항 27 §5: 재접속 (6b-1) ──

## 6a 심각 1과 같은 문제가 끊김에도: 동료가 앞서 실행해 해시를 보낸 뒤 끊기면 그 턴들은 동료 입력으로 실행
func test_disconnect_after_partner_ran_ahead_keeps_sync() -> void:
	_a().halt_on_desync = false
	while _a().turn < 18:
		_run(1)
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	for i in 10:
		if d[1].turn >= 20:
			break
		d[1].advance(0.05)
	assert_eq(d[1].turn, 20, "b가 앞서 턴 19 해시를 보냈다")
	var a_turn := _a().turn
	d[2][0].peer_disconnected.emit(1)
	_run(10, false)
	assert_gte(_a().hashes_compared, 1, "턴 19 해시를 비교했다")
	assert_false(_a().desynced, "가짜 desync 없음")
	var x := _system_turn(_a(), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	assert_gt(x, a_turn, "끊김 턴은 받은 동료 입력 뒤")
	assert_true(_a().reconnect_seconds_left(1) > 0)


## 서버 Transport는 poll 도중 신호를 낸다: 같은 묶음의 앞선 동료 입력까지 쓰고 끊김
func test_disconnect_in_same_batch_as_inputs_over_server_transport() -> void:
	var conn := FakeServerConnection.new()
	var ws := WebSocketTransport.new(conn, 0)
	var a := LockstepDriver.new()
	a.init(TestSim.config(8, false), TestSim.defs(), 0, ws, 2)
	for n in 6:
		conn.push({"t": "turn", "p": 0, "n": n, "c": []})
		conn.push({"t": "turn", "p": 1, "n": n, "c": [9, 1, -1, 1, 0] if n == 4 else []})
	conn.push({"t": "peer_disconnected", "player": 1})
	for i in 10:
		a.advance(0.05)
		for n in range(6 + i, 8 + i):
			conn.push({"t": "turn", "p": 0, "n": n, "c": []})
	assert_gte(a.turn, 8)
	assert_eq(a.recording.inputs_for(4, 1), PackedInt32Array([9, 1, -1, 1, 0]), "끊김 앞 입력을 썼다")
	assert_eq(a.recording.inputs_for(6, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))


## 끊김 턴 X보다 앞에서 재접속: R = X, X 전 동료 입력은 스냅샷 pending으로 넘어간다
func test_reconnect_before_disconnect_turn_stays_in_sync() -> void:
	_run(20)
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	_run(1)
	d[1].advance(0.05)  # b가 한 턴 더 앞서 입력을 보냈다
	# 서버의 순서 약속: b의 입력이 끊김 알림보다 먼저 온다 → 신호 뒤 a가 한 번 poll해서 모두 받는다
	d[2][0].peer_disconnected.emit(1)
	d[2][0].peer_reconnected.emit(1)
	_a().advance(0.05)
	var snap := _a().snapshot_for_rejoin()
	assert_false(snap.is_empty())
	assert_gt(snap["rejoin_turn"], snap["resume_turn"], "R = X > 스냅샷 때의 다음 턴")
	var b2 := LockstepDriver.new()
	b2.rejoin(JSON.parse_string(JSON.stringify(snap)), TestSim.defs(), 1, d[2][1])
	d[1] = b2
	_run(80)
	assert_gt(_a().hashes_compared, 2, "재접속 뒤 해시 비교")
	assert_gt(b2.hashes_compared, 2)
	assert_false(_a().desynced or b2.desynced)
	assert_eq(_system_turn(_a(), Cmd.make(Cmd.PLAYER_RECONNECTED, -1, 1)), snap["rejoin_turn"])
	assert_eq(_a().recording.inputs_for(snap["rejoin_turn"] - 2, 1), b2.recording.inputs_for(snap["rejoin_turn"] - 2, 1),
		"R 전 동료 입력을 둘 다 썼다")


## 판이 끝난 뒤의 재접속도 스냅샷을 만든다 (돌아온 쪽이 결과를 본다)
func test_reconnect_after_end_still_snapshots() -> void:
	_run(10)
	d[2][0].cut(1)
	_run(3, false)
	_a().sim.state.outcome = SimConst.Outcome.WIN
	d[2][0].restore(1)
	_a().advance(0.05)
	var snap := _a().snapshot_for_rejoin()
	assert_false(snap.is_empty())
	assert_eq(snap["resume_turn"], _a().turn)


## 서버가 포기를 정하는 Transport: 대기 시간이 지나도 스스로 포기하지 않고 peer_left를 기다린다
func test_server_decides_abandon() -> void:
	d[2][0].server_decides_abandon = true
	_run(3)
	d[2][0].cut(1)
	var wait := TestSim.defs().rules.reconnect_wait_ms / 50
	for i in wait + 20:
		_a().advance(0.05)
	assert_false(_a().is_abandoned(1), "서버의 peer_left 전에는 포기하지 않는다")
	assert_eq(_a().reconnect_seconds_left(1), 0, "남은 시간은 0에서 멈춘다")
	d[2][0].peer_left.emit(1)
	_a().advance(0.05)
	assert_true(_a().is_abandoned(1))
	_run(3, false)
	assert_true(_a().sim.state.players[1].abandoned)


## 서버 Transport: 끊김·재접속 신호, 스냅샷을 서버로 보낸다
func test_server_transport_reconnect_sends_snapshot() -> void:
	var conn := FakeServerConnection.new()
	var ws := WebSocketTransport.new(conn, 0)
	assert_true(ws.server_decides_abandon)
	var a := LockstepDriver.new()
	a.init(TestSim.config(8, false), TestSim.defs(), 0, ws, 2)
	for n in 4:
		conn.push({"t": "turn", "p": 0, "n": n, "c": []})
		conn.push({"t": "turn", "p": 1, "n": n, "c": []})
	a.advance(0.05)
	conn.push({"t": "peer_disconnected", "player": 1})
	conn.push({"t": "peer_reconnected", "player": 1})
	a.advance(0.05)
	var snaps := conn.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "snapshot")
	assert_eq(snaps.size(), 1)
	assert_eq(snaps[0]["data"]["rejoin_turn"], a.snapshot_for_rejoin()["rejoin_turn"])


## 시스템 명령 cmd가 들어간 모든 턴
func _system_turns(drv: LockstepDriver, cmd: PackedInt32Array, upto: int = 600) -> Array:
	var out := []
	for tt in upto:
		var sys := drv.recording.inputs_for(tt, SimConst.SENDER_SYSTEM)
		for i in range(0, sys.size(), Cmd.SIZE):
			if sys.slice(i, i + Cmd.SIZE) == cmd:
				out.append(tt)
	return out


## 같은 턴에서 두 쪽 상태 해시가 같다
func _assert_same_state(b2: LockstepDriver) -> void:
	for i in 10:
		if b2.turn == _a().turn:
			break
		if b2.turn < _a().turn:
			b2.advance(0.05)
		else:
			_a().advance(0.05)
	assert_eq(b2.turn, _a().turn)
	assert_eq(b2.sim.compute_hash(), _a().sim.compute_hash())


func _rejoin_b(snap: Dictionary) -> LockstepDriver:
	var b2 := LockstepDriver.new()
	b2.rejoin(JSON.parse_string(JSON.stringify(snap)), TestSim.defs(), 1, d[2][1])
	d[1] = b2
	return b2


## 최종 리뷰 I1: 돌아오던 연결이 스냅샷을 받기 전에 또 끊김 → 서버가 다시 peer_disconnected.
## 남은 쪽은 멈추지 않고 다시 혼자 진행하고, 다음 재접속에 새 스냅샷으로 맞춘다
func test_drop_again_before_return_continues_and_resyncs() -> void:
	_run(20)
	d[2][0].cut(1)
	_run(10, false)
	d[2][0].restore(1)
	_a().advance(0.05)
	var r1: int = _a().snapshot_for_rejoin()["rejoin_turn"]
	d[2][0].cut(1)
	var t := _a().turn
	_run(30, false)
	assert_gte(_a().turn, t + 25, "다시 혼자 진행 (R에서 멈추지 않는다)")
	var disc := _system_turns(_a(), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	assert_eq(disc.size(), 2)
	assert_gte(disc[1], r1, "두 번째 끊김은 재접속 턴 R 뒤")
	d[2][0].restore(1)
	_a().advance(0.05)
	var b2 := _rejoin_b(_a().snapshot_for_rejoin())
	_run(80)
	assert_gt(b2.hashes_compared, 2)
	assert_false(_a().desynced or b2.desynced)
	_assert_same_state(b2)
	assert_eq(_a().sim.state.players[1].controlled_by, 1)


## 같은 경우인데 끊김·재접속·끊김이 한 poll 묶음에 오고, 재접속이 끊김 턴 X 전이다 (R = X > 지금 턴).
## 두 번째 끊김을 잃으면 R에서 멈추고, R 앞에 넣으면 갈라진다
func test_drop_again_when_reconnect_turn_is_ahead_stays_in_sync() -> void:
	_run(20)
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	_run(1)
	d[1].advance(0.05)
	d[1].advance(0.05)  # b가 두 턴 앞서 입력을 보냈다
	d[2][0].peer_disconnected.emit(1)
	d[2][0].peer_reconnected.emit(1)
	d[2][0].peer_disconnected.emit(1)
	var turn_before := _a().turn
	_a().advance(0.05)  # 순서 약속: 신호 전에 보낸 b 입력을 이 poll에서 받는다
	var r1: int = _a().snapshot_for_rejoin()["rejoin_turn"]
	assert_gt(r1, turn_before, "R이 지금 턴보다 앞선 경우")
	# 신호를 다시 보내는 cut 없이 b를 멈춘다: 한 묶음의 두 번째 끊김만으로 다시 혼자 진행해야 한다
	var t := _a().turn
	_run(30, false)
	assert_gte(_a().turn, t + 25, "두 번째 끊김으로 다시 혼자 진행")
	var disc := _system_turns(_a(), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	assert_eq(disc.size(), 2)
	assert_gte(disc[1], r1, "두 번째 끊김은 R 뒤")
	d[2][0].restore(1)
	_a().advance(0.05)
	var b2 := _rejoin_b(_a().snapshot_for_rejoin())
	_run(80)
	assert_gt(b2.hashes_compared, 2)
	assert_false(_a().desynced or b2.desynced)
	_assert_same_state(b2)
