extends GutTest
## 구현사항 262 §3: 플레이 기록 (Telemetry + ServerMeta 보내기, 가짜 연결)

const URL := "ws://test/ws"
const PATH := "user://test_telemetry.json"

var accounts: AccountStore
var sm: ServerMeta
var conns: Array = []
var t: Telemetry
var now := 1_800_000_000_000


func before_each() -> void:
	conns = []
	now = 1_800_000_000_000
	accounts = AccountStore.new()
	sm = ServerMeta.new(URL, accounts)
	sm.connection_factory = func() -> ServerConnection:
		var c := FakeServerConnection.new()
		conns.append(c)
		return c
	t = _telemetry()
	t.server = sm
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _telemetry(path := "") -> Telemetry:
	var x := Telemetry.new(path)
	x.now_ms_fn = func() -> int: return now
	x.reload()
	return x


func _conn() -> FakeServerConnection:
	return conns.back()


func _events_sent(c: FakeServerConnection) -> Array:
	return c.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "events")


## 연결을 열고 등록·welcome(깃발)·프로필까지
func _open(flag := true) -> void:
	sm.start()
	sm.advance(0.016)
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "welcome", "events": true} if flag else {"t": "welcome"})
	_conn().push({"t": "profile", "rev": 1, "data": {"gold": 1}})
	sm.advance(0.016)


func _step(sec: float) -> void:
	sm.advance(sec)
	t.advance(sec)


func test_offline_collects_nothing() -> void:
	var off := _telemetry()
	off.app_open("ko")
	off.track("screen", "lobby")
	off.screen("title")
	off.pause()
	assert_eq(off.pending_count(), 0, "서버 없음 → 안 모음")
	assert_false(off.enabled())


func test_app_open_first_then_not_first() -> void:
	var a := _telemetry(PATH)
	a.server = sm
	a.app_open("ko")
	assert_eq(a._queue[0]["n"], "app_open")
	assert_eq(a._queue[0]["k"], "ko")
	assert_eq(a._queue[0]["k2"], "first")
	assert_eq(a._queue[0]["ts"], now)
	assert_eq(a.session.length(), 8)
	var b := _telemetry(PATH)
	b.server = sm
	b.app_open("ko")
	assert_eq(b._queue.back()["k2"], "", "같은 설치의 두 번째 실행")
	assert_ne(b.session, a.session, "실행마다 새 세션")


func test_queue_is_capped_and_oldest_dropped() -> void:
	for i in Telemetry.MAX_QUEUE + 5:
		t.track("match_start", "solo", "", i)
	assert_eq(t.pending_count(), Telemetry.MAX_QUEUE)
	assert_eq(t._queue[0]["v"], 5, "오래된 것부터 버림")


func test_screen_is_deduplicated() -> void:
	t.screen("title")
	t.screen("title")
	t.screen("lobby")
	t.screen("title")
	assert_eq(t._queue.map(func(e: Dictionary) -> String: return e["k"]), ["title", "lobby", "title"])


func test_session_length_and_new_session_after_long_background() -> void:
	t.app_open("en")
	var s1 := t.session
	now += 90_000
	t.pause()
	var end: Dictionary = t._queue.back()
	assert_eq(end["n"], "session_end")
	assert_eq(end["v"], 90)
	t.pause()
	assert_eq(t._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "session_end").size(), 1, "두 번 뒤로 가도 한 번")
	now += 60_000
	t.resume("en")
	now += 30_000
	t.pause()
	assert_eq(t._queue.back()["v"], 120, "같은 세션은 누적 (뒤에 있던 시간 제외)")
	assert_eq(t._queue.back()["s"], s1)
	now += Telemetry.NEW_SESSION_MS + 1
	t.resume("en")
	assert_ne(t.session, s1, "30분 넘게 뒤에 있었다 → 새 세션")
	assert_eq(t._queue.back()["n"], "app_open")
	assert_eq(t._queue.back()["k2"], "resume")
	now += 10_000
	t.pause()
	assert_eq(t._queue.back()["v"], 10)


func test_sends_batches_only_on_flagged_connection_with_account() -> void:
	for i in 60:
		t.track("match_start", "solo")
	_step(10.0)
	assert_eq(conns.size(), 0, "기록 때문에 연결을 열지 않는다")
	_open()
	_step(0.016)
	var ev := _events_sent(_conn())
	assert_eq(ev.size(), 1)
	assert_eq(ev[0]["ev"].size(), Telemetry.BATCH)
	assert_eq(ev[0]["os"], OS.get_name())
	assert_true(ev[0].has("app"))
	assert_false(ev[0].has("account_id"), "계정 id는 서버가 붙인다")
	_step(3.0)
	assert_eq(_events_sent(_conn()).size(), 1, "답을 기다리는 동안 다음 묶음 없음")
	_conn().push({"t": "events_result", "id": ev[0]["id"], "ok": true, "stored": 50})
	_step(0.016)
	assert_eq(t.pending_count(), 10)
	_step(Telemetry.SEND_GAP_MS / 1000.0)
	assert_eq(_events_sent(_conn()).size(), 2)
	assert_eq(_events_sent(_conn())[1]["ev"].size(), 10)


