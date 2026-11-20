class_name Telemetry
extends RefCounted
## 플레이 기록 (구현사항 262 §3): 서버 모드에서만 모아, ServerMeta가 이미 연 연결에 묶어 얹는다.
## 판(Sim)·데이터 해시·판 연결과 상관없다. 보내지 못해도 게임에는 아무 일도 없다 (알림·재시도 창 없음).
## 계정 id는 넣지 않는다 — 서버가 로그인한 연결의 계정을 붙인다. 기기 id·광고 id를 만들지 않는다.

const MAX_QUEUE := 200
const BATCH := 50
## 앞 보내기에서 이만큼 지나야 다음 묶음
const SEND_GAP_MS := 5000
## 파일에서 읽을 때 이보다 오래된 이벤트는 버린다
const MAX_AGE_MS := 7 * 24 * 3600 * 1000
## 이만큼 넘게 뒤에 있다가 돌아오면 새 세션
const NEW_SESSION_MS := 30 * 60 * 1000
const DEFAULT_PATH := "user://telemetry.json"
## 서버 PlayEvents.NAMES와 같다 (파일에서 읽을 때 거른다). retry = 339 §6, daily = 340 §7, push = 343 §7
const NAMES := ["app_open", "session_end", "screen", "tutorial", "match_start", "match_wait", "ad", "review", "wave", "login", "coach",
	"retry", "daily", "push"]

## 저장 파일 ("" = 메모리만, 테스트)
var path := ""
## 보낼 연결 (null = 서버 없음 → 모으지 않는다)
var server: ServerMeta
## 유닉스 ms (테스트가 바꾼다)
var now_ms_fn: Callable = func() -> int: return int(Time.get_unix_time_from_system() * 1000.0)
var app_version := ""
var os_name := ""
var rng := RandomNumberGenerator.new()
var session := ""

var _queue: Array = []
## 날아가는 묶음 (답을 기다림)
var _inflight: Array = []
## 비우기 세대: 비운 뒤 온 실패 답이 묶음을 되살리지 않게
var _gen := 0
## advance 누적 시계 (보내기 간격)
var _clock_ms := 0
var _last_send := -SEND_GAP_MS
## 이 세션의 앞 화면 누적 ms (끝난 구간 합)
var _fg_ms := 0
## 앞 화면 시작 (유닉스 ms, -1 = 뒤에 있음·시작 전)
var _fg_since := -1
## 뒤로 간 때 (-1 = 없음)
var _bg_at := -1
## 이 설치에서 app_open을 이미 보냈나 (기기 파일의 표시)
var _first_done := false
var _last_screen := ""


func _init(p_path := "") -> void:
	path = p_path
	app_version = str(ProjectSettings.get_setting("application/config/version", ""))
	os_name = OS.get_name()
	rng.randomize()
	_load()


func enabled() -> bool:
	return server != null


## 이벤트 하나. 서버 모드가 아니면 아무것도 안 한다. k·k2는 [a-z0-9_] 32자까지 (서버가 거른다)
func track(n: String, k := "", k2 := "", v := 0) -> void:
	if server == null:
		return
	if session == "":
		_new_session()
	_queue.append({"n": n, "k": k, "k2": k2, "v": maxi(0, v), "ts": int(now_ms_fn.call()), "s": session})
	while _queue.size() > MAX_QUEUE:
		_queue.pop_front()


## 앱 시작 (App.boot)
func app_open(locale: String) -> void:
	if server == null:
		return
	_new_session()
	var first := not _first_done
	_first_done = true
	track("app_open", locale, "first" if first else "")
	_fg_ms = 0
	_fg_since = int(now_ms_fn.call())
	_bg_at = -1
	if first:
		save()  # 첫 실행 표시를 바로 남긴다 (뒤로 가기 전에 꺼져도 다음에 또 first가 아니게)


