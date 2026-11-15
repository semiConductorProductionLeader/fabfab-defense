extends GutTest
## 구현사항 252: 설정의 로그아웃 — 연결된 계정만, 확인 한 번 → 계정 정보 지움 → 타이틀 시작 로그인 판,
## 같은 구글·애플로 다시 로그인하면 원래 계정으로 (새 게스트 → link → LINKED_ELSEWHERE → 묻지 않고 switch)

const PATH := "user://test_logout_profile.json"
const URL := "ws://test:8080/ws"
const E := 1788220800
const OLD_ID := "ABCDEFGHJK"

var app: App
var conns: Array = []


func before_each() -> void:
	TranslationServer.set_locale("ko")


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func after_all() -> void:
	TranslationServer.set_locale("en")


func _lobby(server: bool = true) -> LobbyScreen:
	conns = []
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
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray(["--server=" + URL]) if server else PackedStringArray())
	(app.current as TitleScreen).tap()
	if server:
		_step()
		_conn().push({"t": "registered", "account_id": OLD_ID, "secret": "s1"})
		_conn().push({"t": "profile", "rev": 1, "data": {"nick_intro_seen": true}})
		_step()
	return app.current as LobbyScreen


func _step() -> void:
	app.ctx.advance(0.016)


func _conn() -> FakeServerConnection:
	return conns.back() as FakeServerConnection


func _auth_sent(c: FakeServerConnection, op: String) -> Array:
	return c.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth" and m["op"] == op)


func _reply(op: String, reply: Dictionary) -> void:
	_step()
	var sent := _auth_sent(_conn(), op)
	assert_false(sent.is_empty(), op + "를 보냈다")
	if sent.is_empty():
		return
	var m := {"t": "auth_result", "id": sent.back()["id"]}
	m.merge(reply)
	_conn().push(m)
	_step()


## 설정을 열고 연결 상태(status)에 답한다
func _open_settings(l: LobbyScreen, linked: Array) -> void:
	l.settings.open()
	_reply("status", {"ok": true, "linked": linked})


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


func test_guest_has_no_logout_and_delete_row_unchanged() -> void:
	var l := _lobby()
	_open_settings(l, [])
	var s := l.settings
	assert_false(s.logout_button.visible, "게스트는 로그아웃이 없다")
	assert_eq(s.delete_button.position.x, 460.0, "240 배치 그대로")
	assert_eq(s.delete_button.size.x, 410.0)


func test_no_logout_without_server() -> void:
	var l := _lobby(false)
	assert_null(l.settings.logout_button)
	assert_false(app.ctx.can_logout())


func test_linked_account_shows_logout_inside_row() -> void:
	var l := _lobby()
	_open_settings(l, ["google"])
	var s := l.settings
	assert_true(s.logout_button.visible, "연결 뒤 보인다")
	assert_eq(s.logout_button.text, "로그아웃")
	var id_r := Rect2(s.account_id_label.position, s.account_id_label.size)
	var out_r := Rect2(s.logout_button.position, s.logout_button.size)
	var del_r := Rect2(s.delete_button.position, s.delete_button.size)
	assert_false(id_r.intersects(out_r), "ID와 겹치지 않음 %s %s" % [id_r, out_r])
	assert_false(out_r.intersects(del_r), "삭제와 겹치지 않음")
	assert_eq(out_r.position.y, del_r.position.y, "같은 줄")
	assert_lte(del_r.end.x, s.panel.size.x - 30.0, "창 안")
	assert_gt(s.license_button.position.y, del_r.end.y - 1.0, "라이선스는 아래")


func test_logout_goes_to_title_with_start_login_panel() -> void:
	var l := _lobby()
	app.ctx.profile.gold = 12345
	_open_settings(l, ["google"])
	app.ctx.mails = [{"id": "m1"}]
	var old := _conn()
	l.settings.logout_button.pressed.emit()
	assert_true(l.confirm.visible, "확인 한 번")
	assert_eq(l.confirm.message_label.text, tr("LOGOUT_CONFIRM"))
	l.confirm.ok_button.pressed.emit()
	assert_true(app.current is TitleScreen, "타이틀로")
	var t := app.current as TitleScreen
	assert_eq(t.toast.text_label.text, "로그아웃했어요")
	var ctx := app.ctx
	assert_eq(ctx.account_id(), "", "계정 정보를 지웠다")
	assert_true(old.is_closed(), "연결을 닫았다")
	assert_eq(ctx.linked, [])
	assert_eq(ctx.mails, [])
	assert_ne(ctx.profile.gold, 12345, "새 프로필")
	assert_eq(ctx.profile.settings["locale"], "ko", "언어는 남긴다")
	assert_eq(ctx.profile.settings["sfx_volume"], 0, "효과음 크기는 남긴다")
	assert_eq(ctx.profile.settings["bgm_volume"], 35, "배경음 크기도")
	assert_eq(ctx.profile.settings["sfx_restore"], 60, "다시 켤 값도")
	assert_false(ctx.profile.settings["start_login_done"])
	assert_true(t.login_panel.visible, "누르지 않아도 시작 로그인 판이 열려 있다 (338 §2-1)")
	t.tap()
	assert_true(app.current is TitleScreen, "로비로 가지 않고")
	assert_true(t.login_panel.visible, "시작 로그인 판")


