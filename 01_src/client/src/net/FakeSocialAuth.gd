class_name FakeSocialAuth
extends SocialAuth
## 개발용 로그인 (구현사항 181 §5): 서버의 auth.fake-tokens가 받는 fake:<sub>:<nonce> 토큰을 만든다

var sub := "dev"
## 참이면 로그인 창을 닫은 것처럼
var cancel := false


func providers() -> Array:
	return ["google", "apple"]


func sign_in(_provider: String, nonce: String, cb: Callable) -> void:
	if cancel:
		cb.call(false, "CANCELLED")
	else:
		cb.call(true, "fake:%s:%s" % [sub, nonce])
