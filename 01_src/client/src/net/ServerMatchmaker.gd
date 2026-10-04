class_name ServerMatchmaker
extends Matchmaker
## 서버 매칭 (구현사항 25 §6). 판이 잡히면 연결을 WebSocketTransport에 넘긴다.
## 게이트웨이 뒤 여러 노드 (248 §7-2): 서버가 redirect를 보내면 그 노드(/ws/n/<노드>)로 새로 붙어 같은 요청을 다시 보낸다.

## redirect를 따라가는 수 한도 (서버 max-hops 2 + 게이트웨이로 되돌아가기 한 번)
const MAX_HOPS := 3

var url := ""
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
## 게스트 계정 (29 §5). 기본은 메모리, MetaContext.use_server가 공용 것을 넣는다
var accounts := AccountStore.new()
var conn: ServerConnection
var _waiting := false
var _match := {}
## 기다리는 요청 (redirect 뒤 다시 보낸다)
var _last_request := {}
var _hop := 0
## 지금 연결의 노드 (주소에 넣은 것, 기본 주소면 "")와 서버가 welcome에 알려 준 노드
var _conn_node := ""
var _welcome_node := ""


## 판 값(facility_bonus 등)은 서버가 서버 프로필로 채운다 (구현사항 37 §4)
func _init(p_url: String) -> void:
	url = p_url


func find_random(difficulty: int) -> void:
	_request({"t": "find_random", "difficulty": difficulty})


func create_room(difficulty: int) -> void:
	_request({"t": "create_room", "difficulty": difficulty})


func join_room(code: String) -> void:
	_request({"t": "join_room", "code": code})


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
			"welcome":
				_welcome_node = str(m.get("node", ""))
			"draining":
				# 이 노드가 곧 바뀐다: 쉬는 연결은 버려 다음 요청이 게이트웨이로 (248 §8-1)
				if not _waiting:
					conn.close()
					conn = null
					return
			"redirect":
				if _waiting:
					_redirect(str(m.get("node", "")), m.get("ticket"))
					return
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
				if code == "AUTH_FAILED" or code == "AUTH_REQUIRED" or code == "ROOM_CLOSED" or code == "DRAINING" \
						or code == "RATE_LIMITED":
					# 로그인 안 된 연결은 버린다: 다음 요청이 새 연결로 등록부터 (6b-2 최종 리뷰 I1).
					# 드레인하는 노드의 연결도 버린다: 다시 만들 방·대기는 새 연결로 게이트웨이에서 (248 §8-1)
					# 요청이 너무 잦아 서버가 닫는 연결(RATE_LIMITED, 287 §6)도 버린다
					if code == "AUTH_FAILED":
						accounts.clear()
					conn.close()
					conn = null
					return
	if conn.is_closed():
		# 옮겨 간 노드에 닿지 못함(꺼짐·없어짐): 게이트웨이(/ws)로 한 번 더 (248 §7-2)
		var retry_gateway := _waiting and _conn_node != "" and not conn.was_opened() and _hop < MAX_HOPS
		conn = null
		if retry_gateway:
			_hop += 1
			var msg := _last_request.duplicate()
			msg.erase("ticket")
			msg["hop"] = _hop
			_open("")
			conn.send(msg)
			return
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
		_open("")
	_waiting = true
	_last_request = msg
	_hop = 0
	conn.send(msg)


## 새 연결 (노드가 비면 기본 주소 — 게이트웨이가 고른다). 계정 정보는 늘 기본 주소 기준
func _open(node: String) -> void:
	conn = connection_factory.call()
	_conn_node = node
	_welcome_node = ""
	conn.open(ServerProtocol.node_url(url, node))
	for g in ServerProtocol.greeting(accounts.creds(url), true):
		conn.send(g)


## 서버가 이 요청은 그 노드에서 다시 하라고 했다: 연결을 바꾸고 같은 요청을 hop(+ticket)과 함께 다시 보낸다
func _redirect(node: String, ticket: Variant) -> void:
	conn.close()
	conn = null
	_hop += 1
	if _hop > MAX_HOPS:
		_waiting = false
		fail_args = {}
		failed.emit("SERVER_UNREACHABLE")
		return
	var msg := _last_request.duplicate()
	msg["hop"] = _hop
	msg.erase("ticket")
	if ticket is String and not (ticket as String).is_empty():
		msg["ticket"] = ticket
	_open(node)
	conn.send(msg)


func _on_matched(m: Dictionary) -> void:
	if not _waiting:
		# 취소한 뒤에 늦게 잡힌 판: 동료가 바로 이어받도록 나간다
		conn.send({"t": "leave"})
		return
	_waiting = false
	var p: int = m["player"]
	names = Nickname.parse_names(m.get("names"))  # 272 §3-3: 옛 서버면 없음 → [{}, {}]
	_match = {
		"config": ServerProtocol.config_from(m["config"]),
		"transport": WebSocketTransport.new(conn, p),
		"delay": m["delay"],
		"player": p,
		"match_id": m["match_id"],
		"token": m["token"],
		# 판이 사는 노드: 재접속·판 결과가 여기로 (248 §7-4). 한 대 서버면 ""
		"node": str(m.get("node", _welcome_node)),
		"names": names.duplicate(true),
	}
	conn = null
