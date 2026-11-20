extends GutTest
## 구현사항 37 §7: 서버 메타 연결 (가짜 연결)

const URL := "ws://test/ws"

var accounts: AccountStore
var sm: ServerMeta
var conns: Array = []
var adopted: Array = []
var calls: Array = []


func before_each() -> void:
	conns = []
	adopted = []
	calls = []
	accounts = AccountStore.new()
	sm = ServerMeta.new(URL, accounts)
	sm.connection_factory = func() -> ServerConnection:
		var c := FakeServerConnection.new()
		conns.append(c)
		return c
	sm.adopted.connect(func(data: Dictionary, rev: int) -> void: adopted.append([data, rev]))


func _conn() -> FakeServerConnection:
	return conns.back()


func _types(c: FakeServerConnection) -> Array:
	return c.sent.map(func(m: Dictionary) -> String: return m["t"])


func _cb(ok: bool, m: Dictionary) -> void:
	calls.append([ok, m])


func _last_sent() -> Dictionary:
	return _conn().sent.back()


## 부팅: 연결·등록·profile_get → profile
func _boot() -> void:
	sm.start()
	sm.advance(0.016)
	_conn().push({"t": "welcome"})
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "profile", "rev": 1, "data": {"gold": 500}})
	sm.advance(0.016)


func test_start_connects_registers_and_gets_profile() -> void:
	sm.start()
	assert_eq(conns.size(), 0, "advance에서 연다")
	sm.advance(0.016)
	assert_eq(_conn().url, URL)
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"])
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "profile", "rev": 3, "data": {"gold": 9}})
	sm.advance(0.016)
	assert_eq(accounts.creds(URL), {"account_id": "ABCDEFGHJK", "secret": "s"})
	assert_eq(adopted, [[{"gold": 9}, 3]], "rev를 비교하지 않고 받는다")


func test_request_sends_meta_with_increasing_id_and_adopts_result() -> void:
	_boot()
	sm.request("box_open", {"box": "normal", "n": 1}, _cb)
	sm.advance(0.016)
	var m := _last_sent()
	assert_eq(m["t"], "meta")
	assert_eq(m["op"], "box_open")
	assert_eq(m["box"], "normal")
	assert_eq(m["n"], 1)
	var id: int = m["id"]
	_conn().push({"t": "meta_result", "id": id, "ok": true, "rev": 2, "data": {"gold": 1}, "items": [{"kind": "gold", "amount": 5}]})
	sm.advance(0.016)
	assert_eq(adopted.back(), [{"gold": 1}, 2])
	assert_eq(calls.size(), 1)
	assert_true(calls[0][0])
	assert_eq(calls[0][1]["items"], [{"kind": "gold", "amount": 5}])
	sm.request("unit_upgrade", {"unit": "cpu"}, _cb)
	sm.advance(0.016)
	assert_eq(_last_sent()["id"], id + 1)


func test_refused_result_calls_back_not_ok_and_still_adopts() -> void:
	_boot()
	sm.request("unit_upgrade", {"unit": "cpu"}, _cb)
	sm.advance(0.016)
	_conn().push({"t": "meta_result", "id": _last_sent()["id"], "ok": false, "code": "DENIED", "rev": 1, "data": {"gold": 500}})
	sm.advance(0.016)
	assert_eq(adopted.size(), 2)
	assert_false(calls[0][0])
	assert_eq(calls[0][1]["code"], "DENIED")


func test_one_request_at_a_time() -> void:
	_boot()
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.request("unit_upgrade", {"unit": "b"}, _cb)
	sm.advance(0.016)
	sm.advance(0.016)
	var metas: Array = _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta")
	assert_eq(metas.size(), 1, "응답 전에는 다음을 보내지 않는다")
	_conn().push({"t": "meta_result", "id": metas[0]["id"], "ok": true, "rev": 2, "data": {}})
	sm.advance(0.016)
	sm.advance(0.016)
	metas = _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta")
	assert_eq(metas.size(), 2)
	assert_eq(metas[1]["unit"], "b")


func test_request_before_boot_waits_for_profile() -> void:
	sm.start()
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.advance(0.016)
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"])
	_conn().push({"t": "profile", "rev": 1, "data": {}})
	sm.advance(0.016)
	assert_eq(_types(_conn()).back(), "meta")


