class_name SocialAuth
extends RefCounted
## 기기 로그인 창 (구현사항 181 §5): 구글·애플 ID 토큰을 받는다.
## 이 기본 구현은 쓸 수 있는 제공자가 없다 (실제 플러그인이 없는 출시 빌드 — 설정에 계정 줄이 안 보인다).
## 실제 구현(안드로이드 Credential Manager, iOS AuthenticationServices)은 콘솔 등록 뒤에 붙인다.


## 이 기기에서 쓸 수 있는 제공자 ("google", "apple")
func providers() -> Array:
	return []


## 로그인 창을 열고 cb(ok, id_token). nonce는 서버가 준 값 그대로 토큰에 싣는다
func sign_in(_provider: String, _nonce: String, cb: Callable) -> void:
	cb.call(false, "")


## 앱 기본: 디버그 빌드는 가짜, 아니면 없음
static func for_platform() -> SocialAuth:
	if OS.is_debug_build():
		return FakeSocialAuth.new()
	return SocialAuth.new()