func test_title_after_logout_does_not_create_guest() -> void:
	var l := _lobby()
	_open_settings(l, ["google"])
	var n := conns.size()
	var mail_res := {}
	app.ctx.server.request("mail_list", {}, func(ok: bool, m: Dictionary) -> void: mail_res.merge({"ok": ok, "code": m.get("code")}))
	l.settings.logout_button.pressed.emit()
	l.confirm.ok_button.pressed.emit()
	assert_eq(mail_res, {"ok": false, "code": "LOGGED_OUT"}, "남은 요청은 LOGGED_OUT으로 끝")
	for i in 10:
		_step()
	assert_eq(conns.size(), n, "고르기 전에는 연결하지 않는다 (게스트를 만들지 않음)")
	(app.current as TitleScreen).tap()
	for i in 10:
		_step()
	assert_eq(conns.size(), n, "판이 열려도 그대로")


func test_cancel_does_nothing() -> void:
	var l := _lobby()
	_open_settings(l, ["google"])
	l.settings.logout_button.pressed.emit()
	l.confirm.cancel_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(app.ctx.account_id(), OLD_ID)
	assert_false(_conn().is_closed())


func test_busy_when_profile_request_pending() -> void:
	var l := _lobby()
	_open_settings(l, ["google"])
	app.ctx.refresh_profile()
	l.settings.logout_button.pressed.emit()
	l.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen, "로비에 머문다")
	assert_eq(l.toast.text_label.text, tr("LOGOUT_FAIL"))
	assert_eq(app.ctx.account_id(), OLD_ID, "계정은 그대로")


func test_logout_refused_for_guest_and_while_linking() -> void:
	var l := _lobby()
	_open_settings(l, [])
	var res := {}
	app.ctx.logout(func(r: Dictionary) -> void: res.merge(r))
	assert_eq(res.get("code"), "NOT_LINKED", "게스트는 지우지 않는다")
	app.ctx.linked = ["apple"]
	app.ctx.link_social("google", func(_r: Dictionary) -> void: pass)
	var res2 := {}
	app.ctx.logout(func(r: Dictionary) -> void: res2.merge(r))
	assert_eq(res2.get("code"), "BUSY", "연결 중")
	assert_eq(app.ctx.account_id(), OLD_ID)
	assert_true(l != null)


func test_offline_without_server() -> void:
	_lobby(false)
	var res := {}
	app.ctx.logout(func(r: Dictionary) -> void: res.merge(r))
	assert_eq(res, {"ok": false, "code": "OFFLINE"})


## 다시 로그인: 같은 구글 → 새 게스트 등록 → link → 다른 계정 → 묻지 않고 switch → 원래 계정으로 로비
func test_relogin_same_google_returns_to_original_account() -> void:
	var l := _lobby()
	_open_settings(l, ["google"])
	l.settings.logout_button.pressed.emit()
	l.confirm.ok_button.pressed.emit()
	var t := app.current as TitleScreen
	t.tap()
	var n := conns.size()
	t.login_buttons[0].pressed.emit()  # 구글
	_step()
	assert_eq(conns.size(), n + 1, "새 연결")
	var fresh := _conn()
	var types := fresh.sent.map(func(m: Dictionary) -> String: return m["t"])
	assert_eq(types.slice(0, 2), ["hello", "register"], "옛 계정으로 hello하지 않고 새 게스트 등록")
	assert_false(fresh.sent[0].has("account_id"))
	fresh.push({"t": "registered", "account_id": "GUESTGUEST", "secret": "g1"})
	_reply("nonce", {"ok": true, "nonce": "n1"})
	_reply("link", {"ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	assert_false(t.confirm.visible, "기기 프로필이 처음이라 묻지 않는다")
	var sw := _auth_sent(fresh, "switch")
	assert_eq(sw.size(), 1, "바로 계정 바꾸기")
	assert_eq(sw[0]["ticket"], "tk")
	_reply("switch", {"ok": true, "account_id": OLD_ID, "secret": "s2"})
	assert_eq(app.ctx.account_id(), OLD_ID, "원래 계정")
	var pd := Profile.new_from(app.ctx.meta).to_dict()
	pd["gold"] = 777
	pd["tutorial_rewarded"] = true
	fresh.push({"t": "profile", "rev": 40, "data": _json(pd)})
	_step()
	assert_true(app.current is LobbyScreen, "로비로")
	assert_eq(app.ctx.profile.gold, 777, "원래 계정 프로필")
	assert_true(app.ctx.profile.settings["start_login_done"])
	assert_false(app.ctx.needs_tutorial(), "튜토리얼 판이 다시 뜨지 않는다")


func test_server_meta_logout_fails_requests_and_next_registers() -> void:
	var accounts := AccountStore.new()
	accounts.save(URL, OLD_ID, "s1")
	var made: Array = []
	var sm := ServerMeta.new(URL, accounts)
	sm.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		made.append(fc)
		return fc
	var got: Array = []
	sm.auth("status", {}, func(ok: bool, m: Dictionary) -> void: got.append([ok, m.get("code")]))
	sm.advance(0.016)
	assert_eq(made.size(), 1)
	sm.logout()
	assert_eq(got, [[false, "LOGGED_OUT"]])
	assert_true(made[0].is_closed())
	assert_eq(accounts.creds(URL), {})
	assert_true(sm.is_idle())
	sm.advance(0.016)
	assert_eq(made.size(), 1, "요청이 없으면 연결하지 않는다")
	sm.refresh()
	sm.advance(0.016)
	assert_eq(made.size(), 2)
	var types: Array = made[1].sent.map(func(m: Dictionary) -> String: return m["t"])
	assert_eq(types.slice(0, 2), ["hello", "register"])
