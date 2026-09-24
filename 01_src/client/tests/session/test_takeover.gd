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


func test_disconnect_inserts_system_command_and_continues_alone() -> void:
	_run(10)
	d[2][0].cut(1)
	var t := _a().turn
	_a().take_events()
	_run(30, false)
	assert_gte(_a().turn, t + 29, "혼자 계속 진행")
	assert_true(_types(_a().take_events()).has(SimConst.Ev.CONTROL_CHANGED))
	assert_eq(_a().sim.state.players[1].controlled_by, 0)
	assert_eq(_a().recording.inputs_for(t, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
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
	var t := _a().turn
	var wait := TestSim.defs().rules.reconnect_wait_ms / 50
	for i in wait + 5:
		_a().advance(0.05)
	assert_true(_a().is_abandoned(1))
	assert_true(_a().sim.state.players[1].abandoned)
	assert_eq(_a().recording.inputs_for(t + wait, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1))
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
	var sys := _a().recording.inputs_for(t, SimConst.SENDER_SYSTEM)
	assert_eq(sys.slice(Cmd.SIZE, Cmd.SIZE * 2), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1))


func test_peer_left_while_connected_abandons() -> void:
	_run(10)
	var t := _a().turn
	d[2][0].peer_left.emit(1)
	_run(20, false)
	assert_gte(_a().turn, t + 19, "동료 입력 없이 진행")
	assert_true(_a().sim.state.players[1].abandoned)
	assert_eq(_a().sim.state.players[1].controlled_by, 0)
	assert_eq(_a().recording.inputs_for(t, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_ABANDONED, -1, 1))


func test_peer_left_ignored_for_self_and_after_end() -> void:
	_run(5)
	d[2][0].peer_left.emit(0)
	_run(3, false)
	assert_false(_a().is_abandoned(0))
	_a().sim.state.outcome = SimConst.Outcome.WIN
	d[2][0].peer_left.emit(1)
	assert_false(_a().is_abandoned(1), "판이 끝난 뒤에는 무시")
