extends GutTest
## 구현사항 181 §5: 설정의 계정 줄 (구글·애플 로그인 연결), 다른 계정이면 확인 뒤 계정 바꾸기

const PATH := "user://test_account_link_profile.json"
const E := 1788220800

var app: App


func before_each() -> void:
	TranslationServer.set_locale("ko")


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func after_all() -> void:
	TranslationServer.set_locale("en")


func _lobby(server: bool) -> LobbyScreen:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	# 처음 이름 정하기 창(274·278)은 test_nickname_intro가 본다: 기기 값·계정 값 모두 본 것으로
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	# 시작 로그인 판은 test_start_login_flow가 본다 (201 §2): 타이틀 → 로비
	c.profile.settings["start_login_done"] = true
	c.social = FakeSocialAuth.new()
	c.connection_factory = func() -> ServerConnection: return FakeServerConnection.new()
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray(["--server=ws://test:8080/ws"]) if server else PackedStringArray())
	(app.current as TitleScreen).tap()
	if server:
		# 부팅 profile_get에 답해야 다음 요청이 나간다 (ServerMeta 대기열)
		_conn().push({"t": "profile", "rev": 1, "data": {"nick_intro_seen": true}})
		app.ctx.advance(0.016)
	return app.current as LobbyScreen


func _conn() -> FakeServerConnection:
	app.ctx.advance(0.016)
	return app.ctx.server.conn as FakeServerConnection


## 보낸 마지막 auth 요청에 답한다
func _answer_auth(op: String, reply: Dictionary) -> void:
	var c := _conn()
	var sent: Array = c.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth")
	assert_false(sent.is_empty(), "auth 요청을 보냈다")
	var last: Dictionary = sent.back()
	assert_eq(last["op"], op)
	var m := {"t": "auth_result", "id": last["id"]}
	m.merge(reply)
	c.push(m)
	app.ctx.advance(0.016)
	app.ctx.advance(0.016)


func _toast(l: LobbyScreen) -> String:
	return l.toast.text_label.text if l.toast.visible else ""


func test_no_account_row_without_server() -> void:
	var l := _lobby(false)
	assert_true(l.settings.account_buttons.is_empty())
	assert_eq(l.settings.patch_notes_button.position.y, 840.0 + SettingsOverlay.NICK_ROW, "원래 배치 그대로 (내 이름 줄 아래, 272)")


func test_account_row_shows_providers_and_linked_state() -> void:
	var l := _lobby(true)
	var s := l.settings
	assert_eq(s.account_buttons.keys(), ["google", "apple"])
	assert_eq(s.account_buttons["google"].text, "구글로 연결")
	assert_eq(s.account_buttons["apple"].text, "Apple로 로그인")
	assert_true(s.account_buttons["apple"] is AppleSignInButton, "201 바뀜 1: 애플 로그인 버튼 모양")
	assert_true(s.account_buttons["apple"].apple_style)
	assert_eq(s.account_buttons["apple"].size, s.account_buttons["google"].size, "구글 반쪽과 같은 크기")
	assert_eq(s.account_buttons["apple"].layout_parts()["box"].size, s.account_buttons["google"].size, "보이는 검은 칸도 같은 크기")
	assert_gt(s.patch_notes_button.position.y, s.account_buttons["google"].position.y, "계정 줄 아래로")
	var bottom := s.license_button.position.y + s.license_button.size.y
	assert_lt(bottom, s.panel.size.y, "창 안에")
	assert_lt(s.panel.position.y + s.panel.size.y, 1920.0, "화면 안에")
	app.ctx.linked = ["google"]
	app.ctx.account_changed.emit()
	assert_eq(s.account_buttons["google"].text, "구글 연결됨")
	assert_true(s.account_buttons["google"].disabled)
	assert_false(s.account_buttons["apple"].disabled)


func test_opening_settings_asks_status() -> void:
	var l := _lobby(true)
	l.settings.open()
	_answer_auth("status", {"ok": true, "linked": ["apple"]})
	assert_eq(app.ctx.linked, ["apple"])
	assert_eq(l.settings.account_buttons["apple"].text, "Apple 연결됨")
	assert_false(l.settings.account_buttons["apple"].apple_style, "연결됨은 로그인 버튼이 아니라 보통 버튼 글")
	assert_true(l.settings.account_buttons["apple"].disabled)


func test_link_success_shows_toast() -> void:
	var l := _lobby(true)
	l.settings.open()
	_answer_auth("status", {"ok": true, "linked": []})
	l.settings.account_buttons["google"].pressed.emit()
	_answer_auth("nonce", {"ok": true, "nonce": "n1"})
	_answer_auth("link", {"ok": true, "linked": ["google"]})
	assert_eq(_toast(l), "계정을 연결했어요")
	assert_true(l.settings.account_buttons["google"].disabled)


func test_link_failure_shows_toast() -> void:
	var l := _lobby(true)
	l.settings.account_buttons["google"].pressed.emit()
	_answer_auth("nonce", {"ok": true, "nonce": "n1"})
	_answer_auth("link", {"ok": false, "code": "BAD_TOKEN"})
	assert_eq(_toast(l), "연결하지 못했어요")


func test_cancelled_sign_in_does_nothing() -> void:
	var l := _lobby(true)
	(app.ctx.social as FakeSocialAuth).cancel = true
	l.settings.account_buttons["google"].pressed.emit()
	_answer_auth("nonce", {"ok": true, "nonce": "n1"})
	assert_eq(_toast(l), "")
	assert_false(l.confirm.visible)


func test_linked_elsewhere_confirms_then_switches() -> void:
	var l := _lobby(true)
	l.settings.open()
	_answer_auth("status", {"ok": true, "linked": []})
	l.settings.account_buttons["google"].pressed.emit()
	_answer_auth("nonce", {"ok": true, "nonce": "n1"})
	_answer_auth("link", {"ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	assert_true(l.confirm.visible, "바꿀지 묻는다")
	assert_string_contains(l.confirm.message_label.text, "게스트 진행은 사라져요")
	l.confirm.ok_button.pressed.emit()
	app.ctx.advance(0.016)
	var sw: Dictionary = _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth").back()
	assert_eq(sw["op"], "switch")
	assert_eq(sw["ticket"], "tk")
	_answer_auth("switch", {"ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	assert_eq(_toast(l), "계정을 바꿨어요")
	assert_eq(app.ctx.accounts.creds("ws://test:8080/ws")["account_id"], "ZZZZZZZZZZ")


func test_linked_elsewhere_cancel_keeps_account() -> void:
	var l := _lobby(true)
	l.settings.account_buttons["google"].pressed.emit()
	_answer_auth("nonce", {"ok": true, "nonce": "n1"})
	_answer_auth("link", {"ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	l.confirm.cancel_button.pressed.emit()
	app.ctx.advance(0.016)
	var ops: Array = _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth").map(
		func(m: Dictionary) -> String: return m["op"])
	assert_does_not_have(ops, "switch")


## 187 §3: 로그인 창 실패(취소 아님)는 알림
func test_sign_in_failure_shows_toast() -> void:
	var l := _lobby(true)
	app.ctx.social = SocialAuth.new()
	l.settings.account_buttons["google"].pressed.emit()
	_answer_auth("nonce", {"ok": true, "nonce": "n1"})
	assert_eq(_toast(l), "연결하지 못했어요")


func test_busy_does_nothing() -> void:
	var l := _lobby(true)
	l.settings.account_buttons["google"].pressed.emit()
	l.settings.account_buttons["google"].pressed.emit()
	assert_eq(_toast(l), "")
