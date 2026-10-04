extends GutTest
## 구현사항 25 §6: 서버 매칭 (가짜 연결)

const CONFIG := {"seed_value": 9, "difficulty": 0, "solo": false, "facility_bonus": [3, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}

var mm: ServerMatchmaker
var conns: Array = []


func before_each() -> void:
	conns = []
	mm = ServerMatchmaker.new("ws://test/ws")
	mm.connection_factory = func() -> ServerConnection:
		var c := FakeServerConnection.new()
		conns.append(c)
		return c


func _conn() -> FakeServerConnection:
	return conns.back()


func test_find_random_without_account_registers_then_requests() -> void:
	mm.find_random(1)
	assert_eq(conns.size(), 1)
	assert_eq(_conn().url, "ws://test/ws")
	assert_eq(_conn().sent, [
		{"t": "hello", "version": ServerProtocol.logic_version(), "route": 1},
		{"t": "register"},
		{"t": "find_random", "difficulty": 1},
	])


## 37 §4: 판 값은 서버가 서버 프로필로 채운다. 요청에 meta가 없다
func test_match_requests_have_no_meta() -> void:
	mm.find_random(0)
	mm.create_room(1)
	mm.join_room("QWERTY")
	for m: Dictionary in _conn().sent:
		assert_false(m.has("meta"), str(m))


func test_find_random_with_account_logs_in() -> void:
	mm.accounts.save("ws://test/ws", "ABCDEFGHJK", "s3")
	mm.find_random(0)
	assert_eq(_conn().sent, [
		{"t": "hello", "version": ServerProtocol.logic_version(), "route": 1, "account_id": "ABCDEFGHJK", "secret": "s3"},
		{"t": "find_random", "difficulty": 0},
	])


func test_registered_saves_account() -> void:
	mm.find_random(0)
	_conn().push({"t": "welcome"})
	_conn().push({"t": "registered", "account_id": "QWERTYUPAS", "secret": "abc"})
	mm.advance(0.016)
	assert_eq(mm.accounts.creds("ws://test/ws"), {"account_id": "QWERTYUPAS", "secret": "abc"})


func test_auth_failed_clears_account_and_fails_once() -> void:
	watch_signals(mm)
	mm.accounts.save("ws://test/ws", "ABCDEFGHJK", "old")
	mm.find_random(0)
	_conn().push({"t": "error", "code": "AUTH_FAILED"})
	_conn().push({"t": "error", "code": "AUTH_REQUIRED"})
	mm.advance(0.016)
	assert_signal_emit_count(mm, "failed", 1)
	assert_signal_emitted_with_parameters(mm, "failed", ["AUTH_FAILED"])
	assert_eq(mm.accounts.creds("ws://test/ws"), {}, "다음 연결이 새로 등록한다")


func test_match_restricted_gives_minutes() -> void:
	watch_signals(mm)
	mm.find_random(0)
	_conn().push({"t": "error", "code": "MATCH_RESTRICTED", "seconds": 241})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["MATCH_RESTRICTED"])
	assert_eq(mm.fail_args, {"n": 5}, "올림 분")
	mm.find_random(0)
	_conn().push({"t": "error", "code": "ROOM_NOT_FOUND"})
	mm.advance(0.016)
	assert_eq(mm.fail_args, {}, "다른 실패는 빈 값")


func test_matched_gives_match_once() -> void:
	watch_signals(mm)
	mm.find_random(0)
	var c := _conn()
	c.push({"t": "welcome"})
	c.push({"t": "matched", "match_id": "m", "token": "x", "player": 1, "config": CONFIG, "delay": 3})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "matched", [1])
	var m := mm.take_match()
	assert_eq(m["player"], 1)
	assert_eq(m["delay"], 3)
	assert_eq(m["match_id"], "m", "재접속 정보용")
	assert_eq(m["token"], "x")
	assert_eq((m["config"] as MatchConfig).seed_value, 9)
	var tr: WebSocketTransport = m["transport"]
	assert_eq(tr.player_id, 1)
	assert_eq(tr.conn, c, "연결은 Transport가 가져간다")
	assert_eq(mm.take_match(), {})


func test_room_created_and_join() -> void:
	watch_signals(mm)
	mm.create_room(1)
	_conn().push({"t": "room_created", "code": "ABCDEF"})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "room_created", ["ABCDEF"])
	mm.join_room("QWERTY")
	assert_eq(conns.size(), 1, "열린 연결을 다시 쓴다")
	assert_eq(_conn().sent.back(), {"t": "join_room", "code": "QWERTY"})


func test_error_fails() -> void:
	watch_signals(mm)
	mm.join_room("ABCDEF")
	_conn().push({"t": "error", "code": "ROOM_NOT_FOUND"})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["ROOM_NOT_FOUND"])