func test_disconnect_fails_plain_request_and_gets_profile_again() -> void:
	_boot()
	sm.request("box_open", {"box": "normal", "n": 1}, _cb)
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	assert_eq(calls, [[false, {"code": "OFFLINE"}]], "상자는 다시 보내지 않는다")
	sm.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	assert_eq(conns.size(), 2)
	assert_eq(_types(_conn()).filter(func(t: String) -> bool: return t != "hello"), ["profile_get"], "서버에서 처리됐을 수 있으니 받아서 맞춘다")


func test_disconnect_resends_retry_request() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m1", "recording": {}, "forfeit": false}, _cb, true)
	sm.advance(0.016)
	var id: int = _last_sent()["id"]
	_conn().simulate_close()
	sm.advance(0.016)
	assert_eq(calls, [])
	sm.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	assert_eq(conns.size(), 2)
	var m := _last_sent()
	assert_eq(m["op"], "match_result")
	assert_eq(m["id"], id, "같은 요청")
	_conn().push({"t": "meta_result", "id": id, "ok": true, "rev": 3, "data": {}, "reward": {"gold": 10, "xp": 1}})
	sm.advance(0.016)
	assert_eq(calls.size(), 1)
	assert_true(calls[0][0])


func test_timeout_is_handled_like_disconnect() -> void:
	_boot()
	sm.request("box_open", {"box": "normal", "n": 1}, _cb)
	sm.advance(0.016)
	var c := _conn()
	sm.advance(ServerMeta.REQUEST_TIMEOUT_MS / 1000.0 - 1.0)
	assert_eq(calls, [])
	sm.advance(1.1)
	assert_true(c.is_closed())
	assert_eq(calls, [[false, {"code": "OFFLINE"}]])


func test_match_result_waits_longer() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m1", "recording": {}, "forfeit": false}, _cb, true)
	sm.advance(0.016)
	var c := _conn()
	sm.advance(ServerMeta.REQUEST_TIMEOUT_MS / 1000.0 + 1.0)
	assert_false(c.is_closed(), "재생 검증을 기다린다")
	sm.advance(ServerMeta.RESULT_TIMEOUT_MS / 1000.0)
	assert_true(c.is_closed())
	assert_eq(calls, [], "retry는 다시 보낸다")


func test_auth_failed_clears_account_and_registers_again() -> void:
	accounts.save(URL, "OLDACCOUNT", "bad")
	sm.start()
	sm.advance(0.016)
	assert_eq(_conn().sent[0]["account_id"], "OLDACCOUNT")
	_conn().push({"t": "error", "code": "AUTH_FAILED"})
	_conn().push({"t": "error", "code": "AUTH_REQUIRED"})
	sm.advance(0.016)
	assert_eq(accounts.creds(URL), {})
	assert_true(conns[0].is_closed())
	sm.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	assert_eq(conns.size(), 2)
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"])


func test_auth_failed_keeps_plain_request_queued() -> void:
	accounts.save(URL, "OLDACCOUNT", "bad")
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.advance(0.016)
	_conn().push({"t": "error", "code": "AUTH_FAILED"})
	sm.advance(0.016)
	assert_eq(calls, [], "서버가 처리하지 않았다")
	sm.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	assert_eq(_types(_conn()), ["hello", "register", "meta"])


## 287 §6: 요청이 너무 잦아 서버가 닫는다 — 끊김과 같게 (연결 버림·간격 늘림, 다시 보낼 것은 남김)
func test_rate_limited_drops_connection_like_offline() -> void:
	_boot()
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.advance(0.016)
	var first := _conn()
	_conn().push({"t": "error", "code": "RATE_LIMITED"})
	sm.advance(0.016)
	assert_true(first.is_closed(), "연결을 버린다")
	assert_eq(calls.size(), 1)
	assert_eq(calls[0][0], false)
	assert_eq(calls[0][1]["code"], "OFFLINE", "사람이 누른 요청은 연결 못 함으로 끝난다")
	assert_eq(calls[0][1].get("reason"), "RATE_LIMITED", "까닭을 붙인다 (로비 알림)")
	var n := conns.size()
	sm.advance(0.016)
	assert_eq(conns.size(), n, "프로필 다시 받기는 곧바로 붙지 않는다 (재시도 간격)")
	sm.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	assert_eq(conns.size(), n + 1)
	assert_true(_types(_conn()).has("profile_get"))
	assert_ne(tr("RATE_LIMITED"), "RATE_LIMITED", "글자가 있다")


