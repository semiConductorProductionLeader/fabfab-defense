class_name CrashReport
extends RefCounted
## 오류·크래시 보고 (구현사항 262 §6): Sentry Godot SDK (addons/sentry). 출시 빌드이고 DSN이 있을 때만 켠다.
## SDK 클래스 이름을 직접 쓰지 않는다 — 확장이 없는 플랫폼(리눅스 CI·서버 컨테이너)·뺀 프리셋에서도 파싱된다.
## 보내는 사람 정보는 계정 id 하나뿐 (없으면 "none" — SDK가 무작위 설치 id를 만들지 않게).

const DSN_SETTING := "fabdefense/crash/sentry_dsn"
const RELEASE_PREFIX := "fabfab-defense@"
## 빌드 식별자 파일 (tools/write_build_info.sh가 내보내기 직전에 씀): "<git 짧은 커밋> <UTC 시각>"
const BUILD_INFO_PATH := "res://build_info.txt"
const NO_ACCOUNT := "none"
## 계정이 바뀌었나 보는 간격 (초)
const USER_CHECK_SEC := 5.0

static var _on := false
static var _user := ""
static var _check := 0.0


## 켤 조건 (262 §6-2). 인자는 테스트가 바꾼다
static func should_enable(template: bool, debug: bool, headless: bool, dsn: String, has_sdk: bool) -> bool:
	return template and not debug and not headless and dsn.strip_edges() != "" and has_sdk


static func dsn() -> String:
	return str(ProjectSettings.get_setting_with_override(DSN_SETTING)) if ProjectSettings.has_setting(DSN_SETTING) else ""


static func app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


static func enabled() -> bool:
	return _on


## 빌드 식별자 (dist): build_info.txt의 첫 낱말 (git 짧은 커밋, 커밋 안 된 변경이면 뒤에 "+"). 없으면 "" (에디터·테스트)
static func build_id(path: String = BUILD_INFO_PATH) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var first := FileAccess.get_file_as_string(path).strip_edges().get_slice(" ", 0)
	return first.validate_filename() if first != "" else ""


## App.boot: 조건이 맞으면 SDK를 켜고 계정 id를 넣는다. 아니면 아무것도 안 한다
static func start(ctx: MetaContext) -> void:
	if _on:
		return
	var has_sdk := Engine.has_singleton("SentrySDK") and ClassDB.class_exists("SentryOptions")
	if not should_enable(OS.has_feature("template"), OS.is_debug_build(), DisplayServer.get_name() == "headless", dsn(),
			has_sdk):
		return
	var sdk: Object = Engine.get_singleton("SentrySDK")
	sdk.call("init", func(o: Object) -> void: configure(o, dsn(), app_version(), build_id()))
	_on = sdk.call("is_enabled") == true
	if _on:
		for k: String in tags():
			sdk.call("set_tag", k, tags()[k])
		sync_user(ctx.account_id() if ctx != null else "")


## 오류마다 붙는 태그 (262 §6-3 바뀜 1): 판 데이터 해시 — 어느 데이터 판에서 난 오류인지 (설정 창의 "데이터 %s"와 같은 값)
## 데이터를 바꾼 뒤 (329 §4-5): 판 데이터 해시 태그를 새 값으로
static func refresh_tags() -> void:
	if not _on:
		return
	var sdk: Object = Engine.get_singleton("SentrySDK")
	for k: String in tags():
		sdk.call("set_tag", k, tags()[k])


static func tags() -> Dictionary:
	return {"data_hash": "%06x" % (DataFiles.data_hash() & 0xFFFFFF)}


## SentryOptions에 넣을 값 (262 §6-3). 없는 속성은 건너뛴다 (SDK 판이 바뀌어도 시작은 된다).
## dist = 빌드 식별자(git 커밋) — 같은 release(1.0.0)의 빌드를 가른다. 빈 값이면 넣지 않는다
static func options(p_dsn: String, version: String, dist: String = "") -> Dictionary:
	var o := {
		"dsn": p_dsn,
		"release": RELEASE_PREFIX + version,
		"environment": "production",
		"debug": false,
		"send_default_pii": false,
		"attach_log": false,
		"attach_screenshot": false,
		"attach_scene_tree": false,
		"traces_sample_rate": 0.0,
	}
	if dist != "":
		o["dist"] = dist
	return o


static func configure(o: Object, p_dsn: String, version: String, dist: String = "") -> void:
	var opts := options(p_dsn, version, dist)
	for k: String in opts:
		if k in o:
			o.set(k, opts[k])
	# 지역 변수 값·일반 로그를 싣지 않는다 (SDK 기본도 꺼짐 — 바뀌어도 꺼 둔다). 옛 enable_logs는 2.x에서 쓰지 않는다
	var logger: Variant = o.get("godot_logger") if "godot_logger" in o else null
	if logger is Object:
		var lo := logger as Object
		if "include_variables" in lo:
			lo.set("include_variables", false)
		if "log_mask" in lo:
			lo.set("log_mask", 0)


## 계정 id만 사용자로 (없으면 "none"). 같은 값이면 다시 넣지 않는다
static func sync_user(account_id: String) -> void:
	if not _on:
		return
	var id := account_id if account_id != "" else NO_ACCOUNT
	if id == _user or not ClassDB.class_exists("SentryUser"):
		return
	var u: Object = ClassDB.instantiate("SentryUser")
	u.call("set_id", id)
	Engine.get_singleton("SentrySDK").call("set_user", u)
	_user = id


## 매 프레임 (MetaContext.advance): 켜져 있을 때만 몇 초마다 계정 id를 본다
static func advance(delta_sec: float, ctx: MetaContext) -> void:
	if not _on:
		return
	_check -= delta_sec
	if _check > 0.0:
		return
	_check = USER_CHECK_SEC
	sync_user(ctx.account_id())
