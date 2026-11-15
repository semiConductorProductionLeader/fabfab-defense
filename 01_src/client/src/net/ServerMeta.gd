class_name ServerMeta
extends RefCounted
## 서버 메타 연결 (구현사항 37 §7). 서버 프로필이 기준이고, 재화를 바꾸는 동작은 meta 요청으로 보낸다.
## 대기열에 넣고 한 번에 요청 하나. 단 match_result는 서버가 재생 뒤 따로 답하므로 기다리는 동안 다음 요청을 막지 않는다.
## 응답의 프로필은 늘 adopted로 넘긴다.
## 게이트웨이 뒤 여러 노드 (248 §7-3): welcome의 노드에 고정해 다음 연결도 /ws/n/<노드>로 (로그인 nonce·혼자 하기 판 장부가
## 그 노드에), 드레인 알림이면 고정을 푼다. 요청마다 노드를 줄 수 있다 (판 결과·광고 2배 → 판 노드).

## 서버 프로필을 받았다. 받는 쪽이 프로필에 넣는다 (rev를 비교하지 않는다)
signal adopted(data: Dictionary, rev: int)
## 서버 앱 버전 정책 (291 §3): welcome·hello AUTH_FAILED의 app {ios: {min, latest}, android: {…}}
signal app_policy(app: Dictionary)
## 서버 데이터 판 버전 (329 §3-4·§4-4): welcome의 data
signal data_version(version: String)

const REQUEST_TIMEOUT_MS := 15000
## match_result는 서버가 녹화를 다시 돌린 뒤 답한다 (37 §5)
const RESULT_TIMEOUT_MS := 180000
## 프로필을 바꾸지 않는 meta 요청 (179 §4 우편 목록, 342 §2-5 오늘의 도전 보기): 뒤 요청을 막지 않고 계정 바꾸기도 막지 않는다
const READ_OPS := ["mail_list", "daily_info"]
const RETRY_MS := 5000
const RETRY_MAX_MS := 60000
const IDLE_CLOSE_MS := 10000
## 요청에 준 노드로 이만큼 잇달아 열지 못하면 그 노드를 버리고 기본 주소로 (노드가 없어졌다, 248 §7-3).
## 세는 것은 바로 앞에 게이트웨이(기본 주소)에는 닿은 실패만 — 망이 끊긴 동안의 실패로 노드를 버리지 않는다
const NODE_GIVE_UP := 3

var url := ""
var accounts: AccountStore
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
var conn: ServerConnection

## advance의 누적 시계 (ms)
var _now := 0
## 보낼 요청 [{msg, cb, retry, timeout_ms, parallel, sent_at}] (맨 앞부터)
var _queue: Array = []
## 보내고 응답을 기다리는 요청 (보낸 순서)
var _waiting: Array = []
var _next_id := 1
var _retry_ms := RETRY_MS
var _retry_at := 0
var _last_activity := 0
## 고정 노드 (welcome에서 배움, 없으면 "" = 기본 주소)
var _sticky := ""
## 지금 연결의 노드 (주소에 넣은 것)와 서버가 welcome에 알려 준 노드
var _conn_node := ""
var _welcome_node := ""
## 노드 주소로 잇달아 열지 못한 수 (게이트웨이는 닿은 것만)
var _node_fail := 0
## 노드 주소로 열지 못해, 게이트웨이에 닿는지 먼저 볼 노드 ("" = 없음)
var _probe_for := ""
## 확인 연결이 게이트웨이에 닿았다 (다음 노드 실패는 노드 쪽 문제로 센다)
var _gateway_ok := false
## 플레이 기록 (262 §3-1): welcome에 events:true를 준 연결 (null = 없음). 그 연결에만 보낸다
var _events_conn: ServerConnection = null
## 답을 기다리는 기록 묶음 {id: {cb, sent_at, conn}}
var _events_pending := {}
const EVENTS_TIMEOUT_MS := 15000


func _init(p_url: String, p_accounts: AccountStore) -> void:
	url = p_url
	accounts = p_accounts