func test_bad_request_fails_request() -> void:
	_boot()
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.advance(0.016)
	_conn().push({"t": "error", "code": "BAD_REQUEST"})
	sm.advance(0.016)
	assert_eq(calls, [[false, {"code": "BAD_REQUEST"}]])
	assert_false(_conn().is_closed())


func test_freed_callback_object_is_not_called() -> void:
	_boot()
	var holder := Node.new()
	var hits := [0]
	sm.request("unit_upgrade", {"unit": "a"}, func(_ok: bool, _m: Dictionary) -> void: hits[0] += 1)
	sm.request("unit_upgrade", {"unit": "b"}, Callable(holder, "queue_free"))
	holder.free()
	sm.advance(0.016)
	_conn().push({"t": "meta_result", "id": _last_sent()["id"], "ok": true, "rev": 2, "data": {}})
	sm.advance(0.016)
	sm.advance(0.016)
	_conn().push({"t": "meta_result", "id": _last_sent()["id"], "ok": true, "rev": 3, "data": {}})
	sm.advance(0.016)
	assert_eq(hits[0], 1)
	assert_eq(adopted.size(), 3, "받은 프로필은 그대로 넣는다 (부팅 + 둘)")


func test_idle_connection_closes() -> void:
	_boot()
	for i in 3:
		sm.advance(3.0)
		_conn().push({"t": "pong"})
	sm.advance(1.1)
	assert_true(_conn().is_closed(), "pong은 활동이 아니다")


func test_connection_failure_backs_off() -> void:
	sm.start()
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.advance(4.9)
	assert_eq(conns.size(), 1, "5초 전에는 다시 열지 않는다")
	sm.advance(0.2)
	assert_eq(conns.size(), 2)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.advance(9.9)
	assert_eq(conns.size(), 2, "두 배")
	sm.advance(0.2)
	assert_eq(conns.size(), 3)


func test_backoff_is_capped() -> void:
	sm.start()
	for i in 10:
		sm.advance(61.0)
		_conn().simulate_close()
		sm.advance(0.016)
	var n := conns.size()
	sm.advance(ServerMeta.RETRY_MAX_MS / 1000.0 + 0.1)
	assert_eq(conns.size(), n + 1)


func test_new_plain_request_tries_right_away() -> void:
	# 사람이 누른 요청은 재시도 간격을 기다리지 않는다 (응답을 오래 기다리지 않게)
	sm.start()
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.advance(0.016)
	assert_eq(conns.size(), 2)


func test_is_idle() -> void:
	assert_true(sm.is_idle())
	sm.start()
	assert_false(sm.is_idle())


## 최종 리뷰 I1: match_result는 재생을 기다리는 동안 다른 요청을 막지 않는다
func test_match_result_does_not_block_other_requests() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m1", "recording": {}, "forfeit": false}, _cb, true)
	sm.request("box_open", {"box": "normal", "n": 1}, _cb)
	sm.advance(0.016)
	var metas: Array = _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta")
	assert_eq(metas.map(func(m: Dictionary) -> String: return m["op"]), ["match_result", "box_open"])
	_conn().push({"t": "meta_result", "id": metas[1]["id"], "ok": true, "rev": 2, "data": {}, "items": []})
	sm.advance(0.016)
	assert_eq(calls.size(), 1, "상자 응답 먼저")
	_conn().push({"t": "meta_result", "id": metas[0]["id"], "ok": true, "rev": 3, "data": {}, "reward": {"gold": 1, "xp": 0}})
	sm.advance(0.016)
	assert_eq(calls.size(), 2)
	assert_eq(calls[1][1]["reward"], {"gold": 1, "xp": 0})
	assert_true(sm.is_idle())


