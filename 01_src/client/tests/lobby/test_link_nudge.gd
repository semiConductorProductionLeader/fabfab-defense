extends GutTest
## 구현사항 338 §3: 10웨이브 돌파 뒤 계정 연결 권유 (가짜 연결·가짜 로그인)

const PATH := "user://test_link_nudge_profile.json"
const URL := "ws://test:8080/ws"
const E := 1788220800

var app: App
var conns: Array = []


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## 서버 모드 로비 (튜토리얼·이름 창·시작 로그인 끝). 권유 조건(10웨이브)은 테스트가 켠다
func _lobby(server: bool = true) -> LobbyScreen:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	c.profile.settings["start_login_done"] = true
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
		_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s1"})
		_conn().push({"t": "profile", "rev": 1, "data": {"nick_intro_seen": true}})
		_step()
	var l := app.current as LobbyScreen
	# 로비가 연 자동 창(출석 등)은 닫아 둔다 — 권유 차례는 test_waits_for_other_window가 본다
	for n in l.overlay_root.get_children():
		if n is Overlay and n.visible:
			n.close()
	return l


class NoSocial extends SocialAuth:
	func providers() -> Array:
		return []


func _step() -> void:
	app.ctx.advance(0.016)


func _conn() -> FakeServerConnection:
	return conns.back() as FakeServerConnection


func _status_sent() -> Array:
	return _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth" and m["op"] == "status")


func _answer_status(reply: Dictionary) -> void:
	_step()
	var sent := _status_sent()
	assert_false(sent.is_empty(), "status를 보냈다")
	if sent.is_empty():
		return
	var m := {"t": "auth_result", "id": sent.back()["id"]}
	m.merge(reply)
	_conn().push(m)
	_step()


## 10웨이브 돌파 계정으로 권유를 부르고 연결 상태에 답한다
func _offer(l: LobbyScreen, linked: Array = []) -> void:
	app.ctx.profile.milestone_wave = 10
	l.offer_link_nudge()
	_answer_status({"ok": true, "linked": linked})


func _events(n: String) -> Array:
	return app.ctx.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == n) \
		.map(func(e: Dictionary) -> String: return "%s %s" % [e["k"], e["k2"]])


func test_opens_once_for_unlinked_wave10_account() -> void:
	var l := _lobby()
	_offer(l)
	assert_true(l.link_nudge.visible)
	assert_eq(l.link_nudge.title_label.text, tr("LINK_NUDGE_TITLE"))
	assert_eq(l.link_nudge.provider_buttons.size(), 2, "가짜 = 구글·애플")
	assert_true(app.ctx.profile.settings["link_nudge_done"], "열 때 저장")
	assert_true(LocalMetaStore.new(PATH).load_profile(app.ctx.meta).settings["link_nudge_done"])
	assert_true(_events("screen").has("link_nudge "))
	l.link_nudge.later_button.pressed.emit()
	assert_false(l.link_nudge.visible, "나중에 → 닫힘")
	var n := _status_sent().size()
	l.offer_link_nudge()
	_step()
	assert_eq(_status_sent().size(), n, "다시 묻지 않는다")
	assert_false(l.link_nudge.visible)


func test_conditions_block_nudge() -> void:
	var l := _lobby()
	var ctx := app.ctx
	ctx.profile.milestone_wave = 5
	assert_false(ctx.needs_link_nudge(), "10웨이브 전")
	ctx.profile.milestone_wave = 10
	assert_true(ctx.needs_link_nudge())
	ctx.profile.settings["review_due"] = "milestone"
	assert_false(ctx.needs_link_nudge(), "평가 요청이 걸린 로비는 다음에")
	ctx.profile.settings["review_due"] = ""
	ctx.profile.settings["guide_done"] = false
	assert_false(ctx.needs_link_nudge(), "튜토리얼 전")
	ctx.profile.settings["guide_done"] = true
	ctx.profile.settings["link_nudge_done"] = true
	assert_false(ctx.needs_link_nudge(), "이 기기에서 봄")
	ctx.profile.settings["link_nudge_done"] = false
	ctx.social = NoSocial.new()
	assert_false(ctx.needs_link_nudge(), "제공자 없음")
	assert_not_null(l)


