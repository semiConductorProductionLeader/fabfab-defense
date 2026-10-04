class_name AppUpdate
extends RefCounted
## 업데이트 유도 (구현사항 291 §5-1): 서버가 welcome에 준 앱 버전 정책(플랫폼마다 min·latest)과 이 앱의 마케팅 버전
## (application/config/version)을 비교한다. min 아래 = 강제(닫을 수 없음), latest 아래 = 권장(실행마다 한 번).
## 서버가 판 시작을 UPDATE_REQUIRED로 거절해도 강제 (이 실행 동안, 받을 새 버전이 있을 때만).

## 강제·권장이 바뀌었다 (App이 창을 고른다)
signal changed

const IOS_APP_ID := "6816638757"
const ANDROID_PACKAGE := "com.factoryjam.fabfabdefense"

## 이 앱의 마케팅 버전 (테스트가 바꾼다)
var app_version: String = str(ProjectSettings.get_setting("application/config/version", ""))
## 정책으로 강제 (정책이 다시 오면 다시 계산 — 운영자가 min을 내리면 풀린다)
var forced_by_policy := false
## 서버가 UPDATE_REQUIRED (이 실행 동안 그대로)
var forced_by_server := false
## 권장 (latest 아래)
var recommended := false
## 권장 창을 이번 실행에서 보였다 (291 §5-2: 실행마다 한 번)
var recommend_shown := false


func forced() -> bool:
	return forced_by_policy or forced_by_server


## 서버 정책 {ios: {min, latest}, android: {…}}. os_name = OS.get_name() (iOS·Android 말고는 보지 않는다)
func apply_policy(app: Variant, os_name: String) -> void:
	var f := false
	var r := false
	var pf := platform(os_name)
	if app is Dictionary and pf != "" and (app as Dictionary).get(pf) is Dictionary and valid(app_version):
		var p: Dictionary = app[pf]
		var lo := str(p.get("min", ""))
		var hi := str(p.get("latest", ""))
		f = valid(lo) and compare(app_version, lo) < 0
		r = valid(hi) and compare(app_version, hi) < 0
	if f == forced_by_policy and r == recommended:
		return
	forced_by_policy = f
	recommended = r
	changed.emit()


## 서버가 판 시작을 UPDATE_REQUIRED로 거절했다 (289 §1-2 → 291 §5-4). 받을 새 버전이 있을 때만 강제
## (스토어가 있는 플랫폼이고 정책 latest·min이 이 앱보다 높음). 강제했으면 true, 아니면 false (부르는 쪽이 예전 안내 글)
func require(os_name: String) -> bool:
	if forced_by_server:
		return true
	if not can_update(os_name):
		return false
	forced_by_server = true
	changed.emit()
	return true


## 스토어에 이 앱보다 새 버전이 있다고 서버가 알렸다 (권장 또는 정책 강제)
func can_update(os_name: String) -> bool:
	return platform(os_name) != "" and (recommended or forced_by_policy)


## 권장 창을 띄울 차례인가 (강제가 아니고 이번 실행에서 아직)
func should_recommend() -> bool:
	return recommended and not forced() and not recommend_shown


static func platform(os_name: String) -> String:
	match os_name:
		"iOS":
			return "ios"
		"Android":
			return "android"
	return ""


## 숫자 마디로 시작하는 버전 ("1.0.2", "1.0.1-beta"). 빈 값·숫자 아닌 마디는 틀림 (정책 없음으로 본다)
static func valid(v: String) -> bool:
	if v.is_empty():
		return false
	for part in _core(v).split("."):
		if part.is_empty() or not part.is_valid_int() or part.begins_with("-") or part.begins_with("+"):
			return false
	return true


## 점으로 나눈 숫자 마디를 왼쪽부터 (없는 마디는 0). 1.0.10 > 1.0.9, 1.0 = 1.0.0
static func compare(a: String, b: String) -> int:
	var x := _core(a).split(".")
	var y := _core(b).split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return -1 if p < q else 1
	return 0


## 숫자·점으로 된 앞부분 ("1.0.1-beta" → "1.0.1")
static func _core(v: String) -> String:
	var n := 0
	while n < v.length() and (v[n] == "." or (v[n] >= "0" and v[n] <= "9")):
		n += 1
	return v.substr(0, n)


## 스토어 주소 (앞부터 열어 본다). 에디터·데스크톱은 빈 배열
static func store_urls(os_name: String) -> Array:
	match platform(os_name):
		"ios":
			return ["itms-apps://apps.apple.com/app/id" + IOS_APP_ID, "https://apps.apple.com/app/id" + IOS_APP_ID]
		"android":
			return ["market://details?id=" + ANDROID_PACKAGE,
				"https://play.google.com/store/apps/details?id=" + ANDROID_PACKAGE]
	return []


## 스토어를 연다. open_fn(url) -> Error (기본 OS.shell_open)가 OK일 때까지 차례로. 연 주소, 없으면 ""
static func open_store(os_name: String, open_fn: Callable = Callable()) -> String:
	var f := open_fn if open_fn.is_valid() else func(u: String) -> Error: return OS.shell_open(u)
	var urls := store_urls(os_name)
	if urls.is_empty():
		print("AppUpdate: 이 플랫폼(%s)에는 스토어가 없다" % os_name)
		return ""
	for u in urls:
		if f.call(u) == OK:
			return u
	printerr("AppUpdate: 스토어를 열지 못함 ", urls)
	return ""