func test_unreachable_server_fails() -> void:
	watch_signals(mm)
	mm.find_random(0)
	_conn().simulate_close()
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["SERVER_UNREACHABLE"])
	mm.find_random(0)
	assert_eq(conns.size(), 2, "닫힌 연결 대신 새로 연다")


func test_cancel_sends_cancel_and_closes() -> void:
	mm.find_random(0)
	var old := _conn()
	mm.cancel()
	assert_eq(old.sent.back(), {"t": "cancel"})
	assert_true(old.is_closed(), "취소하면 연결을 닫는다 (25 §6)")
	assert_null(mm.conn)


## 6a 최종 리뷰 중요 4: 취소 직후 다시 요청해도 옛 연결의 늦은 matched는 판이 되지 않는다
func test_request_after_cancel_uses_new_connection() -> void:
	watch_signals(mm)
	mm.create_room(0)
	var old := _conn()
	mm.cancel()
	mm.join_room("ABCDEF")
	assert_eq(conns.size(), 2, "새 연결")
	assert_eq(_conn().sent[0]["t"], "hello")
	assert_eq(_conn().sent.back()["t"], "join_room")
	old.push({"t": "matched", "match_id": "old", "token": "x", "player": 0, "config": CONFIG, "delay": 3})
	mm.advance(0.016)
	assert_signal_not_emitted(mm, "matched")
	assert_eq(mm.take_match(), {})


func test_cancel_without_connection_is_silent() -> void:
	watch_signals(mm)
	mm.cancel()
	mm.find_random(0)
	mm.cancel()
	mm.advance(0.016)
	assert_signal_not_emitted(mm, "failed")


func test_base_matchmaker_has_no_match() -> void:
	assert_eq(FakeMatchmaker.new().take_match(), {})


func test_messages_after_matched_go_to_transport() -> void:
	mm.find_random(0)
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 0, "config": CONFIG, "delay": 3})
	_conn().push({"t": "turn", "p": 1, "n": 0, "c": []})
	mm.advance(0.016)
	var tr: WebSocketTransport = mm.take_match()["transport"]
	assert_eq(tr.poll(), [Transport.turn_msg(1, 0, PackedInt32Array())], "같은 묶음에 온 동료 입력을 잃지 않는다")


## 6b-2 최종 리뷰 I1: AUTH_FAILED 뒤 로그인 안 된 연결을 다시 쓰지 않는다
func test_auth_failed_drops_connection_and_next_request_registers() -> void:
	mm.accounts.save("ws://test/ws", "ABCDEFGHJK", "old")
	mm.find_random(0)
	var old := _conn()
	old.push({"t": "error", "code": "AUTH_FAILED"})
	old.push({"t": "error", "code": "AUTH_REQUIRED"})
	mm.advance(0.016)
	assert_true(old.is_closed())
	mm.find_random(0)
	assert_eq(conns.size(), 2, "새 연결")
	assert_eq(_conn().sent.map(func(m: Dictionary) -> String: return m["t"]), ["hello", "register", "find_random"])


## 248 §7-2: redirect → 그 노드로 새로 붙어 같은 요청을 hop·ticket과 다시
func test_redirect_reconnects_to_node_with_hop_and_ticket() -> void:
	mm.accounts.save("ws://test/ws", "ABCDEFGHJK", "s3")
	mm.find_random(1)
	var first := _conn()
	first.push({"t": "welcome", "node": "n1"})
	first.push({"t": "redirect", "node": "n2", "ticket": "T1"})
	mm.advance(0.016)
	assert_true(first.is_closed())
	assert_eq(conns.size(), 2)
	assert_eq(_conn().url, "ws://test/ws/n/n2")
	assert_eq(_conn().sent, [
		{"t": "hello", "version": ServerProtocol.logic_version(), "route": 1, "account_id": "ABCDEFGHJK", "secret": "s3"},
		{"t": "find_random", "difficulty": 1, "hop": 1, "ticket": "T1"},
	])
	_conn().push({"t": "welcome", "node": "n2"})
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 0, "config": CONFIG, "delay": 3})
	mm.advance(0.016)
	assert_eq(mm.take_match()["node"], "n2", "판 노드")


func test_matched_node_from_message_or_empty() -> void:
	mm.find_random(0)
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 0, "config": CONFIG, "delay": 3,
		"node": "n3"})
	mm.advance(0.016)
	assert_eq(mm.take_match()["node"], "n3")
	mm.find_random(0)
	_conn().push({"t": "welcome"})
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 0, "config": CONFIG, "delay": 3})
	mm.advance(0.016)
	assert_eq(mm.take_match()["node"], "", "한 대 서버")