func test_no_server_no_nudge() -> void:
	var l := _lobby(false)
	app.ctx.profile.milestone_wave = 10
	assert_false(app.ctx.needs_link_nudge())
	l.offer_link_nudge()
	assert_false(l.link_nudge.visible)


func test_already_linked_marks_done_without_window() -> void:
	var l := _lobby()
	_offer(l, ["google"])
	assert_false(l.link_nudge.visible)
	assert_true(app.ctx.profile.settings["link_nudge_done"], "이미 연결 → 다시 묻지 않음")


func test_status_failure_skips_this_time() -> void:
	var l := _lobby()
	app.ctx.profile.milestone_wave = 10
	l.offer_link_nudge()
	_answer_status({"ok": false, "code": "INTERNAL"})
	assert_false(l.link_nudge.visible)
	assert_false(app.ctx.profile.settings["link_nudge_done"], "다음 로비에 다시")


func test_waits_for_other_window() -> void:
	var l := _lobby()
	l.patch_notes.open()
	_offer(l)
	assert_false(l.link_nudge.visible, "패치노트가 떠 있으면 기다린다")
	assert_false(app.ctx.profile.settings["link_nudge_done"])
	l.patch_notes.close()
	assert_true(l.link_nudge.visible, "닫으면 연다")


## 343 §3: 알림 받을까요? 창이 먼저 — 그 창을 닫은 뒤 권유
func test_waits_for_notify_ask() -> void:
	var l := _lobby()
	(app.ctx.notify as FakeNotify).available_override = true
	app.ctx.profile.settings["notify_due"] = true
	l.offer_notify_ask()
	assert_true(l.notify_ask.visible)
	_offer(l)
	assert_false(l.link_nudge.visible, "알림 창이 떠 있으면 기다린다")
	l.notify_ask.no_button.pressed.emit()
	assert_true(l.link_nudge.visible, "알림 창을 닫으면 권유")


func test_provider_button_links_with_event() -> void:
	var l := _lobby()
	_offer(l)
	var i := (app.ctx.social as FakeSocialAuth).providers().find("google")
	l.link_nudge.provider_buttons[i].pressed.emit()
	assert_false(l.link_nudge.visible, "누르면 닫힘")
	_step()
	var nonce := _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth" and m["op"] == "nonce")
	assert_false(nonce.is_empty(), "설정과 같은 연결 흐름 (nonce → 로그인 → link)")
	_conn().push({"t": "auth_result", "id": nonce.back()["id"], "ok": true, "nonce": "n1"})
	_step()
	_step()
	var link := _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "auth" and m["op"] == "link")
	assert_false(link.is_empty())
	_conn().push({"t": "auth_result", "id": link.back()["id"], "ok": true, "linked": ["google"]})
	_step()
	assert_eq(l.toast.text_label.text, tr("ACCOUNT_LINK_OK"))
	assert_eq(_events("login"), ["link_google ok"], "338 §3-2 기록")


func test_texts_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		var o := LinkNudgeOverlay.new()
		add_child_autofree(o)
		o.setup(["apple", "google"])
		for k in ["LINK_NUDGE_TITLE", "LINK_NUDGE_DESC", "LINK_NUDGE_LATER"]:
			assert_ne(tr(k), k, "%s %s 번역" % [loc, k])
		var d := o.desc_label
		var font := d.get_theme_font("font")
		var fs := d.get_theme_font_size("font_size")
		var h := font.get_multiline_string_size(d.text, HORIZONTAL_ALIGNMENT_CENTER, d.size.x, fs).y
		assert_lte(h, d.size.y, "%s 설명 높이 %d" % [loc, h])
		await wait_process_frames(1)
		for b in o.provider_buttons + [o.later_button]:
			if b is UiButton:
				assert_false((b as UiButton).layout_parts().has("text_scale_x"), "%s: %s 옆으로 눌림" % [loc, b.text])
			assert_lte(b.get_global_rect().end.y, o.panel.get_global_rect().end.y, "%s 버튼이 판 안" % loc)
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)
