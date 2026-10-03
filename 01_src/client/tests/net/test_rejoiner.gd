extends GutTest
## 구현사항 27 §6: 재접속 (가짜 연결)

const URL := "ws://test/ws"
const INFO := {"url": URL, "match_id": "m1", "token": "tok", "player": 1, "alive_at": 0}
const SNAP := {"resume_turn": 40, "rejoin_turn": 42}

var now := 0
var conns: Array = []
var r: Rejoiner


func before_each() -> void:
	now = 0
	conns = []
	r = Rejoiner.new()
	r.now_unix_fn = func() -> int: return now
	r.connection_factory = func() -> ServerConnection:
		var c := FakeServerConnection.new()
		conns.append(c)
		return c


func _conn() -> FakeServerConnection:
	return conns.back()


func test_start_sends_hello_and_rejoin() -> void:
	r.start(URL, INFO, 60)
	assert_eq(conns.size(), 1)
	assert_eq(_conn().url, URL)
	assert_eq(_conn().sent, [
		{"t": "hello", "version": ServerProtocol.logic_version()},
		{"t": "rejoin", "match_id": "m1", "token": "tok"},
	])


func test_rejoined_gives_transport_and_pending() -> void:
	watch_signals(r)
	var got := []
	r.rejoined.connect(func(res: Dictionary) -> void: got.append(res))
	r.start(URL, INFO, 60)
	var c := _conn()
	c.push({"t": "welcome"})
	c.push({"t": "rejoined", "player": 1, "delay": 3, "snapshot": SNAP})
	c.push({"t": "turn", "p": 0, "n": 42, "c": []})
	r.advance(0.016)
	assert_eq(got.size(), 1)
	var res: Dictionary = got[0]
	assert_eq(res["snapshot"], SNAP)
	assert_eq(res["player"], 1)
	assert_eq(res["delay"], 3)
	var tr: WebSocketTransport = res["transport"]
	assert_eq(tr.player_id, 1)
	assert_eq(tr.conn, c, "연결은 Transport가 가져간다")
	assert_eq(tr.poll(), [Transport.turn_msg(0, 42, PackedInt32Array())], "같은 묶음으로 온 뒤 메시지")
	assert_false(c.is_closed())
	r.advance(0.016)
	assert_signal_emit_count(r, "rejoined", 1)


func test_rejoin_failed_does_not_retry() -> void:
	watch_signals(r)
	r.start(URL, INFO, 60)
	_conn().push({"t": "error", "code": "REJOIN_FAILED"})
	r.advance(0.016)
	assert_signal_emitted_with_parameters(r, "failed", ["REJOIN_FAILED"])
	assert_true(_conn().is_closed())
	for i in 200:
		r.advance(0.05)
	assert_eq(conns.size(), 1)
	assert_signal_emit_count(r, "failed", 1)


func test_version_mismatch_fails() -> void:
	watch_signals(r)
	r.start(URL, INFO, 60)
	_conn().push({"t": "error", "code": "VERSION_MISMATCH"})
	r.advance(0.016)
	assert_signal_emitted_with_parameters(r, "failed", ["VERSION_MISMATCH"])


func test_closed_connection_retries_after_two_seconds() -> void:
	r.start(URL, INFO, 60)
	_conn().simulate_close()
	r.advance(0.016)
	r.advance(1.9)
	assert_eq(conns.size(), 1)
	r.advance(0.2)
	assert_eq(conns.size(), 2)
	assert_eq(_conn().sent.back(), {"t": "rejoin", "match_id": "m1", "token": "tok"})


func test_deadline_passed_fails() -> void:
	watch_signals(r)
	r.start(URL, INFO, 60)
	_conn().simulate_close()
	r.advance(0.016)
	now = 60
	r.advance(2.1)
	assert_signal_emitted_with_parameters(r, "failed", ["REJOIN_FAILED"])
	assert_eq(conns.size(), 1)


func test_cancel_closes_and_stays_quiet() -> void:
	watch_signals(r)
	r.start(URL, INFO, 60)
	var c := _conn()
	r.cancel()
	assert_true(c.is_closed())
	c.push({"t": "rejoined", "player": 1, "delay": 3, "snapshot": SNAP})
	r.advance(3.0)
	assert_signal_not_emitted(r, "rejoined")
	assert_signal_not_emitted(r, "failed")
	assert_eq(conns.size(), 1)


## 248 §7-4: 판 노드가 있으면 그 노드로 붙는다
func test_rejoin_goes_to_match_node() -> void:
	var info := INFO.duplicate()
	info["node"] = "n2"
	r.start(URL, info, 60)
	assert_eq(_conn().url, URL + "/n/n2")


## 272 §4-4: rejoined.names를 넘긴다 (없으면 [{}, {}])
func test_rejoined_names() -> void:
	var got := []
	r.rejoined.connect(func(res: Dictionary) -> void: got.append(res))
	r.start(URL, INFO, 60)
	_conn().push({"t": "rejoined", "player": 1, "delay": 3, "snapshot": SNAP, "names": [{"a": 1, "n": 2, "num": 3}, null]})
	r.advance(0.016)
	assert_eq(got[0]["names"], [{"a": 1, "n": 2, "num": 3}, {}])