## 부팅: 서버 프로필을 받는다
func start() -> void:
	_queue_get()


## 서버 프로필을 다시 받는다 (이미 기다리는 profile_get이 있으면 그것으로)
func refresh() -> void:
	_queue_get()


## meta 요청 {t: meta, id, op, …args}. cb(ok, m)는 응답(meta_result 전체) 또는 실패({code})로 한 번.
## retry면 끊겨도 다시 보낸다 (서버가 같은 요청을 한 번만 처리하는 op만).
## node: 이 요청을 보낼 노드 (판 결과 → 판 노드, 248 §7-3). "" = 지금 연결·고정 노드.
## 응답에 node가 없으면 그 연결의 노드를 넣어 준다 (solo_start의 판 노드)
func request(op: String, args: Dictionary, cb: Callable, retry := false, node := "") -> void:
	var msg := {"t": "meta", "id": _next_id, "op": op}
	_next_id += 1
	msg.merge(args)
	var result := op == "match_result"
	# 판 결과(오래 걸림)와 우편 목록·오늘의 도전 보기(프로필을 바꾸지 않음, 179 §4·342 §2-5)는 뒤 요청을 막지 않는다
	_queue.append({"msg": msg, "cb": cb, "retry": retry, "timeout_ms": RESULT_TIMEOUT_MS if result else REQUEST_TIMEOUT_MS,
		"parallel": result or op in READ_OPS, "sent_at": 0, "node": node if ServerProtocol.valid_node(node) else ""})
	if not retry:
		# 사람이 누른 요청: 재시도 간격을 기다리지 않고 바로 연결해 본다
		_retry_at = 0


## 로그인 연결 요청 {t: auth, id, op, …args} (181 §4). cb(ok, m)는 auth_result 또는 실패({code})로 한 번.
## 계정 바꾸기가 성공하면 새 계정 정보를 저장한다
func auth(op: String, args: Dictionary, cb: Callable) -> void:
	var msg := {"t": "auth", "id": _next_id, "op": op}
	_next_id += 1
	msg.merge(args)
	_queue.append({"msg": msg, "cb": cb, "retry": false, "timeout_ms": REQUEST_TIMEOUT_MS, "parallel": false, "sent_at": 0,
		"node": ""})
	_retry_at = 0


## 계정을 바꿔도 되나 (최종 리뷰 I2): 프로필을 싣고 올 요청(meta·profile_get)이 남아 있지 않다.
## 남아 있으면 그 답(옛 계정 프로필)이 새 계정을 덮고, 판 결과 보상은 버린 게스트로 간다. 우편 목록·데이터 받기(329)·auth는 괜찮다
func can_switch() -> bool:
	for q in _queue + _waiting:
		var t: String = q["msg"]["t"]
		if t == "profile_get" or (t == "meta" and not q["msg"]["op"] in READ_OPS + ["data_get"]):
			return false
	return true


## 로그아웃 (252 §3-1): 이 서버의 계정 정보를 지우고 연결을 닫는다. 남은 요청(설정의 status·우편 목록 등)은
## 다시 보내지 않고 LOGGED_OUT으로 끝낸다 — 다시 보내면 곧바로 새 게스트가 생긴다. 다음 요청이 올 때까지 연결하지 않는다
func logout() -> void:
	accounts.clear()
	_sticky = ""
	_probe_for = ""
	_gateway_ok = false
	if conn != null:
		conn.close()
		conn = null
	var left := _waiting + _queue
	_waiting = []
	_queue = []
	_retry_at = 0
	_retry_ms = RETRY_MS
	for q in left:
		_call(q, false, {"code": "LOGGED_OUT"})


## 플레이 기록을 보낼 수 있나 (262 §3-1): 이미 열린 연결이 welcome에 events를 줬고, 저장된 계정이 있다.
## 기록 때문에 연결을 열지 않는다 (계정 없이 열면 새 게스트가 등록된다)
func events_ready() -> bool:
	return conn != null and conn == _events_conn and not conn.is_closed() and not accounts.creds(url).is_empty()


