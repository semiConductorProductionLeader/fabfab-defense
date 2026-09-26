extends GutTest
## 구현사항 187 §3: 안드로이드 구글 로그인 (플러그인 자리에 가짜 객체)


class FakePlugin extends Object:
	signal sign_in_done(ok: bool, token: String, code: String)
	var calls: Array = []

	func signInGoogle(server_client_id: String, nonce: String) -> void:
		calls.append([server_client_id, nonce])


var plugin: FakePlugin
var auth: AndroidSocialAuth
var got: Array = []


func before_each() -> void:
	plugin = FakePlugin.new()
	auth = AndroidSocialAuth.new(plugin)
	got = []


func after_each() -> void:
	plugin.free()


func _cb(ok: bool, value: String) -> void:
	got.append([ok, value])


func test_providers_is_google_only() -> void:
	assert_eq(auth.providers(), ["google"])


func test_sign_in_passes_web_client_id_and_nonce() -> void:
	auth.sign_in("google", "n1", _cb)
	assert_eq(plugin.calls, [[AndroidSocialAuth.GOOGLE_SERVER_CLIENT_ID, "n1"]])
	assert_string_ends_with(AndroidSocialAuth.GOOGLE_SERVER_CLIENT_ID, ".apps.googleusercontent.com")
	assert_eq(got, [], "신호 전엔 답하지 않는다")
	plugin.sign_in_done.emit(true, "id-token", "")
	assert_eq(got, [[true, "id-token"]])
	plugin.sign_in_done.emit(true, "again", "")
	assert_eq(got.size(), 1, "한 번만")


func test_failure_and_cancel_pass_code() -> void:
	auth.sign_in("google", "n1", _cb)
	plugin.sign_in_done.emit(false, "", "CANCELLED")
	auth.sign_in("google", "n2", _cb)
	plugin.sign_in_done.emit(false, "", "NO_CREDENTIAL")
	auth.sign_in("google", "n3", _cb)
	plugin.sign_in_done.emit(true, "", "")
	assert_eq(got, [[false, "CANCELLED"], [false, "NO_CREDENTIAL"], [false, "SIGN_IN_FAILED"]])


func test_second_call_while_waiting_is_busy() -> void:
	auth.sign_in("google", "n1", _cb)
	auth.sign_in("google", "n2", _cb)
	assert_eq(got, [[false, "BUSY"]])
	assert_eq(plugin.calls.size(), 1)
	plugin.sign_in_done.emit(true, "tok", "")
	assert_eq(got[1], [true, "tok"], "첫 요청은 그대로 끝난다")


func test_other_provider_fails() -> void:
	auth.sign_in("apple", "n1", _cb)
	assert_eq(got, [[false, "SIGN_IN_FAILED"]])
	assert_eq(plugin.calls.size(), 0)