func test_old_server_without_flag_gets_nothing() -> void:
	t.track("match_start", "solo")
	_open(false)
	_step(10.0)
	assert_eq(_events_sent(_conn()).size(), 0, "welcome에 events 없음 → 보내지 않는다")


func test_refused_batch_is_dropped_but_lost_batch_returns() -> void:
	t.track("screen", "lobby")
	_open()
	_step(0.016)
	var id: int = _events_sent(_conn())[0]["id"]
	_conn().push({"t": "events_result", "id": id, "ok": false, "code": "BAD"})
	_step(0.016)
	assert_eq(t.pending_count(), 0, "서버가 거른 것은 다시 보내지 않는다")
	t.track("screen", "title")
	_step(Telemetry.SEND_GAP_MS / 1000.0)
	assert_eq(_events_sent(_conn()).size(), 2)
	_conn().simulate_close()
	_step(0.016)
	assert_eq(t.pending_count(), 1, "끊김 → 대기열 앞으로")
	assert_eq(t._queue[0]["k"], "title")


func test_unanswered_batch_times_out_and_returns() -> void:
	t.track("screen", "lobby")
	_open()
	_step(0.016)
	# 다른 요청으로 연결을 살려 둔다 (안 그러면 10초 뒤 닫힌다)
	for i in 4:
		sm.request("mail_list", {}, Callable())
		_step(4.0)
	var ev := _events_sent(_conn())
	assert_eq(ev.size(), 2, "15초 넘게 답 없음 → 돌려놓고 다시 보냄")
	assert_eq(ev[1]["ev"], ev[0]["ev"])
	assert_ne(ev[1]["id"], ev[0]["id"])
	assert_eq(t.pending_count(), 1)


func test_events_do_not_keep_connection_open() -> void:
	_open()
	for i in 30:
		t.track("screen", "s%d" % i)
		_step(1.0)
		var sent := _events_sent(_conn())
		if not sent.is_empty() and not _conn().is_closed():
			_conn().push({"t": "events_result", "id": sent.back()["id"], "ok": true, "stored": 1})
	assert_true(_conn().is_closed(), "기록만 오가면 쉬는 연결 → 닫힌다")


func test_clear_drops_queue_and_inflight_result() -> void:
	t.track("screen", "lobby")
	_open()
	_step(0.016)
	t.track("screen", "title")
	t.clear()
	assert_eq(t.pending_count(), 0)
	_conn().simulate_close()
	_step(0.016)
	assert_eq(t.pending_count(), 0, "비운 뒤 온 실패는 묶음을 되살리지 않는다")


func test_logout_never_sends_without_account() -> void:
	t.track("screen", "lobby")
	_open()
	sm.logout()
	_step(10.0)
	assert_eq(conns.size(), 1, "계정이 없으면 기록 때문에 연결(=새 게스트)을 만들지 않는다")
	assert_false(sm.events_ready())


func test_queue_survives_restart_and_drops_old() -> void:
	var a := _telemetry(PATH)
	a.server = sm
	a.track("screen", "lobby", "", 0)
	now += 3 * 24 * 3600 * 1000
	a.track("match_wait", "random", "matched", 1234)
	a.pause()
	now += 5 * 24 * 3600 * 1000
	var b := _telemetry(PATH)
	assert_eq(b._queue.size(), 1, "7일 넘은 것은 버림")
	assert_eq(b._queue[0]["n"], "match_wait")
	assert_eq(typeof(b._queue[0]["v"]), TYPE_INT, "파일의 숫자는 정수로")
	assert_eq(typeof(b._queue[0]["ts"]), TYPE_INT)


## 339 §6: 다시 도전 기록 retry도 파일에서 되살아난다 (이름 목록 = 서버 PlayEvents.NAMES)
func test_retry_event_survives_restart() -> void:
	var a := _telemetry(PATH)
	a.server = sm
	a.track("retry", "offer", "", 27)
	a.pause()
	var b := _telemetry(PATH)
	var got := b._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "retry")
	assert_eq(got.size(), 1)
	assert_eq([got[0]["k"], got[0]["v"]], ["offer", 27])


func test_corrupt_file_is_ignored() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{\"first_done\": true, \"queue\": [1, {\"n\": \"buy\"}, {\"n\": \"screen\", \"k\": 3}]}")
	f.close()
	var b := _telemetry(PATH)
	assert_eq(b.pending_count(), 0)
	f = FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("not json")
	f.close()
	assert_eq(_telemetry(PATH).pending_count(), 0)
