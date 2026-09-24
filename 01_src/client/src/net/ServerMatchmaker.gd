class_name ServerMatchmaker
extends Matchmaker
## 서버 매칭 (구현사항 25 §6). 판이 잡히면 연결을 WebSocketTransport에 넘긴다.

var url := ""
## () -> {facility_bonus, max_speed, unit_meta_levels} (ServerProtocol.meta_of)
var meta_provider: Callable
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
## 게스트 계정 (29 §5). 기본은 메모리, MetaContext.use_server가 공용 것을 넣는다
var accounts := AccountStore.new()
var conn: ServerConnection
var _waiting := false
var _match := {}


func _init(p_url: String, p_meta_provider: Callable) -> void:
	url = p_url
	meta_provider = p_meta_provider


func find_random(difficulty: int) -> void:
	_request({"t": "find_random", "difficulty": difficulty, "meta": meta_provider.call()})


func create_room(difficulty: int) -> void:
	_request({"t": "create_room", "difficulty": difficulty, "meta": meta_provider.call()})


func join_room(code: String) -> void:
	_request({"t": "join_room", "code": code, "meta": meta_provider.call()})


func cancel() -> void:
	_waiting = false
	# 연결째 버린다: 서버가 cancel보다 먼저 보낸 matched가 다음 요청에 섞이지 않게 (25 §6)
	if conn != null:
		if not conn.is_closed():
			conn.send({"t": "cancel"})
		conn.close()
		conn = null


func advance(_delta_sec: float) -> void:
	if conn == null:
		return
	var msgs := conn.poll()
	for i in msgs.size():
		var m: Dictionary = msgs[i]
		match m.get("t"):
			"registered":
				accounts.save(url, m["account_id"], m["secret"])
			"room_created":
				if _waiting:
					room_created.emit(m["code"])
			"matched":
				_on_matched(m)
				if conn == null:
					(_match["transport"] as WebSocketTransport).add_pending(msgs.slice(i + 1))
					matched.emit(_match["player"])
					return
			"error":
				var code: String = m.get("code", "")
				if _waiting:
					_waiting = false
					fail_args = {}
					if code == "MATCH_RESTRICTED":
						fail_args = {"n": ceili(float(m.get("seconds", 0)) / 60.0)}
					failed.emit(code)
				if code == "AUTH_FAILED" or code == "AUTH_REQUIRED":
					# 로그인 안 된 연결은 버린다: 다음 요청이 새 연결로 등록부터 (6b-2 최종 리뷰 I1)
					if code == "AUTH_FAILED":
						accounts.clear()
					conn.close()
					conn = null
					return
	if conn.is_closed():
		conn = null
		if _waiting:
			_waiting = false
			fail_args = {}
			failed.emit("SERVER_UNREACHABLE")


func take_match() -> Dictionary:
	var m := _match
	_match = {}
	return m


func _request(msg: Dictionary) -> void:
	if conn == null or conn.is_closed():
		conn = connection_factory.call()
		conn.open(url)
		for g in ServerProtocol.greeting(accounts.creds(url), true):
			conn.send(g)
	_waiting = true
	conn.send(msg)


func _on_matched(m: Dictionary) -> void:
	if not _waiting:
		# 취소한 뒤에 늦게 잡힌 판: 동료가 바로 이어받도록 나간다
		conn.send({"t": "leave"})
		return
	_waiting = false
	var p: int = m["player"]
	_match = {
		"config": ServerProtocol.config_from(m["config"]),
		"transport": WebSocketTransport.new(conn, p),
		"delay": m["delay"],
		"player": p,
		"match_id": m["match_id"],
		"token": m["token"],
	}
	conn = null
