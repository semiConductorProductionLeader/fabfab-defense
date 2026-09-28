extends GutTest
## 구현사항 201 §3: iOS 애플·구글 로그인 (플러그인 자리에 가짜 객체), 플랫폼 고르기


class FakePlugin extends Object:
	signal sign_in_done(ok: bool, token: String, code: String)
	var calls: Array = []

	func signInApple(nonce: String) -> void:
		calls.append(["apple", nonce])

	func signInGoogle(client_id: String, nonce: String) -> void:
		calls.append(["google", client_id, nonce])


## 244 §2: 새 플러그인은 네 번째 인자로 애플 인가 코드를 준다
class FakePlugin4 extends Object:
	signal sign_in_done(ok: bool, token: String, code: String, auth_code: String)
	var calls: Array = []

	func signInApple(nonce: String) -> void:
		calls.append(["apple", nonce])

	func signInGoogle(client_id: String, nonce: String) -> void:
		calls.append(["google", client_id, nonce])


const CID := "123-abc.apps.googleusercontent.com"

var plugin: FakePlugin
var got: Array = []


func before_each() -> void:
	plugin = FakePlugin.new()
	got = []


func after_each() -> void:
	plugin.free()


func _cb(ok: bool, value: String) -> void:
	got.append([ok, value])


func test_providers_apple_first_and_google_needs_client_id() -> void:
	assert_eq(IosSocialAuth.new(plugin, CID).providers(), ["apple", "google"], "애플 심사: 애플도, 먼저")
	assert_eq(IosSocialAuth.new(plugin, "").providers(), ["apple"], "iOS 클라이언트 id 전에는 애플만")
	assert_eq(IosSocialAuth.new(plugin).providers(), ["apple", "google"], "기본 빌드는 등록한 iOS 클라이언트 id로 구글도")
	assert_true(IosSocialAuth.GOOGLE_IOS_CLIENT_ID.ends_with(".apps.googleusercontent.com"))


func test_apple_passes_raw_nonce() -> void:
	var a := IosSocialAuth.new(plugin, CID)
	a.sign_in("apple", "n1", _cb)
	assert_eq(plugin.calls, [["apple", "n1"]])
	plugin.sign_in_done.emit(true, "jwt-a", "")
	assert_eq(got, [[true, "jwt-a"]])


func test_google_passes_ios_client_id() -> void:
	var a := IosSocialAuth.new(plugin, CID)
	a.sign_in("google", "n2", _cb)
	assert_eq(plugin.calls, [["google", CID, "n2"]])
	plugin.sign_in_done.emit(false, "", "CANCELLED")
	assert_eq(got, [[false, "CANCELLED"]])


func test_busy_and_unknown_provider() -> void:
	var a := IosSocialAuth.new(plugin, "")
	a.sign_in("google", "n", _cb)
	assert_eq(got, [[false, "SIGN_IN_FAILED"]], "클라이언트 id 없으면 구글 실패")
	a.sign_in("apple", "n", _cb)
	a.sign_in("apple", "n", _cb)
	assert_eq(got[1], [false, "BUSY"])
	plugin.sign_in_done.emit(false, "", "")
	assert_eq(got[2], [false, "SIGN_IN_FAILED"], "빈 코드는 실패")


func test_pick_by_platform() -> void:
	assert_true(SocialAuth.pick(plugin, "iOS", true) is IosSocialAuth)
	assert_true(SocialAuth.pick(plugin, "Android", false) is AndroidSocialAuth)
	assert_true(SocialAuth.pick(null, "macOS", true) is FakeSocialAuth)
	var none := SocialAuth.pick(null, "iOS", false)
	assert_false(none is FakeSocialAuth)
	assert_eq(none.providers(), [], "플러그인 없는 출시 빌드")


## 244 §3: 새 플러그인(인자 넷)의 인가 코드를 last_auth_code로, 실패·새 로그인이면 비운다
func test_new_plugin_passes_auth_code() -> void:
	var p4 := FakePlugin4.new()
	var a := IosSocialAuth.new(p4, CID)
	assert_eq(a.last_auth_code(), "")
	a.sign_in("apple", "n1", _cb)
	p4.sign_in_done.emit(true, "jwt-a", "", "code-a")
	assert_eq(got, [[true, "jwt-a"]], "콜백 모양은 그대로")
	assert_eq(a.last_auth_code(), "code-a")
	a.sign_in("apple", "n2", _cb)
	assert_eq(a.last_auth_code(), "", "새 로그인을 시작하면 비운다")
	p4.sign_in_done.emit(false, "", "CANCELLED", "")
	assert_eq(got[1], [false, "CANCELLED"])
	assert_eq(a.last_auth_code(), "")
	a.sign_in("google", "n3", _cb)
	p4.sign_in_done.emit(true, "jwt-g", "", "")
	assert_eq(a.last_auth_code(), "", "구글은 코드 없음")
	p4.free()


## 옛 플러그인(인자 셋)도 그대로 받는다 — 코드 없음
func test_old_plugin_without_auth_code() -> void:
	var a := IosSocialAuth.new(plugin, CID)
	a.sign_in("apple", "n1", _cb)
	plugin.sign_in_done.emit(true, "jwt-a", "")
	assert_eq(got, [[true, "jwt-a"]])
	assert_eq(a.last_auth_code(), "")
	assert_eq(SocialAuth.new().last_auth_code(), "", "기본 구현은 코드 없음")