func test_redirect_without_ticket_and_hop_limit() -> void:
	watch_signals(mm)
	mm.join_room("QWERTY")
	for i in ServerMatchmaker.MAX_HOPS:
		_conn().push({"t": "redirect", "node": "n%d" % i})
		mm.advance(0.016)
		assert_eq(_conn().sent.back(), {"t": "join_room", "code": "QWERTY", "hop": i + 1})
	_conn().push({"t": "redirect", "node": "n9"})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["SERVER_UNREACHABLE"])
	assert_eq(conns.size(), ServerMatchmaker.MAX_HOPS + 1, "한도를 넘으면 더 붙지 않는다")


func test_redirect_after_cancel_is_ignored() -> void:
	mm.find_random(0)
	var c := _conn()
	mm.cancel()
	c.push({"t": "redirect", "node": "n2"})
	mm.advance(0.016)
	assert_eq(conns.size(), 1)


func test_unreachable_node_falls_back_to_gateway_once() -> void:
	watch_signals(mm)
	mm.find_random(0)
	_conn().push({"t": "redirect", "node": "n2", "ticket": "T"})
	mm.advance(0.016)
	_conn().fake_opened = false
	_conn().simulate_close()
	mm.advance(0.016)
	assert_eq(conns.size(), 3)
	assert_eq(_conn().url, "ws://test/ws", "게이트웨이로")
	assert_eq(_conn().sent.back(), {"t": "find_random", "difficulty": 0, "hop": 2}, "ticket 없이")
	assert_signal_not_emitted(mm, "failed")
	_conn().simulate_close()
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["SERVER_UNREACHABLE"])


func test_draining_error_fails_with_code() -> void:
	watch_signals(mm)
	mm.create_room(0)
	_conn().push({"t": "error", "code": "DRAINING"})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["DRAINING"])
	assert_ne(tr("DRAINING"), "DRAINING", "글자가 있다")
	assert_null(mm.conn, "드레인하는 노드 연결은 버린다")


## 287 §6: 요청이 너무 잦음 — 실패 글을 보이고 연결을 버린다
func test_rate_limited_fails_and_drops_connection() -> void:
	watch_signals(mm)
	mm.find_random(0)
	_conn().push({"t": "error", "code": "RATE_LIMITED"})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["RATE_LIMITED"])
	assert_ne(tr("RATE_LIMITED"), "RATE_LIMITED", "글자가 있다")
	assert_null(mm.conn)


## 248 §8-1: 드레인이 기다리던 방을 닫으면 방장에게 ROOM_CLOSED — 다시 만들기는 새 연결(게이트웨이)로
func test_room_closed_by_drain_fails_and_next_room_uses_gateway() -> void:
	watch_signals(mm)
	mm.create_room(0)
	_conn().push({"t": "room_created", "code": "ABCDEF"})
	mm.advance(0.016)
	_conn().push({"t": "error", "code": "ROOM_CLOSED"})
	mm.advance(0.016)
	assert_signal_emitted_with_parameters(mm, "failed", ["ROOM_CLOSED"])
	assert_ne(tr("ROOM_CLOSED"), "ROOM_CLOSED", "글자가 있다")
	var before := conns.size()
	mm.create_room(0)
	assert_eq(conns.size(), before + 1, "새 연결")
	assert_eq(_conn().url, "ws://test/ws")


func test_draining_push_drops_idle_connection() -> void:
	mm.find_random(0)
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 0, "config": CONFIG, "delay": 3})
	mm.advance(0.016)
	mm.take_match()
	mm.find_random(0)
	var c := _conn()
	mm.cancel()
	assert_true(c.is_closed())
	mm.find_random(0)
	var idle := _conn()
	idle.push({"t": "error", "code": "ROOM_NOT_FOUND"})
	mm.advance(0.016)
	idle.push({"t": "draining"})
	mm.advance(0.016)
	assert_true(idle.is_closed(), "쉬는 연결은 버린다")
	mm.find_random(0)
	assert_ne(_conn(), idle, "다음 요청은 새 연결")


## 272 §3-3·§4-4: matched.names → names·take_match().names (자리 순서), 이상한 값은 {}
func test_matched_names() -> void:
	mm.find_random(0)
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 1, "config": CONFIG, "delay": 3,
		"names": [{"a": 3.0, "n": 4.0, "num": 482.0}, {"a": -1, "n": 0, "num": 1}]})
	mm.advance(0.016)
	assert_eq(mm.names, [{"a": 3, "n": 4, "num": 482}, {}])
	assert_eq(mm.partner_name(1), {"a": 3, "n": 4, "num": 482})
	assert_eq(mm.partner_name(0), {}, "모양이 틀리면 {}")
	assert_eq(mm.take_match()["names"], [{"a": 3, "n": 4, "num": 482}, {}])


func test_matched_without_names_from_old_server() -> void:
	mm.find_random(0)
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 0, "config": CONFIG, "delay": 3})
	mm.advance(0.016)
	assert_eq(mm.take_match()["names"], [{}, {}])