## 기록 묶음을 지금 연결로 보낸다. 보냈으면 true. cb(ok, m)는 한 번: events_result를 받으면 true(서버가 거절했어도),
## 연결이 바뀌거나 끊기거나 EVENTS_TIMEOUT_MS 답이 없으면 false. 연결 활동으로 치지 않는다 (쉬면 닫힘 그대로)
func send_events(payload: Dictionary, cb: Callable) -> bool:
	if not events_ready():
		return false
	var msg := payload.duplicate()
	msg["t"] = "events"
	msg["id"] = _next_id
	_next_id += 1
	conn.send(msg)
	_events_pending[msg["id"]] = {"cb": cb, "sent_at": _now, "conn": conn}
	return true


## 기다리는 기록 묶음 중 연결이 바뀌었거나 오래된 것을 실패로 끝낸다
func _expire_events() -> void:
	if _events_pending.is_empty():
		return
	for id in _events_pending.keys():
		var p: Dictionary = _events_pending[id]
		if p["conn"] != conn or conn == null or conn.is_closed() or _now - int(p["sent_at"]) >= EVENTS_TIMEOUT_MS:
			_events_pending.erase(id)
			var cb: Callable = p["cb"]
			if cb.is_valid():
				cb.call(false, {})


func is_idle() -> bool:
	return _queue.is_empty() and _waiting.is_empty()


## 데이터를 바꾼 뒤 (329 §4-5): 쉬는 연결을 닫는다 — 다음 요청의 hello가 새 판 버전을 싣는다. 기다리는 요청이 있으면 아무것도 안 함
func reconnect() -> void:
	if conn != null and is_idle():
		conn.close()
		conn = null


func advance(delta_sec: float) -> void:
	_now += roundi(delta_sec * 1000.0)
	if conn != null:
		_poll()
	if conn != null and conn.is_closed():
		if not conn.was_opened():
			if _conn_node != "":
				_node_unreachable(_conn_node)
			else:
				_gateway_ok = false
		conn = null
		if not _waiting.is_empty():
			_fail()
	elif _timed_out():
		_fail()
	_act()
	_expire_events()


func _timed_out() -> bool:
	for q in _waiting:
		if _now - int(q["sent_at"]) >= int(q["timeout_ms"]):
			return true
	return false


## 응답 전에 다음 요청을 보내지 않는 요청이 기다리는 중
func _blocked() -> bool:
	for q in _waiting:
		if not q["parallel"]:
			return true
	return false


func _queue_get() -> void:
	for q in _queue + _waiting:
		if q["msg"]["t"] == "profile_get":
			return
	_queue.append({"msg": {"t": "profile_get"}, "cb": Callable(), "retry": true, "timeout_ms": REQUEST_TIMEOUT_MS,
		"parallel": false, "sent_at": 0, "node": ""})


## 노드 주소로 열지 못했다: 고정은 바로 푼다. 요청에 준 노드면 다음 연결은 기본 주소로 게이트웨이에 닿는지 보고,
## 닿았는데도 노드가 안 열리기를 NODE_GIVE_UP번 하면 그 노드를 버린다 (그 요청은 기본 주소로).
## 망이 끊겼으면 게이트웨이도 안 닿아 세지 않는다 — 판 결과를 엉뚱한 노드로 보내 보상을 잃지 않게
func _node_unreachable(node: String) -> void:
	if _sticky == node:
		_sticky = ""
	var wanted := false
	for q in _queue + _waiting:
		wanted = wanted or q["node"] == node
	if not wanted:
		return
	if _gateway_ok:
		_node_fail += 1
	_gateway_ok = false
	if _node_fail < NODE_GIVE_UP:
		_probe_for = node
		return
	_node_fail = 0
	_probe_for = ""
	for q in _queue + _waiting:
		if q["node"] == node:
			q["node"] = ""


