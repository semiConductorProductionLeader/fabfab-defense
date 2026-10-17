extends GutTest
## 구현사항 11 §3: Transport 3종

var _events := []


func _on_disc(p: int) -> void:
	_events.append(["disc", p])


func _on_back(p: int) -> void:
	_events.append(["back", p])


func before_each() -> void:
	_events = []


func _watch(t: RefCounted) -> void:
	t.peer_disconnected.connect(_on_disc)
	t.peer_reconnected.connect(_on_back)


func _turns(msgs: Array) -> Array:
	return msgs.filter(func(m: Dictionary) -> bool: return m["kind"] == "turn")


func test_local_echoes_turn_and_hash() -> void:
	var t := LocalTransport.new(0)
	t.send_turn(3, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	t.send_hash(19, 777)
	var got := t.poll()
	assert_eq(got.size(), 2)
	assert_eq(got[0], {"kind": "turn", "player_id": 0, "turn": 3, "commands": Cmd.make(Cmd.SPIN_SLOT, 0, 0)})
	assert_eq(got[1], {"kind": "hash", "player_id": 0, "turn": 19, "hash": 777})
	assert_eq(t.poll().size(), 0)


func test_pair_delivers_to_both_ends() -> void:
	var pair := LoopbackPairTransport.create_pair()
	pair[0].send_turn(0, PackedInt32Array())
	pair[1].send_turn(0, Cmd.make(Cmd.EMOTE, 1, -1, 2))
	var a: Array = pair[0].poll()
	var b: Array = pair[1].poll()
	assert_eq(a.size(), 2)
	assert_eq(b.size(), 2)
	assert_eq(a.map(func(m: Dictionary) -> int: return m["player_id"]), [0, 1])


func test_pair_latency_polls() -> void:
	var pair := LoopbackPairTransport.create_pair(2)
	pair[0].send_turn(0, PackedInt32Array())
	assert_eq(pair[1].poll().size(), 0)
	assert_eq(pair[1].poll().size(), 0)
	assert_eq(pair[1].poll().size(), 1)


func test_pair_shuffle_keeps_all_messages() -> void:
	var pair := LoopbackPairTransport.create_pair(0, 42)
	for i in 20:
		pair[0].send_turn(i, PackedInt32Array())
	var got: Array = pair[1].poll()
	var turns := got.map(func(m: Dictionary) -> int: return m["turn"])
	var sorted_turns := turns.duplicate()
	sorted_turns.sort()
	assert_eq(sorted_turns, range(20))
	assert_ne(turns, range(20), "순서가 섞인다")


func test_pair_cut_emits_and_drops() -> void:
	var pair := LoopbackPairTransport.create_pair()
	_watch(pair[0])
	pair[0].cut(1)
	assert_eq(_events, [["disc", 1]])
	pair[1].send_turn(0, PackedInt32Array())
	pair[0].send_turn(0, PackedInt32Array())
	assert_eq(_turns(pair[0].poll()).map(func(m: Dictionary) -> int: return m["player_id"]), [0], "끊긴 쪽 입력은 안 온다")
	assert_eq(pair[1].poll().size(), 0, "끊긴 쪽은 아무것도 못 받는다")


func test_pair_restore_emits_reconnected() -> void:
	var pair := LoopbackPairTransport.create_pair()
	_watch(pair[0])
	pair[0].cut(1)
	pair[0].send_turn(5, PackedInt32Array())
	pair[0].restore(1)
	assert_eq(_events, [["disc", 1], ["back", 1]])
	assert_eq(pair[1].poll().size(), 0, "끊긴 동안 쌓인 것은 버린다")
	pair[0].send_turn(6, PackedInt32Array())
	assert_eq(pair[1].poll().size(), 1)


func _rec() -> Recording:
	var rec := Recording.new()
	rec.config = TestSim.config(1, false)
	rec.add(1, 1, Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	rec.add(1, 0, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	rec.final_turn = 3
	return rec


func test_replay_sends_partner_input_for_sent_turn() -> void:
	var t := ReplayTransport.new(_rec(), 0)
	t.send_turn(0, PackedInt32Array())
	var got := t.poll()
	assert_eq(got.size(), 2, "내 입력 되돌림 + 동료 입력")
	t.send_turn(1, PackedInt32Array())
	var partner := _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
	assert_eq(partner[0]["commands"], Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	t.send_turn(10, PackedInt32Array())
	partner = _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
	assert_eq(partner[0]["turn"], 10)
	assert_eq(partner[0]["commands"].size(), 0, "녹화 뒤에는 빈 입력")


func test_replay_local_player_one_gets_player_zero_inputs() -> void:
	var t := ReplayTransport.new(_rec(), 1)
	t.send_turn(1, PackedInt32Array())
	var partner := _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 0)
	assert_eq(partner[0]["commands"], Cmd.make(Cmd.SPIN_SLOT, 0, 0))


func test_replay_latency_and_loss() -> void:
	var t := ReplayTransport.new(_rec(), 0)
	t.latency_polls = 2
	t.loss_bp = 10000
	t.send_turn(0, PackedInt32Array())
	var partner_count := 0
	for i in 6:
		for m in t.poll():
			if m["player_id"] == 1:
				partner_count += 1
				assert_eq(i, 4, "손실이면 지연이 두 배 (poll 2 + 2번을 건너뛴 뒤)")
	assert_eq(partner_count, 1)


func test_replay_disconnect_reconnect_signals() -> void:
	var t := ReplayTransport.new(_rec(), 0)
	t.disconnect_at_turn = 2
	t.reconnect_at_turn = 4
	_watch(t)
	for turn in 6:
		t.send_turn(turn, PackedInt32Array())
		var partner := _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
		var want: int = {2: 0, 3: 0, 4: 3}.get(turn, 1)
		assert_eq(partner.size(), want, "turn %d (재접속 때 끊긴 동안의 턴은 빈 입력으로 채운다)" % turn)
	assert_eq(_events, [["disc", 1], ["back", 1]])


## 97 §2: 붙잡는 동안 동료는 빈 입력, 풀면 녹화를 붙잡은 턴만큼 늦춰 튼다
func test_replay_hold_partner() -> void:
	var t := ReplayTransport.new(_rec(), 0)
	t.hold_partner = true
	for turn in 3:
		t.send_turn(turn, PackedInt32Array())
		var p := _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
		assert_eq(p[0]["turn"], turn)
		assert_eq(p[0]["commands"].size(), 0, "붙잡는 중")
	t.hold_partner = false
	t.send_turn(3, PackedInt32Array())
	t.send_turn(4, PackedInt32Array())
	var p := _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
	assert_eq(p[0]["turn"], 3)
	assert_eq(p[0]["commands"], _rec().inputs_for(0, 1), "녹화 턴 0이 내 턴 3에")
	assert_eq(p[1]["commands"], _rec().inputs_for(1, 1))


## 329 리뷰 고침: 받은 데이터 판에서는 녹화 대신 live_partner가 동료 입력을 낸다 (보낸 사람은 동료로)
func test_replay_live_partner_replaces_recording() -> void:
	var t := ReplayTransport.new(_rec(), 0)
	t.live_partner = func() -> Array: return [Cmd.make(Cmd.DRAW_CHIPS, 0, 0)]
	t.send_turn(1, PackedInt32Array())
	var p := _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
	assert_eq(p[0]["commands"], Cmd.make(Cmd.DRAW_CHIPS, 1, 0), "녹화(SPIN_SLOT) 대신, 보낸 사람 1")
	t.hold_partner = true
	t.send_turn(2, PackedInt32Array())
	p = _turns(t.poll()).filter(func(m: Dictionary) -> bool: return m["player_id"] == 1)
	assert_eq(p[0]["commands"].size(), 0, "붙잡는 중은 그대로 빈 입력")