## 최종 리뷰 I1: 다시 보내는 요청이 서버에 닿지 않는 동안 뒤의 요청은 OFFLINE으로 끝난다 (끝없이 기다리지 않는다)
func test_plain_request_behind_stuck_retry_fails_offline() -> void:
	sm.start()
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.request("unit_upgrade", {"unit": "a"}, _cb)
	sm.advance(0.016)
	assert_eq(conns.size(), 2, "바로 다시 연결해 본다")
	assert_eq(_types(_conn()), ["hello", "register", "profile_get"], "profile_get 응답 전에는 보내지 않는다")
	_conn().simulate_close()
	sm.advance(0.016)
	assert_eq(calls, [[false, {"code": "OFFLINE"}]])
	sm.advance(ServerMeta.RETRY_MAX_MS / 1000.0)
	assert_eq(_types(_conn()).back(), "profile_get", "profile_get은 계속 다시 보낸다")


func test_offline_keeps_retry_and_fails_plain_sent_together() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m1", "recording": {}, "forfeit": false}, _cb, true)
	sm.request("box_open", {"box": "normal", "n": 1}, _cb)
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	assert_eq(calls, [[false, {"code": "OFFLINE"}]], "상자만 실패, 결과는 남는다")
	sm.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	var ops: Array = _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta").map(func(m: Dictionary) -> String: return m["op"])
	assert_eq(ops, ["match_result"])


## 181 §4: auth 요청은 대기열로 보내고 auth_result를 id로 받는다
func test_auth_request_answered_by_id() -> void:
	_boot()
	sm.auth("nonce", {}, _cb)
	sm.advance(0.016)
	var m := _last_sent()
	assert_eq(m["t"], "auth")
	assert_eq(m["op"], "nonce")
	sm.request("box_open", {"box": "normal", "n": 1}, _cb)
	sm.advance(0.016)
	assert_eq(_last_sent()["t"], "auth", "auth는 병렬이 아니다: 답 전에 다음 요청을 보내지 않는다")
	_conn().push({"t": "auth_result", "id": m["id"], "ok": true, "nonce": "abc"})
	sm.advance(0.016)
	assert_eq(calls.size(), 1)
	assert_true(calls[0][0])
	assert_eq(calls[0][1]["nonce"], "abc")
	assert_eq(_last_sent()["t"], "meta", "다음 요청이 나간다")


