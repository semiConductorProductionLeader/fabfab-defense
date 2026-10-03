extends GutTest
## 구현사항 280 §5: 설정의 쿠폰 줄 — 서버 모드·iOS 아님일 때만, meta coupon → 토스트, 성공이면 우편함 새로 받기

const PATH := "user://test_coupon_profile.json"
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


func _lobby(server: bool, os := "Android") -> LobbyScreen:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	c.profile.settings["start_login_done"] = true
	c.profile.settings["locale"] = "ko"
	c.os_name = os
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


func _sent(c: FakeServerConnection, t: String, op: String) -> Array:
	return c.sent.filter(func(m: Dictionary) -> bool: return m["t"] == t and m["op"] == op)


## 설정을 열면 연결 상태(status)를 묻는다 — 답해야 다음 요청이 나간다
func _open_settings(l: LobbyScreen) -> FakeServerConnection:
	var c := _conn()
	l.settings.open()
	app.ctx.advance(0.016)
	var st := _sent(c, "auth", "status")
	if not st.is_empty():
		c.push({"t": "auth_result", "id": st[0]["id"], "ok": true, "linked": []})
		app.ctx.advance(0.016)
	return c


func _redeem(l: LobbyScreen, text: String, reply: Dictionary) -> Array:
	var c := _open_settings(l)
	l.settings.coupon_edit.text = text
	l.settings.coupon_button.pressed.emit()
	app.ctx.advance(0.016)
	var sent := _sent(c, "meta", "coupon")
	if sent.is_empty() or reply.is_empty():
		return sent
	assert_true(l.settings.coupon_button.disabled, "답을 기다리는 동안 막는다")
	var m := {"t": "meta_result", "id": sent[0]["id"], "rev": 1, "data": {"nick_intro_seen": true}}
	m.merge(reply)
	c.push(m)
	app.ctx.advance(0.016)
	return sent


func test_no_coupon_row_without_server() -> void:
	var l := _lobby(false)
	assert_null(l.settings.coupon_edit)
	assert_null(l.settings.coupon_button)
	assert_false(app.ctx.can_redeem_coupon())


func test_no_coupon_row_on_ios() -> void:
	var l := _lobby(true, "iOS")
	assert_false(app.ctx.can_redeem_coupon(), "앱 스토어 3.1.1 (280 §1)")
	assert_null(l.settings.coupon_button)
	var s := l.settings
	assert_eq(s.legal_buttons["TERMS"].position.y, s.patch_notes_button.position.y + 110.0, "쿠폰 줄 없는 배치 그대로 (약관 줄이 바로 아래)")


func test_coupon_row_layout_android() -> void:
	var l := _lobby(true)
	var s := l.settings
	assert_true(app.ctx.can_redeem_coupon())
	assert_not_null(s.coupon_edit)
	assert_eq(s.coupon_edit.placeholder_text, "쿠폰 코드")
	assert_eq(s.coupon_button.text, "받기")
	assert_eq(s.coupon_edit.max_length, SettingsOverlay.COUPON_MAX_LEN)
	assert_true(s.coupon_button is UiButton, "젤리 버튼")
	assert_gt(s.coupon_edit.position.y, s.patch_notes_button.position.y, "패치노트 줄 아래")
	for k: String in s.legal_buttons:
		assert_gt(s.legal_buttons[k].position.y, s.coupon_edit.position.y + s.coupon_edit.size.y, "약관 줄 위")
	assert_lte(s.coupon_button.position.x + s.coupon_button.size.x, s.panel.size.x - 30.0, "창 안")
	assert_gt(s.coupon_button.position.x, s.coupon_edit.position.x + s.coupon_edit.size.x, "겹치지 않음")
	assert_lt(s.license_button.position.y + s.license_button.size.y, s.panel.size.y, "창 안에")
	assert_gt(s.panel.position.y, 0.0, "화면 안에")
	assert_lt(s.panel.position.y + s.panel.size.y, 1920.0, "화면 안에")


func test_redeem_ok_refreshes_mail_and_clears() -> void:
	var l := _lobby(true)
	var c := _conn()
	var sent := _redeem(l, "  fabf-ab20-26 ", {"ok": true, "mail": "m7"})
	assert_eq(sent.size(), 1)
	assert_eq(sent[0]["code"], "fabf-ab20-26", "앞뒤 공백만 뺀다 (정규화는 서버)")
	assert_eq(l.toast.text_label.text, "쿠폰 보상을 메시지 함으로 보냈어요!")
	assert_eq(l.settings.coupon_edit.text, "", "성공이면 칸을 비운다")
	assert_false(l.settings.coupon_button.disabled)
	app.ctx.advance(0.016)
	assert_eq(_sent(c, "meta", "mail_list").size() >= 1, true, "메시지 함을 새로 받는다")


func test_redeem_failures_show_toasts() -> void:
	var l := _lobby(true)
	var cases := {
		"NOT_FOUND": "없는 쿠폰 코드예요.",
		"EXPIRED": "지금은 쓸 수 없는 쿠폰이에요 (기간이 아니에요).",
		"USED": "이미 쓴 쿠폰이에요.",
		"LIMIT": "쿠폰이 모두 소진됐어요.",
		"TOO_MANY": "시도가 너무 많아요. 잠시 뒤 다시 해 주세요.",
		"UNAVAILABLE": "쿠폰을 쓰지 못했어요. 잠시 뒤 다시 해 주세요.",
	}
	var n := 0
	for code: String in cases:
		var c := _conn()
		c.sent.clear()
		_redeem(l, "ABCD1234", {"ok": false, "code": code})
		assert_eq(l.toast.text_label.text, cases[code], code)
		assert_eq(l.settings.coupon_edit.text, "ABCD1234", "실패면 칸을 둔다")
		assert_false(l.settings.coupon_button.disabled, "버튼을 푼다")
		n += 1
	assert_eq(n, 6)


func test_empty_code_does_not_ask_server() -> void:
	var l := _lobby(true)
	var c := _conn()
	var sent := _redeem(l, "   ", {})
	assert_eq(sent.size(), 0, "요청 안 함")
	assert_eq(_sent(c, "meta", "coupon").size(), 0)
	assert_eq(l.toast.text_label.text, "쿠폰 코드를 넣어 주세요.")
	assert_false(l.settings.coupon_button.disabled)


func test_messages_map() -> void:
	assert_eq(LobbyScreen.coupon_message(true, ""), "COUPON_OK")
	assert_eq(LobbyScreen.coupon_message(false, "NOT_STARTED"), "COUPON_EXPIRED")
	assert_eq(LobbyScreen.coupon_message(false, "DISABLED"), "COUPON_EXPIRED")
	assert_eq(LobbyScreen.coupon_message(false, "EMPTY"), "COUPON_EMPTY")
	assert_eq(LobbyScreen.coupon_message(false, "OFFLINE"), "COUPON_FAIL")
	assert_eq(LobbyScreen.coupon_message(false, "BAD_REQUEST"), "COUPON_FAIL")


func test_redeem_without_server_is_offline() -> void:
	var c := MetaContext.new()
	var got := {}
	c.redeem_coupon("ABCD1234", func(ok: bool, res: Dictionary) -> void:
		got["ok"] = ok
		got["code"] = res.get("code"))
	assert_eq(got, {"ok": false, "code": "OFFLINE"})
	c.redeem_coupon(" ", func(ok: bool, res: Dictionary) -> void: got["code"] = res.get("code"))
	assert_eq(got["code"], "EMPTY")
