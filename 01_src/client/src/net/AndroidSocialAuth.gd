class_name AndroidSocialAuth
extends SocialAuth
## 안드로이드 구글 로그인 (구현사항 187 §3): FabSocialAuth 플러그인(Credential Manager)을 부른다.
## 플러그인은 sign_in_done(ok, id_token, code)로 답한다. 한 번에 하나만 연다.

## 구글 클라우드 웹 클라이언트 ID (비밀이 아니다 — 토큰의 aud). 서버 AUTH_GOOGLE_CLIENT_IDS와 같아야 한다
const GOOGLE_SERVER_CLIENT_ID := "886303040048-38pmcu4e5rt15jo57tqli2csub9r05em.apps.googleusercontent.com"

var _plugin: Object
var _pending := Callable()


func _init(plugin: Object) -> void:
	_plugin = plugin
	_plugin.connect("sign_in_done", _on_done)


func providers() -> Array:
	return ["google"]


func sign_in(provider: String, nonce: String, cb: Callable) -> void:
	if provider != "google":
		cb.call(false, "SIGN_IN_FAILED")
		return
	if _pending.is_valid():
		cb.call(false, "BUSY")
		return
	_pending = cb
	_plugin.call("signInGoogle", GOOGLE_SERVER_CLIENT_ID, nonce)


func _on_done(ok: bool, token: String, code: String) -> void:
	if not _pending.is_valid():
		return
	var cb := _pending
	_pending = Callable()
	if ok and token != "":
		cb.call(true, token)
	else:
		cb.call(false, code if code != "" else "SIGN_IN_FAILED")