## 181 §4: 계정 바꾸기 성공이면 새 계정 정보를 저장한다
func test_auth_switch_saves_credentials() -> void:
	_boot()
	sm.auth("switch", {"ticket": "t1"}, _cb)
	sm.advance(0.016)
	var id: int = _last_sent()["id"]
	_conn().push({"t": "auth_result", "id": id, "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	sm.advance(0.016)
	assert_eq(accounts.creds(URL), {"account_id": "ZZZZZZZZZZ", "secret": "s2"})
	assert_true(calls[0][0])


func test_auth_failure_passes_code() -> void:
	_boot()
	sm.auth("link", {"provider": "google", "id_token": "x"}, _cb)
	sm.advance(0.016)
	var id: int = _last_sent()["id"]
	_conn().push({"t": "auth_result", "id": id, "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	sm.advance(0.016)
	assert_false(calls[0][0])
	assert_eq(calls[0][1]["ticket"], "tk")
	assert_eq(accounts.creds(URL)["account_id"], "ABCDEFGHJK", "실패면 계정 그대로")


## 최종 리뷰 I2: 프로필을 싣고 올 요청(meta·profile_get)이 남아 있으면 계정을 바꾸지 않는다. 우편 목록·auth는 괜찮다
func test_can_switch_only_without_profile_requests() -> void:
	sm.start()
	assert_false(sm.can_switch(), "부팅 profile_get이 남음")
	_boot()
	assert_true(sm.can_switch())
	sm.request("mail_list", {}, _cb)
	sm.auth("status", {}, _cb)
	sm.advance(0.016)
	assert_true(sm.can_switch(), "우편 목록·auth는 프로필을 바꾸지 않는다")
	sm.request("match_result", {"match_id": "M"}, _cb)
	assert_false(sm.can_switch())


## 248 §7-3: welcome의 노드에 고정해 다음 연결도 그 노드로
func test_sticks_to_welcome_node() -> void:
	sm.start()
	sm.advance(0.016)
	_conn().push({"t": "welcome", "node": "n2"})
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "profile", "rev": 1, "data": {}})
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.request("box_open", {}, _cb)
	sm.advance(0.016)
	assert_eq(_conn().url, URL + "/n/n2")


func test_draining_welcome_or_push_unsticks() -> void:
	sm.start()
	sm.advance(0.016)
	_conn().push({"t": "welcome", "node": "n2"})
	_conn().push({"t": "profile", "rev": 1, "data": {}})
	_conn().push({"t": "draining"})
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.request("box_open", {}, _cb)
	sm.advance(0.016)
	assert_eq(_conn().url, URL, "드레인이면 게이트웨이로")
	_conn().push({"t": "welcome", "node": "n3", "draining": true})
	sm.advance(0.016)
	_conn().simulate_close()
	sm.advance(0.016)
	sm.request("box_open", {}, _cb)
	sm.advance(0.016)
	assert_eq(_conn().url, URL)


## 248 §7-3: 요청에 준 노드로 연결을 바꿔 보낸다 (판 결과 → 판 노드)
func test_request_node_switches_connection() -> void:
	_boot()
	var first := _conn()
	sm.request("match_result", {"match_id": "m"}, _cb, true, "n5")
	sm.advance(0.016)
	assert_true(first.is_closed())
	assert_eq(_conn().url, URL + "/n/n5")
	assert_eq(_last_sent()["op"], "match_result")
	_conn().push({"t": "welcome", "node": "n5"})
	_conn().push({"t": "meta_result", "id": _last_sent()["id"], "ok": true})
	sm.advance(0.016)
	assert_eq(calls.size(), 1)
	sm.request("box_open", {}, _cb)
	sm.advance(0.016)
	assert_eq(conns.size(), 2, "그 노드 연결을 그대로 쓴다")


## 기다리는 응답이 있으면 연결을 바꾸지 않는다
func test_request_node_waits_for_pending_answer() -> void:
	_boot()
	sm.request("box_open", {}, _cb)
	sm.advance(0.016)
	var id: int = _last_sent()["id"]
	sm.request("ad_reward", {"kind": "double_reward"}, _cb, true, "n5")
	sm.advance(0.016)
	assert_eq(conns.size(), 1)
	_conn().push({"t": "meta_result", "id": id, "ok": true})
	sm.advance(0.016)
	sm.advance(0.016)
	assert_eq(conns.size(), 2)
	assert_eq(_conn().url, URL + "/n/n5")


## 응답에 node가 없으면 그 연결의 노드 (solo_start의 판 노드)
func test_meta_result_gets_connection_node() -> void:
	sm.start()
	sm.advance(0.016)
	_conn().push({"t": "welcome", "node": "n4"})
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "profile", "rev": 1, "data": {}})
	sm.advance(0.016)
	sm.request("solo_start", {}, _cb)
	sm.advance(0.016)
	_conn().push({"t": "meta_result", "id": _last_sent()["id"], "ok": true, "match_id": "m"})
	sm.advance(0.016)
	assert_eq(calls[0][1]["node"], "n4")


## 노드 주소가 안 열리고(열리기 전에 닫힘) 새 연결도 안 열린다
func _fail_open() -> void:
	_conn().fake_opened = false
	_conn().simulate_close()
	sm.advance(0.016)
	sm._retry_at = 0


## 248 §7-3: 노드에 닿지 못함 — 게이트웨이(기본 주소)에는 닿는데 노드가 안 열리기를 NODE_GIVE_UP번 하면 노드를 버린다
func test_unreachable_request_node_given_up_when_gateway_answers() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m"}, _cb, true, "n5")
	sm.advance(0.016)
	assert_eq(_conn().url, URL + "/n/n5")
	_fail_open()
	for i in ServerMeta.NODE_GIVE_UP:
		sm.advance(0.016)
		assert_eq(_conn().url, URL, "게이트웨이에 닿는지 먼저 (%d)" % i)
		assert_false(_types(_conn()).has("meta"), "판 결과는 확인 연결로 보내지 않는다")
		_conn().push({"t": "welcome", "node": "n1"})
		sm.advance(0.016)
		sm._retry_at = 0
		sm.advance(0.016)
		assert_eq(_conn().url, URL + "/n/n5", "다시 노드로 (%d)" % i)
		_fail_open()
	sm.advance(0.016)
	assert_eq(_conn().url, URL, "노드를 버리고 기본 주소로")
	assert_eq(_last_sent()["op"], "match_result")


