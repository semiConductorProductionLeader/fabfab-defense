extends GutTest
## 구현사항 25 §6: 서버 릴레이 Transport (가짜 연결)

var conn: FakeServerConnection
var t: WebSocketTransport


func before_each() -> void:
	conn = FakeServerConnection.new()
	t = WebSocketTransport.new(conn, 1)


func test_player_id() -> void:
	assert_eq(t.player_id, 1)


func test_send_turn_and_hash() -> void:
	t.send_turn(12, PackedInt32Array([1, 1, 0, 0, 0]))
	t.send_hash(19, 4000000000)
	assert_eq(conn.sent, [
		{"t": "turn", "n": 12, "c": [1, 1, 0, 0, 0]},
		{"t": "hash", "n": 19, "h": 4000000000},
	])


func test_poll_converts_relayed_messages() -> void:
	conn.push({"t": "turn", "p": 0, "n": 5, "c": [2, 0, 0, 1, 0]})
	conn.push({"t": "hash", "p": 0, "n": 19, "h": 123})
	conn.push({"t": "pong"})
	var got := t.poll()
	assert_eq(got.size(), 2)
	assert_eq(got[0], Transport.turn_msg(0, 5, PackedInt32Array([2, 0, 0, 1, 0])))
	assert_eq(got[1], Transport.hash_msg(0, 19, 123))
	assert_eq(t.poll(), [])


func test_peer_left_signal() -> void:
	watch_signals(t)
	conn.push({"t": "peer_left", "player": 0})
	t.poll()
	assert_signal_emitted_with_parameters(t, "peer_left", [0])


func test_closed_connection_is_lost_once() -> void:
	watch_signals(t)
	conn.push({"t": "turn", "p": 0, "n": 1, "c": []})
	conn.simulate_close()
	assert_eq(t.poll().size(), 1, "닫히기 전에 온 것은 받는다")
	t.poll()
	assert_signal_emit_count(t, "connection_lost", 1)


func test_leave_sends_then_closes_without_lost() -> void:
	watch_signals(t)
	t.leave()
	assert_eq(conn.sent.back(), {"t": "leave"})
	assert_true(conn.is_closed())
	t.poll()
	assert_signal_not_emitted(t, "connection_lost")


func test_close_is_not_lost() -> void:
	watch_signals(t)
	t.close()
	t.poll()
	assert_true(conn.is_closed())
	assert_signal_not_emitted(t, "connection_lost")


func test_peer_disconnected_and_reconnected_signals() -> void:
	watch_signals(t)
	conn.push({"t": "peer_disconnected", "player": 0})
	conn.push({"t": "peer_reconnected", "player": 0})
	t.poll()
	assert_signal_emitted_with_parameters(t, "peer_disconnected", [0])
	assert_signal_emitted_with_parameters(t, "peer_reconnected", [0])


func test_send_snapshot_message() -> void:
	conn.push({"t": "peer_reconnected", "player": 0, "n": 1})
	t.poll()
	t.send_snapshot({"resume_turn": 7})
	assert_eq(conn.sent.back(), {"t": "snapshot", "n": 1, "data": {"resume_turn": 7}})


func test_server_decides_abandon() -> void:
	assert_true(t.server_decides_abandon)


## 최종 리뷰 I1: 스냅샷에 받은 peer_reconnected 번호를 싣는다 (서버가 옛 스냅샷을 버린다)
func test_snapshot_carries_rejoin_number() -> void:
	conn.push({"t": "peer_reconnected", "player": 0, "n": 4})
	t.poll()
	t.send_snapshot({"resume_turn": 7})
	assert_eq(conn.sent.back(), {"t": "snapshot", "n": 4, "data": {"resume_turn": 7}})