func _poll() -> void:
	for m in conn.poll():
		# 앱 버전 정책 (291 §3): 로그인 실패(AUTH_FAILED)에도 실린다 — 아래에서 연결을 버리기 전에
		if (m.get("t") == "welcome" or m.get("t") == "error") and m.get("app") is Dictionary:
			app_policy.emit(m["app"])
		# 연결 유지 pong·welcome·기록 답은 활동이 아니다 (ServerConnection이 5초마다 ping)
		if m.get("t") != "pong" and m.get("t") != "welcome" and m.get("t") != "events_result":
			_last_activity = _now
		match m.get("t"):
			"registered":
				accounts.save(url, str(m["account_id"]), str(m["secret"]))
			"welcome":
				if m.get("data") is String:
					data_version.emit(m["data"])
				_events_conn = conn if m.get("events") == true else null
				_welcome_node = str(m.get("node", ""))
				if _conn_node != "" or (_probe_for != "" and _welcome_node == _probe_for):
					_node_fail = 0  # 그 노드가 열렸다
				elif _probe_for != "":
					_gateway_ok = true  # 게이트웨이는 닿는다: 이제 노드를 다시 열어 보고, 안 되면 센다
				_probe_for = ""
				if m.get("draining") == true:
					_sticky = ""
				elif ServerProtocol.valid_node(_welcome_node):
					_sticky = _welcome_node
			"events_result":
				var id := int(m.get("id", -1))
				if _events_pending.has(id):
					var p: Dictionary = _events_pending[id]
					_events_pending.erase(id)
					var cb: Callable = p["cb"]
					if cb.is_valid():
						cb.call(true, m)
			"draining":
				# 이 노드가 곧 바뀐다: 다음 연결은 기본 주소로 (게이트웨이가 다른 노드를 고른다)
				_sticky = ""
			"profile":
				_finish(func(q: Dictionary) -> bool: return q["msg"]["t"] == "profile_get")
				if m.get("data") is Dictionary:
					adopted.emit(m["data"], int(m.get("rev", 0)))
			"meta_result":
				var id := int(m.get("id", -1))
				var q := _finish(func(w: Dictionary) -> bool: return w["msg"]["t"] == "meta" and int(w["msg"]["id"]) == id)
				if m.get("data") is Dictionary:
					adopted.emit(m["data"], int(m.get("rev", 0)))
				if not m.has("node") and _welcome_node != "":
					m["node"] = _welcome_node
				if not q.is_empty():
					_call(q, m.get("ok") == true, m)
			"auth_result":
				var id := int(m.get("id", -1))
				var q := _finish(func(w: Dictionary) -> bool: return w["msg"]["t"] == "auth" and int(w["msg"]["id"]) == id)
				var ok: bool = m.get("ok") == true
				if ok and m.get("account_id") is String and m.get("secret") is String:
					accounts.save(url, m["account_id"], m["secret"])
				var deleted: bool = ok and m.get("deleted") == true
				if deleted:
					# 계정 삭제 (240 §3-1): 계정 정보를 지우고 연결을 닫는다. 다음 요청은 새 연결에서 새 게스트로 등록
					accounts.clear()
				if not q.is_empty():
					_call(q, ok, m)
				if deleted:
					_reconnect_now()
					return
			"error":
				var code: String = str(m.get("code", ""))
				if code == "AUTH_FAILED" or code == "AUTH_REQUIRED":
					# 서버 DB가 지워졌다 등: 새로 등록한다. 보낸 요청은 처리되지 않았으니 남겨 둔다
					if code == "AUTH_FAILED":
						accounts.clear()
					_drop_connection()
					return
				if code == "RATE_LIMITED":
					# 요청이 너무 잦아 서버가 연결을 닫는다 (287 §6): 끊김과 같게 — 다시 보낼 것은 남기고 간격을 늘린다.
					# 끝내는 요청은 OFFLINE이되 reason으로 까닭을 알려 로비가 "잠시 후 다시" 알림을 띄운다 (287 §6)
					_fail("RATE_LIMITED")
					return
				# 오류에는 id가 없다: 막는 요청(보통 방금 보낸 것)을, 없으면 가장 먼저 보낸 것을 끝낸다
				var bq := _finish(func(w: Dictionary) -> bool: return not w["parallel"])
				if bq.is_empty():
					bq = _finish(func(_w: Dictionary) -> bool: return true)
				if not bq.is_empty():
					_call(bq, false, {"code": code})


