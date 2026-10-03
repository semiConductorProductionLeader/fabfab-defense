class_name Rejoiner
extends RefCounted
## 끊긴 판으로 돌아가기 (구현사항 27 §6). 새 연결 + hello + rejoin, 끊기면 RETRY_MS 뒤 다시.

signal rejoined(result: Dictionary)
signal failed(code: String)

const RETRY_MS := 2000

## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
var now_unix_fn: Callable = func() -> int: return int(Time.get_unix_time_from_system())
var conn: ServerConnection
var _url := ""
var _info := {}
var _deadline := 0
var _active := false
var _retry_ms := 0.0


func start(url: String, info: Dictionary, deadline_unix: int) -> void:
	_url = url
	_info = info
	_deadline = deadline_unix
	_active = true
	_connect()


func is_active() -> bool:
	return _active


func advance(delta_sec: float) -> void:
	if not _active:
		return
	if conn == null:
		_retry_ms -= delta_sec * 1000.0
		if _retry_ms > 0.0:
			return
		if int(now_unix_fn.call()) >= _deadline:
			_fail("REJOIN_FAILED")
		else:
			_connect()
		return
	var msgs := conn.poll()
	for i in msgs.size():
		var m: Dictionary = msgs[i]
		match m.get("t"):
			"rejoined":
				var p: int = m["player"]
				var tr := WebSocketTransport.new(conn, p)
				tr.add_pending(msgs.slice(i + 1))
				conn = null
				_active = false
				rejoined.emit({"snapshot": m["snapshot"], "transport": tr, "player": p, "delay": m["delay"], "info": _info,
					"names": Nickname.parse_names(m.get("names"))})
				return
			"error":
				# REJOIN_FAILED·VERSION_MISMATCH: 다시 해도 같다. 그 밖의 오류도 다시 하지 않는다
				_fail(str(m.get("code", "REJOIN_FAILED")))
				return
	if conn.is_closed():
		conn = null
		_retry_ms = RETRY_MS


func cancel() -> void:
	_active = false
	if conn != null:
		conn.close()
		conn = null


func _connect() -> void:
	conn = connection_factory.call()
	# 판이 사는 노드로 (248 §7-5). 노드를 모르면(한 대 서버·옛 정보) 기본 주소
	conn.open(ServerProtocol.node_url(_url, str(_info.get("node", ""))))
	conn.send({"t": "hello", "version": ServerProtocol.logic_version()})
	conn.send({"t": "rejoin", "match_id": _info["match_id"], "token": _info["token"]})


func _fail(code: String) -> void:
	cancel()
	failed.emit(code)
