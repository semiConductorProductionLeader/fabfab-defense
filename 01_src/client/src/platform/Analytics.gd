class_name Analytics
extends RefCounted
## 앱 이용 분석 (구현사항 337 §3): Firebase Analytics로 Google Ads가 첫 실행·행동으로 입찰하게. iOS는 보류 (341 §12 — 싱글톤은 있지만 Firebase가 없어 쉰다).
## 기본 구현 = 싱글톤이 없는 빌드(에디터·에뮬레이터·테스트): 보내지 않고 최근 이벤트만 `sent`에 남긴다.
## 진짜 = NativeAnalytics (싱글톤 FabAnalytics — 안드로이드 플러그인 337 §2, iOS 확장 341 §3. 이름·메서드가 같다).
## first_open은 SDK가 스스로 남긴다.
## 262 Telemetry(서버 모드에서 우리 DB)와 따로다 — 서버와 상관없이 Google로 간다. 계정 id·재화는 보내지 않는다.

const SINGLETON := "FabAnalytics"
## 보내는 이벤트 (§4 표). 이 밖의 이름은 버린다
const EVENTS := ["tutorial_begin", "tutorial_complete", "fab_match_start", "fab_wave10", "fab_daily_start"]
const MAX_SENT := 50
## Firebase 제한 안: 파라미터 이름 40자, 문자열 값 100자
const MAX_KEY := 40
const MAX_TEXT := 100

## 최근 보낸 이벤트 [{name, params}] (테스트·로그)
var sent: Array = []


## 이벤트 하나. 표에 없는 이름은 경고 후 버린다. 값은 int·float·bool·String만 (나머지 키는 뺀다)
func log_event(event: String, params := {}) -> void:
	if not EVENTS.has(event):
		push_warning("Analytics: 모르는 이벤트 " + event)
		return
	var p := clean_params(params)
	sent.append({"name": event, "params": p})
	if sent.size() > MAX_SENT:
		sent.pop_front()
	_send(event, p)


## 플러그인에 보내기 (기본: 없음)
func _send(_event: String, _params: Dictionary) -> void:
	pass


## 키는 [a-z0-9_] 40자, 문자열 값은 100자로 자른다. 다른 종류의 값은 뺀다
static func clean_params(params: Dictionary) -> Dictionary:
	var out := {}
	for k: Variant in params:
		var key := _word(str(k), MAX_KEY)
		if key == "":
			continue
		var v: Variant = params[k]
		match typeof(v):
			TYPE_INT, TYPE_FLOAT, TYPE_BOOL:
				out[key] = v
			TYPE_STRING, TYPE_STRING_NAME:
				out[key] = str(v).left(MAX_TEXT)
	return out


static func _word(s: String, n: int) -> String:
	var out := ""
	for ch in s.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
	return out.left(n)


## 337 §3: 싱글톤 FabAnalytics(안드로이드·iOS)가 있으면 진짜, 없으면 기본 (보내지 않음)
static func for_platform() -> Analytics:
	if Engine.has_singleton(SINGLETON):
		return NativeAnalytics.new(Engine.get_singleton(SINGLETON))
	return Analytics.new()
