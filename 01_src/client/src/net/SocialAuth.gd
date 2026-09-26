class_name SocialAuth
extends RefCounted
## 기기 로그인 창 (구현사항 181 §5): 구글·애플 ID 토큰을 받는다.
## 이 기본 구현은 쓸 수 있는 제공자가 없다 (실제 플러그인이 없는 출시 빌드 — 설정에 계정 줄이 안 보인다).
## 안드로이드는 AndroidSocialAuth (187). iOS AuthenticationServices는 나중에 붙인다.


## 이 기기에서 쓸 수 있는 제공자 ("google", "apple")
func providers() -> Array:
	return []


## 로그인 창을 열고 cb(ok, 성공이면 id_token · 실패면 코드). nonce는 서버가 준 값 그대로 토큰에 싣는다
## 실패 코드: CANCELLED(닫음), BUSY(이미 열림), NO_CREDENTIAL, SIGN_IN_FAILED 등 (187 §3)
func sign_in(_provider: String, _nonce: String, cb: Callable) -> void:
	cb.call(false, "SIGN_IN_FAILED")


## 앱 기본: 안드로이드 플러그인이 있으면 그것, 없으면 디버그 빌드는 가짜, 아니면 없음
static func for_platform() -> SocialAuth:
	if Engine.has_singleton("FabSocialAuth"):
		return AndroidSocialAuth.new(Engine.get_singleton("FabSocialAuth"))
	if OS.is_debug_build():
		return FakeSocialAuth.new()
	return SocialAuth.new()