func _act() -> void:
	if _queue.is_empty():
		if _waiting.is_empty() and conn != null and _now - _last_activity >= IDLE_CLOSE_MS:
			conn.close()
			conn = null
		return
	if _blocked():
		return
	var want: String = _queue[0]["node"]
	if conn != null and want != "" and want != _conn_node and want != _welcome_node:
		# 앞 요청이 다른 노드로 가야 한다: 기다리는 응답이 없을 때 연결을 바꾼다 (게이트웨이 확인 연결은 welcome까지)
		if not _waiting.is_empty() or _probe_for != "":
			return
		conn.close()
		conn = null
	if conn == null:
		if _now < _retry_at:
			return
		var node := want if want != "" else _sticky
		if _probe_for != "":
			node = ""  # 노드가 안 열렸다: 먼저 게이트웨이에 닿는지 본다
		elif want != "":
			_sticky = want
		conn = connection_factory.call()
		_conn_node = node
		_welcome_node = ""
		conn.open(ServerProtocol.node_url(url, node))
		for g in ServerProtocol.greeting(accounts.creds(url), true):
			conn.send(g)
	while not _queue.is_empty() and not _blocked():
		var q: Dictionary = _queue[0]
		var n: String = q["node"]
		if n != "" and n != _conn_node and n != _welcome_node:
			break
		_queue.pop_front()
		conn.send(q["msg"])
		q["sent_at"] = _now
		_waiting.append(q)
	_last_activity = _now


## 기다리던 요청 중 맞는 첫 것을 끝낸다. 없으면 {}
func _finish(match_fn: Callable) -> Dictionary:
	for i in _waiting.size():
		if match_fn.call(_waiting[i]):
			_retry_ms = RETRY_MS
			return _waiting.pop_at(i)
	return {}


func _call(q: Dictionary, ok: bool, m: Dictionary) -> void:
	var cb: Callable = q["cb"]
	if cb.is_valid():
		cb.call(ok, m)


## 연결을 버리고 재시도 간격을 늘린다. 기다리던 요청은 보낸 순서대로 대기열 맨 앞으로 돌아간다
func _drop_connection() -> void:
	if conn != null:
		conn.close()
		conn = null
	_queue = _waiting + _queue
	_waiting = []
	_retry_at = _now + _retry_ms
	_retry_ms = mini(_retry_ms * 2, RETRY_MAX_MS)


## 연결을 닫고 기다리던 요청을 대기열 앞으로 돌린다. 재시도 간격 없이 다음 advance에서 새로 연결한다
func _reconnect_now() -> void:
	if conn != null:
		conn.close()
		conn = null
	_queue = _waiting + _queue
	_waiting = []
	_retry_at = 0


## 끊김·응답 없음·연결 실패: retry 요청은 남겨 다시 보내고, 나머지는 (아직 안 보낸 것도) 모두 OFFLINE으로 끝낸 뒤
## 프로필을 받아 맞춘다. 다시 보내는 요청이 서버에 닿지 않는 동안 뒤의 요청이 끝없이 기다리지 않게 (최종 리뷰 I1)
## reason: 끝내는 요청 결과에 붙일 까닭 (예 "RATE_LIMITED"). code는 그대로 OFFLINE
func _fail(reason: String = "") -> void:
	_drop_connection()
	var failed := _queue.filter(func(q: Dictionary) -> bool: return not q["retry"])
	_queue = _queue.filter(func(q: Dictionary) -> bool: return q["retry"])
	if failed.is_empty():
		return
	_queue_get()
	for q in failed:
		var res := {"code": "OFFLINE"}
		if reason != "":
			res["reason"] = reason
		_call(q, false, res)
