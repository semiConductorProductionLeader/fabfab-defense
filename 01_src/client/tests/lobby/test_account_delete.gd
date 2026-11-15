extends GutTest
## 구현사항 240 §3: 설정의 계정 삭제 — 두 번 확인 → auth delete → 새 게스트로 타이틀

const PATH := "user://test_account_delete_profile.json"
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
	c.profile.settings["start_login_done"] = true
	c.profile.settings["locale"] = "ko"
	c.profile.settings["sfx_volume"] = 0
	c.profile.settings["bgm_volume"] = 35
	c.profile.settings["sfx_restore"] = 60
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
		_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s1"})
		_conn().push({"t": "profile", "rev": 1, "data": {"nick_intro_seen": true}})
		app.ctx.advance(0.016)
	return app.current as LobbyScreen


func _conn() -> FakeServerConnection:
	app.ctx.advance(0.016)
	return app.ctx.server.conn as FakeServerConnection


func _auth_sent(c: FakeServerConnection, op: String) -> Array:
	return c.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth" and m["op"] == op)


## 계정 삭제 → 확인 두 번
func _press_delete(l: LobbyScreen) -> void:
	l.settings.open()
	l.settings.delete_button.pressed.emit()
	assert_true(l.confirm.visible)
	assert_eq(l.confirm.message_label.text, tr("ACCOUNT_DELETE_CONFIRM"))
	l.confirm.ok_button.pressed.emit()
	assert_true(l.confirm.visible, "두 번째 확인")
	assert_eq(l.confirm.message_label.text, tr("ACCOUNT_DELETE_CONFIRM2"))
	l.confirm.ok_button.pressed.emit()


func _answer(c: FakeServerConnection, op: String, reply: Dictionary) -> void:
	app.ctx.advance(0.016)
	var sent := _auth_sent(c, op)
	assert_eq(sent.size(), 1, op + "를 한 번 보냈다")
	if sent.is_empty():
		return
	var m := {"t": "auth_result", "id": sent[0]["id"]}
	m.merge(reply)
	c.push(m)
	app.ctx.advance(0.016)


## 설정을 열면 연결 상태(status)를 묻는다 — 답해야 다음 요청이 나간다
func _answer_delete(c: FakeServerConnection, reply: Dictionary) -> void:
	_answer(c, "status", {"ok": true, "linked": []})
	_answer(c, "delete", reply)


func test_no_delete_row_without_server() -> void:
	var l := _lobby(false)
	assert_null(l.settings.delete_button)
	assert_eq(l.settings.license_button.position.y, 1060.0 + SettingsOverlay.NICK_ROW, "원래 배치 그대로 (내 이름 줄 아래, 272)")


func test_delete_row_shows_account_id_inside_panel() -> void:
	var l := _lobby(true)
	var s := l.settings
	s.open()
	assert_eq(s.account_id_label.text, "계정 ID: ABCDEFGHJK")
	assert_eq(s.delete_button.text, "계정 삭제")
	assert_gt(s.license_button.position.y, s.delete_button.position.y, "라이선스는 삭제 줄 아래")
	assert_lt(s.license_button.position.y + s.license_button.size.y, s.panel.size.y, "창 안에")
	assert_gt(s.panel.position.y, 0.0, "화면 안에")
	assert_lt(s.panel.position.y + s.panel.size.y, 1920.0, "화면 안에")


func test_delete_confirmed_twice_goes_to_title_as_new_guest() -> void:
	var l := _lobby(true)
	app.ctx.profile.gold = 12345
	app.ctx.linked = ["google"]
	var c := _conn()
	_press_delete(l)
	assert_true(l.busy.is_showing(), "로딩 표시")
	_answer_delete(c, {"ok": true, "deleted": true})
	assert_true(app.current is TitleScreen, "타이틀로")
	var t := app.current as TitleScreen
	assert_eq(t.toast.text_label.text, "계정을 삭제했어요")
	assert_false(t.login_panel.visible, "삭제 뒤는 판을 열지 않는다 — 새 게스트로 (338 §2-1)")
	assert_true(t.resume_button != null and t.resume_button.visible, "이어하기는 보인다")
	var ctx := app.ctx
	assert_eq(ctx.account_id(), "", "계정 정보를 지웠다")
	assert_eq(ctx.linked, [])
	assert_ne(ctx.profile.gold, 12345, "새 프로필")
	assert_eq(ctx.profile.settings["locale"], "ko", "언어는 남긴다")
	assert_eq(ctx.profile.settings["sfx_volume"], 0, "효과음 크기는 남긴다")
	assert_eq(ctx.profile.settings["bgm_volume"], 35, "배경음 크기도")
	assert_eq(ctx.profile.settings["sfx_restore"], 60, "다시 켤 값도")
	assert_false(ctx.profile.settings["guide_done"], "안내는 처음부터")
	assert_false(ctx.profile.settings["start_login_done"], "시작 로그인 판이 다시 나온다")
	assert_true(c.is_closed(), "옛 연결은 닫았다")


func test_next_request_registers_new_guest() -> void:
	var l := _lobby(true)
	var old := _conn()
	_press_delete(l)
	_answer_delete(old, {"ok": true, "deleted": true})
	app.ctx.refresh_profile()
	var fresh := _conn()
	assert_ne(fresh, old, "새 연결")
	var types := fresh.sent.map(func(m: Dictionary) -> String: return m["t"])
	assert_eq(types.slice(0, 2), ["hello", "register"], "새 게스트로 등록")
	assert_false(fresh.sent[0].has("account_id"), "지운 계정으로 hello하지 않는다")


func test_cancel_first_confirm_sends_nothing() -> void:
	var l := _lobby(true)
	l.settings.open()
	l.settings.delete_button.pressed.emit()
	l.confirm.cancel_button.pressed.emit()
	assert_eq(_auth_sent(_conn(), "delete"), [])
	assert_true(app.current is LobbyScreen)


func test_failure_shows_toast_and_stays() -> void:
	var l := _lobby(true)
	var c := _conn()
	_press_delete(l)
	_answer_delete(c, {"ok": false, "code": "IN_MATCH"})
	assert_true(app.current is LobbyScreen)
	assert_false(l.busy.is_showing())
	assert_eq(l.toast.text_label.text, "계정을 삭제하지 못했어요. 잠시 뒤 다시 해 주세요.")
	assert_eq(app.ctx.account_id(), "ABCDEFGHJK", "계정은 그대로")


func test_busy_when_profile_request_pending() -> void:
	var l := _lobby(true)
	app.ctx.refresh_profile()
	var res := {}
	app.ctx.delete_account(func(r: Dictionary) -> void: res.merge(r))
	assert_eq(res.get("code"), "BUSY")
	assert_eq(_auth_sent(_conn(), "delete"), [])
	assert_true(l != null)


func test_offline_without_server() -> void:
	_lobby(false)
	var res := {}
	app.ctx.delete_account(func(r: Dictionary) -> void: res.merge(r))
	assert_eq(res, {"ok": false, "code": "OFFLINE"})
