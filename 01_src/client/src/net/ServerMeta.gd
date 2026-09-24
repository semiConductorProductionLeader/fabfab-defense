class_name ServerMeta
extends RefCounted
## 서버 메타 연결 (구현사항 37 §7). 서버 프로필이 기준이고, 재화를 바꾸는 동작은 meta 요청으로 보낸다.
## 대기열에 넣고 한 번에 요청 하나. 응답의 프로필은 늘 adopted로 넘긴다.

## 서버 프로필을 받았다. 받는 쪽이 프로필에 넣는다 (rev를 비교하지 않는다)
signal adopted(data: Dictionary, rev: int)

const REQUEST_TIMEOUT_MS := 15000
## match_result는 서버가 녹화를 다시 돌린 뒤 답한다 (37 §5)
const RESULT_TIMEOUT_MS := 180000
const RETRY_MS := 5000
const RETRY_MAX_MS := 60000
const IDLE_CLOSE_MS := 10000

var url := ""
var accounts: AccountStore
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
var conn: ServerConnection

## advance의 누적 시계 (ms)
var _now := 0
## [{msg, cb, retry, timeout_ms}]. 맨 앞이 보낸(또는 보낼) 요청
var _queue: Array = []
var _inflight := false
var _sent_at := 0
var _next_id := 1
var _retry_ms := RETRY_MS
var _retry_at := 0
var _last_activity := 0


func _init(p_url: String, p_accounts: AccountStore) -> void:
	url = p_url
	accounts = p_accounts


## 부팅: 서버 프로필을 받는다
func start() -> void:
	_queue_get()


## meta 요청 {t: meta, id, op, …args}. cb(ok, m)는 응답(meta_result 전체) 또는 실패({code})로 한 번.
## retry면 끊겨도 다시 보낸다 (서버가 같은 요청을 한 번만 처리하는 op만)
func request(op: String, args: Dictionary, cb: Callable, retry := false) -> void:
	var msg := {"t": "meta", "id": _next_id, "op": op}
	_next_id += 1
	msg.merge(args)
	_queue.append({"msg": msg, "cb": cb, "retry": retry, "timeout_ms": RESULT_TIMEOUT_MS if op == "match_result" else REQUEST_TIMEOUT_MS})
	if not retry:
		# 사람이 누른 요청: 재시도 간격을 기다리지 않고 바로 연결해 본다
		_retry_at = 0


func is_idle() -> bool:
	return _queue.is_empty()


func advance(delta_sec: float) -> void:
	_now += roundi(delta_sec * 1000.0)
	if conn != null:
		_poll()
	if conn != null and conn.is_closed():
		conn = null
		if _inflight:
			_fail()
	elif _inflight and _now - _sent_at >= int(_queue[0]["timeout_ms"]):
		_fail()
	_act()


func _queue_get() -> void:
	for q in _queue:
		if q["msg"]["t"] == "profile_get":
			return
	_queue.append({"msg": {"t": "profile_get"}, "cb": Callable(), "retry": true, "timeout_ms": REQUEST_TIMEOUT_MS})


func _poll() -> void:
	for m in conn.poll():
		# 연결 유지 pong·welcome은 활동이 아니다 (ServerConnection이 5초마다 ping)
		if m.get("t") != "pong" and m.get("t") != "welcome":
			_last_activity = _now
		match m.get("t"):
			"registered":
				accounts.save(url, str(m["account_id"]), str(m["secret"]))
			"profile":
				if _inflight and _queue[0]["msg"]["t"] == "profile_get":
					_finish()
				if m.get("data") is Dictionary:
					adopted.emit(m["data"], int(m.get("rev", 0)))
			"meta_result":
				if _inflight and _queue[0]["msg"]["t"] == "meta" and int(m.get("id", -1)) == int(_queue[0]["msg"]["id"]):
					var q: Dictionary = _finish()
					if m.get("data") is Dictionary:
						adopted.emit(m["data"], int(m.get("rev", 0)))
					_call(q, m.get("ok") == true, m)
			"error":
				var code: String = str(m.get("code", ""))
				if code == "AUTH_FAILED" or code == "AUTH_REQUIRED":
					# 서버 DB가 지워졌다 등: 새로 등록한다. 보낸 요청은 처리되지 않았으니 남겨 둔다
					if code == "AUTH_FAILED":
						accounts.clear()
					_drop_connection()
					return
				if _inflight:
					_call(_finish(), false, {"code": code})


func _act() -> void:
	if _inflight:
		return
	if _queue.is_empty():
		if conn != null and _now - _last_activity >= IDLE_CLOSE_MS:
			conn.close()
			conn = null
		return
	if conn == null:
		if _now < _retry_at:
			return
		conn = connection_factory.call()
		conn.open(url)
		for g in ServerProtocol.greeting(accounts.creds(url), true):
			conn.send(g)
	conn.send(_queue[0]["msg"])
	_inflight = true
	_sent_at = _now
	_last_activity = _now


## 맨 앞 요청이 끝났다
func _finish() -> Dictionary:
	_inflight = false
	_retry_ms = RETRY_MS
	return _queue.pop_front()


func _call(q: Dictionary, ok: bool, m: Dictionary) -> void:
	var cb: Callable = q["cb"]
	if cb.is_valid():
		cb.call(ok, m)


## 연결을 버리고 재시도 간격을 늘린다. 보낸 요청은 대기열 맨 앞에 남는다
func _drop_connection() -> void:
	if conn != null:
		conn.close()
		conn = null
	_inflight = false
	_retry_at = _now + _retry_ms
	_retry_ms = mini(_retry_ms * 2, RETRY_MAX_MS)


## 끊김·응답 없음: retry 요청은 다시 보내고, 아니면 OFFLINE으로 끝낸 뒤 프로필을 받아 맞춘다
func _fail() -> void:
	var q: Dictionary = _queue[0]
	_drop_connection()
	if q["retry"]:
		return
	_queue.pop_front()
	_queue_get()
	_call(q, false, {"code": "OFFLINE"})