## 망이 끊긴 동안(게이트웨이도 안 열림)은 몇 번이 실패해도 판 노드를 버리지 않는다
func test_offline_never_gives_up_request_node() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m"}, _cb, true, "n5")
	sm.advance(0.016)
	_fail_open()
	for i in ServerMeta.NODE_GIVE_UP * 3:
		sm.advance(0.016)
		assert_eq(_conn().url, URL)
		_fail_open()
	sm.advance(0.016)
	_conn().push({"t": "welcome", "node": "n1"})  # 망이 돌아왔다
	sm.advance(0.016)
	sm._retry_at = 0
	sm.advance(0.016)
	assert_eq(_conn().url, URL + "/n/n5", "판 노드로 다시")
	_conn().push({"t": "welcome", "node": "n5"})
	sm.advance(0.016)
	assert_eq(_last_sent()["op"], "match_result")
	assert_eq(sm._node_fail, 0)


## 확인 연결이 마침 그 노드로 갔으면 (잠깐 끊겼던 것) 그 연결로 보낸다
func test_probe_landing_on_request_node_sends_there() -> void:
	_boot()
	sm.request("match_result", {"match_id": "m"}, _cb, true, "n5")
	sm.advance(0.016)
	_fail_open()
	sm.advance(0.016)
	assert_eq(_conn().url, URL)
	_conn().push({"t": "welcome", "node": "n5"})
	sm.advance(0.016)
	assert_eq(_last_sent()["op"], "match_result")


## 329 §3-4·§4-4: welcome의 data → 신호 data_version
func test_welcome_data_emits_data_version() -> void:
	var seen: Array = []
	sm.data_version.connect(func(v: String) -> void: seen.append(v))
	sm.start()
	sm.advance(0.016)
	_conn().push({"t": "welcome"})
	sm.advance(0.016)
	assert_eq(seen, [], "옛 서버: data 없음")
	_conn().push({"t": "welcome", "data": "p7-42"})
	sm.advance(0.016)
	assert_eq(seen, ["p7-42"])


## 329 §4-5: 데이터를 바꾼 뒤 쉬는 연결을 닫는다 — 다음 요청은 새 연결(새 hello). 기다리는 요청이 있으면 그대로
func test_reconnect_closes_only_idle_connection() -> void:
	_boot()
	var first := _conn()
	sm.request("mail_list", {}, _cb)
	sm.advance(0.016)
	sm.reconnect()
	assert_false(first.is_closed(), "답을 기다린다")
	first.push({"t": "meta_result", "id": int(_last_sent()["id"]), "ok": true, "mails": []})
	sm.advance(0.016)
	sm.reconnect()
	assert_true(first.is_closed())
	sm.request("mail_list", {}, _cb)
	sm.advance(0.016)
	assert_ne(_conn(), first, "새 연결")
	assert_eq(_types(_conn())[0], "hello")


## 329 §4-4: data_get 답(bundle)은 프로필로 받지 않는다. 계정 바꾸기를 막지 않는다
func test_data_get_does_not_adopt_or_block_switch() -> void:
	_boot()
	var n := adopted.size()
	sm.request("data_get", {"version": "p7-1"}, _cb)
	sm.advance(0.016)
	assert_true(sm.can_switch())
	assert_eq(_last_sent()["op"], "data_get")
	assert_eq(_last_sent()["version"], "p7-1")
	_conn().push({"t": "meta_result", "id": int(_last_sent()["id"]), "ok": true, "bundle": {"v": "p7-1", "z": "x"}})
	sm.advance(0.016)
	assert_eq(adopted.size(), n)
	assert_eq(calls.back()[0], true)
	assert_eq(calls.back()[1]["bundle"]["v"], "p7-1")
