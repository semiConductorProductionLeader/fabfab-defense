class_name SocialAuth
extends RefCounted
## 기기 로그인 창 (구현사항 181 §5): 구글·애플 ID 토큰을 받는다.
## 이 기본 구현은 쓸 수 있는 제공자가 없다 (실제 플러그인이 없는 출시 빌드 — 설정에 계정 줄이 안 보인다).
## 안드로이드는 AndroidSocialAuth (187), iOS는 IosSocialAuth (201).


## 이 기기에서 쓸 수 있는 제공자 ("google", "apple")
func providers() -> Array:
	return []


## 로그인 창을 열고 cb(ok, 성공이면 id_token · 실패면 코드). nonce는 서버가 준 값 그대로 토큰에 싣는다
## 실패 코드: CANCELLED(닫음), BUSY(이미 열림), NO_CREDENTIAL, SIGN_IN_FAILED 등 (187 §3)
func sign_in(_provider: String, _nonce: String, cb: Callable) -> void:
	cb.call(false, "SIGN_IN_FAILED")


## 마지막으로 성공한 로그인 창의 애플 인가 코드 (244 §3). 없으면 "". 서버가 애플 토큰을 받아 두었다가 계정 삭제 때 폐기한다
func last_auth_code() -> String:
	return ""


## 앱 기본: FabSocialAuth 플러그인이 있으면 그 플랫폼 것, 없으면 디버그 빌드는 가짜, 아니면 없음
static func for_platform() -> SocialAuth:
	var plugin: Object = Engine.get_singleton("FabSocialAuth") if Engine.has_singleton("FabSocialAuth") else null
	return pick(plugin, OS.get_name(), OS.is_debug_build())


## plugin = 싱글톤 FabSocialAuth (없으면 null). iOS는 GDExtension (201 §3), 그 밖은 안드로이드 플러그인 (187)
static func pick(plugin: Object, os_name: String, debug: bool) -> SocialAuth:
	if plugin != null:
		return IosSocialAuth.new(plugin) if os_name == "iOS" else AndroidSocialAuth.new(plugin)
	if debug:
		return FakeSocialAuth.new()
	return SocialAuth.new()