## 앱이 뒤로 갈 때·닫을 때: 세션 길이를 적고 대기열을 파일로
func pause() -> void:
	if server == null:
		return
	if _fg_since >= 0:
		var now := int(now_ms_fn.call())
		_fg_ms += maxi(0, now - _fg_since)
		_fg_since = -1
		_bg_at = now
		track("session_end", "", "", _fg_ms / 1000)
	save()


## 앱이 앞으로 돌아옴: 오래 뒤에 있었으면 새 세션
func resume(locale: String) -> void:
	if server == null or _fg_since >= 0:
		return
	var now := int(now_ms_fn.call())
	if _bg_at >= 0 and now - _bg_at > NEW_SESSION_MS:
		_new_session()
		_fg_ms = 0
		_last_screen = ""
		track("app_open", locale, "resume")
	_fg_since = now
	_bg_at = -1


## 화면이 바뀜 (같은 화면을 잇달아 적지 않는다)
func screen(name: String) -> void:
	if name == _last_screen:
		return
	_last_screen = name
	track("screen", name)


## 계정 삭제·로그아웃 (262 §3-1): 대기열·날아가는 묶음을 버린다
func clear() -> void:
	_queue = []
	_inflight = []
	_gen += 1
	save()


func pending_count() -> int:
	return _queue.size() + _inflight.size()


## 매 프레임 (MetaContext.advance)
func advance(delta_sec: float) -> void:
	_clock_ms += roundi(delta_sec * 1000.0)
	if server == null or _queue.is_empty() or not _inflight.is_empty():
		return
	if _clock_ms - _last_send < SEND_GAP_MS or not server.events_ready():
		return
	var batch := _queue.slice(0, BATCH)
	var gen := _gen
	var payload := {"app": app_version, "os": os_name, "ev": batch}
	if server.send_events(payload, func(ok: bool, _m: Dictionary) -> void: _on_result(gen, ok)):
		_queue = _queue.slice(batch.size())
		_inflight = batch
		_last_send = _clock_ms


## 답(서버가 거절한 것도)이면 묶음을 버리고, 끊김·시간 넘김이면 대기열 앞으로 돌린다
func _on_result(gen: int, ok: bool) -> void:
	if gen != _gen:
		return
	if not ok:
		_queue = _inflight + _queue
		while _queue.size() > MAX_QUEUE:
			_queue.pop_front()
	_inflight = []


func _new_session() -> void:
	session = "%08x" % rng.randi()


func save() -> void:
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"first_done": _first_done, "queue": _inflight + _queue}))
	f.close()


## 파일을 다시 읽는다 (테스트가 시계를 바꾼 뒤)
func reload() -> void:
	_queue = []
	_inflight = []
	_first_done = false
	_load()


func _load() -> void:
	if path == "" or not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return
	var d: Dictionary = json.data
	_first_done = d.get("first_done") == true
	var q: Variant = d.get("queue")
	if not q is Array:
		return
	var oldest := int(now_ms_fn.call()) - MAX_AGE_MS
	for e: Variant in q:
		var ev := _event(e)
		if not ev.is_empty() and int(ev["ts"]) >= oldest:
			_queue.append(ev)
	while _queue.size() > MAX_QUEUE:
		_queue.pop_front()


## 파일에서 읽은 이벤트 하나 (모양이 틀리면 {}). JSON 숫자는 실수로 읽히므로 정수로 바꾼다
static func _event(e: Variant) -> Dictionary:
	if not e is Dictionary:
		return {}
	var d: Dictionary = e
	if not NAMES.has(d.get("n")):
		return {}
	for k in ["k", "k2", "s"]:
		if not d.get(k) is String:
			return {}
	for k in ["v", "ts"]:
		if not (d.get(k) is float or d.get(k) is int):
			return {}
	return {"n": d["n"], "k": d["k"], "k2": d["k2"], "v": int(d["v"]), "ts": int(d["ts"]), "s": d["s"]}
