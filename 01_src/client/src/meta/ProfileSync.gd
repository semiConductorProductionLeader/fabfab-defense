class_name ProfileSync
extends RefCounted
## 프로필 서버 사본 맞추기 (구현사항 29 §5). 기기 저장(LocalMetaStore)이 기준 캐시이고,
## 이것은 부팅에 서버 것을 한 번 받고(더 새것이면 adopted), 바뀌면 올린다. 한 번에 요청 하나.

## 서버 것이 로컬보다 새것이다. 받는 쪽이 프로필에 넣는다
signal adopted(data: Dictionary, rev: int)

const PUSH_INTERVAL_MS := 2000
const RETRY_MS := 5000
const RETRY_MAX_MS := 60000
const IDLE_CLOSE_MS := 10000

var url := ""
var accounts: AccountStore
## () -> Profile
var profile_fn: Callable
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
var conn: ServerConnection

## advance의 누적 시계 (ms)
var _now := 0
var _need_get := false
var _dirty := false
var _dirty_since := 0
var _last_push := -PUSH_INTERVAL_MS
## 기다리는 응답 ("" 없음 | "get" | "put")
var _inflight := ""
var _push_now := false
var _retry_ms := RETRY_MS
var _retry_at := 0
var _last_activity := 0


func _init(p_url: String, p_accounts: AccountStore, p_profile_fn: Callable) -> void:
	url = p_url
	accounts = p_accounts
	profile_fn = p_profile_fn


## 부팅: 서버 것을 한 번 받는다
func start() -> void:
	_need_get = true


## 프로필이 바뀌었다 (MetaContext.save)
func mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_dirty_since = _now


## 앱이 멈춤: 기다리는 간격 없이 바로 올린다 (연결이 없으면 연다)
func flush() -> void:
	if not _dirty or _inflight != "":
		return
	if conn == null or conn.is_closed():
		_open()
	_send_put()


func advance(delta_sec: float) -> void:
	_now += roundi(delta_sec * 1000.0)
	if conn != null:
		_poll()
	if conn != null and conn.is_closed():
		conn = null
		if _inflight != "":
			_fail()
	_act()


func _poll() -> void:
	for m in conn.poll():
		# 연결 유지 pong·welcome은 활동이 아니다 (ServerConnection이 5초마다 ping, 6b-2 최종 리뷰 I2)
		if m.get("t") != "pong" and m.get("t") != "welcome":
			_last_activity = _now
		match m.get("t"):
			"registered":
				accounts.save(url, str(m["account_id"]), str(m["secret"]))
			"profile":
				_ok()
				_need_get = false
				_on_profile(m)
			"profile_saved":
				_ok()
				if (profile_fn.call() as Profile).rev <= int(m.get("rev", 0)):
					_dirty = false
			"profile_stale":
				_ok()
				_need_get = true
			"error":
				if m.get("code") == "AUTH_FAILED":
					# 서버 DB가 지워졌다 등: 새로 등록하고 받기부터 다시
					accounts.clear()
					_need_get = true
				_fail()
				return


func _on_profile(m: Dictionary) -> void:
	var rev := int(m.get("rev", 0))
	var data: Variant = m.get("data")
	var p: Profile = profile_fn.call()
	if data is Dictionary and rev > p.rev:
		_dirty = false
		adopted.emit(data, rev)
	elif p.rev > 0 and (not data is Dictionary or rev < p.rev):
		# 서버에 없거나 옛것: 바로 올린다 (rev 0 = 한 번도 저장 안 한 새 프로필은 첫 save 때)
		_dirty = true
		_push_now = true


func _act() -> void:
	if _inflight != "":
		return
	var want_put := _dirty and (_push_now or _now - maxi(_dirty_since, _last_push) >= PUSH_INTERVAL_MS)
	if not _need_get and not want_put:
		if conn != null and _now - _last_activity >= IDLE_CLOSE_MS:
			conn.close()
			conn = null
		return
	if conn == null:
		if _now < _retry_at:
			return
		_open()
	if _need_get:
		conn.send({"t": "profile_get"})
		_inflight = "get"
		_last_activity = _now
	else:
		_send_put()


func _open() -> void:
	conn = connection_factory.call()
	conn.open(url)
	for g in ServerProtocol.greeting(accounts.creds(url), true):
		conn.send(g)
	_last_activity = _now


func _send_put() -> void:
	var p: Profile = profile_fn.call()
	if p.rev < 1:
		_dirty = false
		return
	conn.send({"t": "profile_put", "rev": p.rev, "data": p.to_dict()})
	_inflight = "put"
	_push_now = false
	_last_push = _now
	_last_activity = _now


func _ok() -> void:
	_inflight = ""
	_retry_ms = RETRY_MS


## 연결을 버리고 재시도 간격을 늘린다. 못 받은 요청은 할 일로 남아 있다
func _fail() -> void:
	if conn != null:
		conn.close()
		conn = null
	_inflight = ""
	_retry_at = _now + _retry_ms
	_retry_ms = mini(_retry_ms * 2, RETRY_MAX_MS)
