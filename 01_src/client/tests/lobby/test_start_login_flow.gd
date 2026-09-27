extends GutTest
## 구현사항 201 §2: 타이틀 → 시작 로그인 판 → 로비 (가짜 연결·가짜 로그인)

const PATH := "user://test_start_flow_profile.json"
const URL := "ws://test:8080/ws"
const E := 1788220800

var app: App
var conns: Array = []


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _app(server: bool = true, progress: bool = false) -> App:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = progress
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.social = FakeSocialAuth.new()
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray(["--server=" + URL]) if server else PackedStringArray())
	if server:
		c.advance(0.016)
		conns.back().push({"t": "profile", "rev": 1, "data": _json(Profile.new_from(c.meta).to_dict())})
		c.advance(0.016)
	app = a
	return a


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


func _last() -> Dictionary:
	return conns.back().sent.back()


func _title() -> TitleScreen:
	return app.current as TitleScreen


## 로그인 버튼을 누르고 nonce·link 요청까지
func _press_login(provider: String) -> Dictionary:
	var i := ["google", "apple"].find(provider)
	_title().login_buttons[i].pressed.emit()
	app.ctx.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last()["id"], "ok": true, "nonce": "n1"})
	app.ctx.advance(0.016)
	app.ctx.advance(0.016)
	return _last()


func test_no_server_goes_to_lobby() -> void:
	_app(false)
	_title().tap()
	assert_true(app.current is LobbyScreen)


func test_first_start_shows_login_then_guest_goes_to_lobby_once() -> void:
	_app()
	_title().tap()
	assert_true(app.current is TitleScreen, "로그인 판에 머문다")
	assert_true(_title().login_panel.visible)
	assert_eq(_title().login_buttons.size(), 2, "가짜 = 구글·애플")
	_title().guest_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_true(app.ctx.profile.settings["start_login_done"])
	app.show_title()
	_title().tap()
	assert_true(app.current is LobbyScreen, "다시 묻지 않는다")


func test_google_login_goes_to_lobby() -> void:
	_app()
	_title().tap()
	var link := _press_login("google")
	assert_eq(link["op"], "link")
	assert_true(_title().login_busy_label.visible, "로그인 중")
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": true, "linked": ["google"]})
	app.ctx.advance(0.016)
	assert_true(app.current is LobbyScreen)


func test_failure_stays_with_toast() -> void:
	_app()
	_title().tap()
	var link := _press_login("google")
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "BAD_TOKEN"})
	app.ctx.advance(0.016)
	assert_true(app.current is TitleScreen)
	assert_false(_title().login_busy_label.visible)
	assert_false(_title().login_buttons[0].disabled)
	assert_eq(_title().toast.text_label.text, tr("ACCOUNT_LINK_FAIL"))


func test_cancel_stays_quietly() -> void:
	_app()
	(app.ctx.social as FakeSocialAuth).cancel = true
	_title().tap()
	_title().login_buttons[0].pressed.emit()
	app.ctx.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last()["id"], "ok": true, "nonce": "n1"})
	app.ctx.advance(0.016)
	assert_true(app.current is TitleScreen)
	assert_false(_title().toast.visible, "닫음은 알리지 않는다")


func test_progress_guest_confirms_switch() -> void:
	_app(true, true)
	_title().tap()
	var link := _press_login("apple")
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	app.ctx.advance(0.016)
	assert_true(_title().confirm.visible, "잃을 진행이 있으면 묻는다")
	assert_eq(_title().confirm.message_label.text, tr("ACCOUNT_SWITCH_CONFIRM"))
	_title().confirm.ok_button.pressed.emit()
	app.ctx.advance(0.016)
	var sw := _last()
	assert_eq(sw["op"], "switch")
	conns.back().push({"t": "auth_result", "id": sw["id"], "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	app.ctx.advance(0.016)
	conns.back().push({"t": "profile", "rev": 50, "data": _json(Profile.new_from(app.ctx.meta).to_dict())})
	app.ctx.advance(0.016)
	assert_true(app.current is LobbyScreen)


func test_progress_guest_cancel_confirm_stays() -> void:
	_app(true, true)
	_title().tap()
	var link := _press_login("apple")
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	app.ctx.advance(0.016)
	_title().confirm.cancel_button.pressed.emit()
	assert_true(app.current is TitleScreen)
	assert_false(_title().login_buttons[0].disabled, "다시 고를 수 있다")
	assert_false(app.ctx.profile.settings["start_login_done"])
