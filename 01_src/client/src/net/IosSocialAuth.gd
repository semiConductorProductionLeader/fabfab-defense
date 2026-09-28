class_name IosSocialAuth
extends SocialAuth
## iOS 애플·구글 로그인 (구현사항 201 §3): FabSocialAuth GDExtension을 부른다.
## 애플은 AuthenticationServices, 구글은 웹 인증 창 + PKCE. 플러그인은 sign_in_done(ok, id_token, code, auth_code)로 답한다.
## auth_code는 애플 인가 코드 (244 §2 — 옛 플러그인은 인자 셋이라 기본값). 한 번에 하나만 연다.

## 구글 클라우드 iOS 클라이언트 ID (비밀이 아니다 — 토큰의 aud). 서버 AUTH_GOOGLE_CLIENT_IDS에도 넣는다.
## 비어 있으면 구글 버튼을 뺀다 (콘솔 등록 전에도 애플은 된다)
const GOOGLE_IOS_CLIENT_ID := "886303040048-cc777323h7ni9n71q4v9soubpl19v04r.apps.googleusercontent.com"

var _plugin: Object
var _google_client_id: String
var _pending := Callable()
var _auth_code := ""


func _init(plugin: Object, google_client_id: String = GOOGLE_IOS_CLIENT_ID) -> void:
	_plugin = plugin
	_google_client_id = google_client_id
	_plugin.connect("sign_in_done", _on_done)


## 애플 심사: 다른 소셜 로그인이 있으면 애플 로그인도 (181 §5). 애플을 먼저 둔다
func providers() -> Array:
	return ["apple"] if _google_client_id == "" else ["apple", "google"]


func sign_in(provider: String, nonce: String, cb: Callable) -> void:
	if not providers().has(provider):
		cb.call(false, "SIGN_IN_FAILED")
		return
	if _pending.is_valid():
		cb.call(false, "BUSY")
		return
	_pending = cb
	_auth_code = ""
	if provider == "apple":
		_plugin.call("signInApple", nonce)
	else:
		_plugin.call("signInGoogle", _google_client_id, nonce)


func last_auth_code() -> String:
	return _auth_code


func _on_done(ok: bool, token: String, code: String, auth_code: String = "") -> void:
	if not _pending.is_valid():
		return
	var cb := _pending
	_pending = Callable()
	if ok and token != "":
		_auth_code = auth_code
		cb.call(true, token)
	else:
		cb.call(false, code if code != "" else "SIGN_IN_FAILED")
