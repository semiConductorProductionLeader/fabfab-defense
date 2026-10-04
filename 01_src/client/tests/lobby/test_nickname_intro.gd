extends GutTest
## 구현사항 274: 처음 한 번 이름 정하기 창 (튜토리얼 뒤 로비, 다시 뽑기·직접 고르기·좋아요, 자동 창 순서)

const PATH := "user://test_nickname_intro_profile.json"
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


## guide_done = 튜토리얼 끝(건너뛰기 포함). 패치노트는 본 것, 출석은 오늘 받은 것으로 (따로 보는 테스트만 바꾼다)
func _ctx(guide_done: bool = true) -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = guide_done
	c.profile.settings["nick_intro_done"] = false
	c.profile.nick_intro_seen = false  # 278: 계정 값 (같은 파일을 다시 읽어도 처음처럼)
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	c.profile.attendance_day = c.day()
	c.profile.nickname = {"a": 1, "n": 2, "num": 42}
	return c


func _app(c: MetaContext) -> App:
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app


func _lobby(c: MetaContext) -> LobbyScreen:
	return _app(c).show_lobby()


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


## 튜토리얼이 끝난 로비: 한 번 뜨고, 열 때 본 것으로 저장, 다음 로비는 안 뜬다
func test_shows_once_after_tutorial() -> void:
	var l := _lobby(_ctx())
	var ov := l.nickname_intro
	assert_true(ov.visible, "처음 로비")
	assert_eq(ov.title_label.text, tr("NICK_INTRO_TITLE"))
	assert_eq(ov.tag.text(), Nickname.full_text(app.ctx.profile.nickname), "지금 내 이름")
	assert_true(_saved().settings["nick_intro_done"], "열 때 저장")
	ov.close()
	var l2 := app.show_lobby()
	assert_false(l2.nickname_intro.visible, "다음 로비는 안 뜬다")


func test_not_before_tutorial() -> void:
	var l := _lobby(_ctx(false))
	assert_false(l.nickname_intro.visible, "튜토리얼 전")
	assert_false(app.ctx.profile.settings["nick_intro_done"], "깃발도 그대로")


## 기존 계정 (이미 판을 한 사람, 깃발 없음 — 튜토리얼 보상만 받은 계정 포함)도 한 번
func test_existing_account_sees_it_once() -> void:
	var c := _ctx(false)
	c.profile.tutorial_rewarded = true
	c.profile.gold = 5000
	var l := _lobby(c)
	assert_true(l.nickname_intro.visible)


func test_not_on_lobby_without_offers() -> void:
	var c := _ctx()
	var l := _app(c).show_lobby(false)
	assert_false(l.nickname_intro.visible, "언어 바꾸기·다시 하기 길은 다음 로비로")
	assert_false(c.profile.settings["nick_intro_done"])


## 다시 뽑기: 화면 값만 (번호 그대로), 저장은 좋아요 때
func test_reroll_keeps_number_and_does_not_save() -> void:
	var l := _lobby(_ctx())
	var ov := l.nickname_intro
	var before: Dictionary = app.ctx.profile.nickname.duplicate()
	ov.reroll_button.pressed.emit()
	assert_eq(ov.picked["num"], 42, "번호 그대로")
	assert_true(ov.picked["a"] != before["a"] or ov.picked["n"] != before["n"], "다른 조합")
	assert_eq(app.ctx.profile.nickname, before, "프로필은 그대로")
	assert_eq(ov.tag.text(), Nickname.full_text(ov.picked), "화면은 새 이름")


## 좋아요(바뀜): 저장 → 창 닫힘, 전투 탭 알약 다시 그림
func test_ok_saves_changed_name() -> void:
	var l := _lobby(_ctx())
	var ov := l.nickname_intro
	ov.reroll_button.pressed.emit()
	var picked: Dictionary = ov.picked.duplicate()
	ov.ok_button.pressed.emit()
	assert_false(ov.visible, "닫힌다")
	assert_eq(app.ctx.profile.nickname, picked, "프로필에 저장")
	assert_eq(_saved().nickname, picked, "기기에도")
	assert_eq(l.battle_tab.nick_tag.text(), Nickname.full_text(picked), "전투 탭 알약도 새 이름")


## 좋아요(그대로)·닫기: 저장 요청 없이 이름 그대로
func test_ok_or_close_keeps_name() -> void:
	var c := _ctx()
	var l := _lobby(c)
	var rev := c.profile.rev
	l.nickname_intro.ok_button.pressed.emit()
	assert_false(l.nickname_intro.visible)
	assert_eq(c.profile.nickname, {"a": 1, "n": 2, "num": 42})
	assert_eq(c.profile.rev, rev, "저장 요청 없음")
	l.nickname_intro.open()
	l.nickname_intro.reroll_button.pressed.emit()
	l.nickname_intro.close()
	assert_eq(c.profile.nickname, {"a": 1, "n": 2, "num": 42}, "닫으면 다시 뽑은 것은 버린다")


## 직접 고르기: 바꾸기 창이 화면 값으로 위에 뜬다. 거기서 저장하면 둘 다 닫힌다
func test_pick_opens_overlay_with_draft() -> void:
	var l := _lobby(_ctx())
	var ov := l.nickname_intro
	ov.reroll_button.pressed.emit()
	var draft: Dictionary = ov.picked.duplicate()
	ov.pick_button.pressed.emit()
	var pick := l.nickname_overlay
	assert_true(pick.visible, "바꾸기 창")
	assert_gt(pick.get_index(), ov.get_index(), "이름 창 위에")
	assert_eq(pick.picked, draft, "다시 뽑은 화면 값에서")
	pick.close()
	assert_true(ov.visible, "저장 없이 닫으면 이름 창으로")
	ov.pick_button.pressed.emit()
	(pick.buttons["n"][5] as Button).pressed.emit()
	pick.save_button.pressed.emit()
	assert_false(pick.visible)
	assert_false(ov.visible, "직접 고르기에서 저장하면 이름 창도 닫힌다")
	assert_eq(app.ctx.profile.nickname["n"], 5)
	assert_eq(l.battle_tab.nick_tag.text(), Nickname.full_text(app.ctx.profile.nickname))


## 순서: 이름 창 → 닫으면 패치노트 → 닫으면 출석 (274 §2)
func test_order_name_then_patch_notes_then_attendance() -> void:
	var c := _ctx()
	c.profile.settings["patch_seen"] = ""
	c.profile.attendance_day = ""
	var l := _lobby(c)
	assert_true(l.nickname_intro.visible)
	assert_false(l.patch_notes.visible, "겹치지 않는다")
	assert_false(l.attendance.visible)
	l.nickname_intro.close()
	assert_true(l.patch_notes.visible, "이름 창 다음 패치노트")
	assert_false(l.attendance.visible)
	assert_eq(c.profile.settings["patch_seen"], PatchNotes.latest_version())
	l.patch_notes.close()
	assert_true(l.attendance.visible, "그다음 출석")


func test_order_name_then_attendance() -> void:
	var c := _ctx()
	c.profile.attendance_day = ""
	var l := _lobby(c)
	assert_true(l.nickname_intro.visible)
	assert_false(l.attendance.visible)
	l.nickname_intro.ok_button.pressed.emit()
	assert_true(l.attendance.visible)


## 다른 창(돌아가기 등)이 먼저 떠 있으면 이번에는 안 뜨고 깃발도 그대로 (다음 로비)
func test_waits_when_other_window_open() -> void:
	var c := _ctx()
	var l := _app(c).show_lobby(false)
	l.settings.open()
	l.offer_nickname_intro()
	assert_false(l.nickname_intro.visible)
	assert_false(c.profile.settings["nick_intro_done"])


## 로비 안내 건너뛰기 → 확인 직후 바로 (274 §1)
func test_lobby_tutorial_skip_shows_right_away() -> void:
	var l := _lobby(_ctx(false))
	assert_false(l.nickname_intro.visible)
	l.guide_view.skip_pressed.emit()
	(l.confirm.ok_button as Button).pressed.emit()
	assert_true(l.nickname_intro.visible, "건너뛴 사람도 이름은 지금")


## 판 안 튜토리얼 끝 → 로비 (tutorial_done)
func test_after_tutorial_match() -> void:
	var c := _ctx(false)
	_app(c)
	app.show_lobby()
	c.finish_guide()
	app._on_match_exit("tutorial_done")
	var l := app.current as LobbyScreen
	assert_true(l.nickname_intro.visible)


func test_no_nickname_no_window() -> void:
	var c := _ctx()
	_app(c)
	c.profile.nickname = {}
	assert_false(c.needs_nick_intro())


# ── 서버 모드 ─────────────────────────


func _server_lobby(conns: Array) -> LobbyScreen:
	var c := _ctx()
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.use_server("ws://test/ws")
	var l := LobbyScreen.new(c)
	l.auto_process = false
	add_child_autofree(l)
	return l


func _server_lobby_with(c: MetaContext, conns: Array) -> LobbyScreen:
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.use_server("ws://test/ws")
	var l := LobbyScreen.new(c)
	l.auto_process = false
	add_child_autofree(l)
	return l


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


## 서버 프로필이 늦게 오면 화면 이름이 따라간다 (다시 뽑기 전만)
func test_server_profile_arrives_later() -> void:
	var conns := []
	var l := _server_lobby(conns)
	var c := l.ctx
	l.offer_nickname_intro()
	var ov := l.nickname_intro
	assert_true(ov.visible)
	c.advance(0.016)
	var server := Profile.new_from(c.meta)
	server.nickname = {"a": 7, "n": 8, "num": 900}
	conns.back().push({"t": "profile", "rev": 3, "data": _json(server.to_dict())})
	c.advance(0.016)
	assert_eq(ov.picked, {"a": 7, "n": 8, "num": 900}, "서버 이름")
	assert_eq(ov.tag.text(), Nickname.full_text(server.nickname))
	ov.reroll_button.pressed.emit()
	var draft: Dictionary = ov.picked.duplicate()
	c.profile_changed.emit()
	assert_eq(ov.picked, draft, "다시 뽑은 뒤에는 덮지 않는다")


## 좋아요 → meta nickname, 답 전에는 버튼 꺼짐·닫기 무시, 실패면 토스트·창 그대로
func test_server_ok_sends_meta_and_waits() -> void:
	var conns := []
	var l := _server_lobby(conns)
	var c := l.ctx
	c.advance(0.016)
	var server := Profile.new_from(c.meta)
	server.nickname = {"a": 1, "n": 2, "num": 42}
	conns.back().push({"t": "profile", "rev": 1, "data": _json(server.to_dict())})
	c.advance(0.016)
	l.offer_nickname_intro()
	var ov := l.nickname_intro
	ov.reroll_button.pressed.emit()
	ov.ok_button.pressed.emit()
	c.advance(0.016)
	# 창을 열 때 보낸 "봤음"(278 §4)이 먼저 — 그 답 뒤에 이름 저장이 간다
	var seen: Dictionary = conns.back().sent.back()
	assert_eq(seen["op"], "nick_intro_seen")
	server.nick_intro_seen = true
	conns.back().push(_json({"t": "meta_result", "id": seen["id"], "ok": true, "rev": 2, "data": server.to_dict()}))
	c.advance(0.016)
	var m: Dictionary = conns.back().sent.back()
	assert_eq(m["t"], "meta")
	assert_eq(m["op"], "nickname")
	assert_eq([m["adj"], m["noun"]], [ov.picked["a"], ov.picked["n"]])
	assert_true(ov.ok_button.disabled, "답 전에는 꺼짐")
	ov.close()
	assert_true(ov.visible, "답 전에는 닫히지 않는다")
	conns.back().push(_json({"t": "meta_result", "id": m["id"], "ok": false, "code": "DENIED"}))
	c.advance(0.016)
	assert_true(ov.visible, "실패면 창 그대로")
	assert_false(ov.ok_button.disabled)
	assert_eq(l.toast.text_label.text, tr("NICK_SAVE_FAIL"))
	ov.ok_button.pressed.emit()
	c.advance(0.016)
	m = conns.back().sent.back()
	conns.back().push(_json({"t": "meta_result", "id": m["id"], "ok": false, "code": "TOO_SOON"}))
	c.advance(0.016)
	assert_true(ov.visible, "5초 안에 또 바꾸면 창 그대로 (287 §2-3)")
	assert_eq(l.toast.text_label.text, tr("NICK_TOO_SOON"))
	assert_ne(tr("NICK_TOO_SOON"), "NICK_TOO_SOON", "글자가 있다")
	ov.ok_button.pressed.emit()
	c.advance(0.016)
	m = conns.back().sent.back()
	server.nickname = {"a": ov.picked["a"], "n": ov.picked["n"], "num": 42}
	conns.back().push(_json({"t": "meta_result", "id": m["id"], "ok": true, "rev": 3, "data": server.to_dict()}))
	c.advance(0.016)
	assert_false(ov.visible, "성공이면 닫힌다")
	assert_eq(c.profile.nickname, server.nickname)
	assert_eq(l.battle_tab.nick_tag.text(), Nickname.full_text(server.nickname))


# ── 278: 계정 값 nick_intro_seen (서버 프로필) ─────────────────────────


func _ops(conns: Array, op: String) -> Array:
	var out := []
	for fc: FakeServerConnection in conns:
		for m: Dictionary in fc.sent:
			if m.get("t") == "meta" and m.get("op") == op:
				out.append(m)
	return out


## 서버 프로필을 받는다 (seen = 계정 값)
func _adopt(c: MetaContext, conns: Array, seen: bool, rev: int = 1) -> void:
	c.advance(0.016)
	var server := Profile.new_from(c.meta)
	server.nickname = {"a": 1, "n": 2, "num": 42}
	server.nick_intro_seen = seen
	conns.back().push({"t": "profile", "rev": rev, "data": _json(server.to_dict())})
	c.advance(0.016)


## 계정 값이 참이면 (다른 기기에서 봤다) 기기 값이 거짓이어도 안 뜬다
func test_account_seen_hides_window() -> void:
	var c := _ctx()
	c.profile.nick_intro_seen = true
	var l := _lobby(c)
	assert_false(l.nickname_intro.visible)
	assert_false(c.profile.settings["nick_intro_done"], "기기 값은 그대로")


## 서버 없음: 열 때 기기 값·계정 값 둘 다 참, 기기에 저장
func test_local_sets_both_flags() -> void:
	var l := _lobby(_ctx())
	assert_true(l.nickname_intro.visible)
	assert_true(app.ctx.profile.nick_intro_seen)
	assert_true(_saved().nick_intro_seen, "계정 값도 저장")
	assert_true(_saved().settings["nick_intro_done"])


## 다시 깐 앱 (기기 값 거짓) + 서버 계정 값 참 → 안 뜬다, 요청도 없음
func test_reinstall_with_server_seen_hides_window() -> void:
	var conns := []
	var l := _server_lobby(conns)
	var c := l.ctx
	_adopt(c, conns, true)
	l.offer_nickname_intro()
	assert_false(l.nickname_intro.visible)
	c.advance(0.016)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 0)


## 서버 모드: 창을 열면 조용히 meta nick_intro_seen, 답(참) → 프로필 참, 다음 프로필에서 다시 안 보냄
func test_server_open_sends_seen() -> void:
	var conns := []
	var l := _server_lobby(conns)
	var c := l.ctx
	_adopt(c, conns, false)
	l.offer_nickname_intro()
	assert_true(l.nickname_intro.visible)
	c.advance(0.016)
	var sent := _ops(conns, "nick_intro_seen")
	assert_eq(sent.size(), 1, "요청 하나")
	var server := Profile.new_from(c.meta)
	server.nickname = {"a": 1, "n": 2, "num": 42}
	server.nick_intro_seen = true
	conns.back().push(_json({"t": "meta_result", "id": sent[0]["id"], "ok": true, "rev": 2, "data": server.to_dict()}))
	c.advance(0.016)
	assert_true(c.profile.nick_intro_seen, "서버 값")
	_adopt(c, conns, true, 3)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 1, "이미 맞으면 다시 안 보냄")


## 이전 기기 사용자 (기기 값만 참): 서버 프로필을 받을 때 올려 맞춘다. 답 전에 프로필이 또 와도 하나만
func test_device_flag_syncs_to_server_once() -> void:
	var conns := []
	var c := _ctx()
	c.profile.settings["nick_intro_done"] = true
	var l := _server_lobby_with(c, conns)
	_adopt(c, conns, false)
	assert_false(l.nickname_intro.visible)
	c.advance(0.016)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 1, "올려 맞춤")
	c.refresh_profile()
	_adopt(c, conns, false, 2)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 1, "보내는 중이면 또 안 보냄")


## 실패 OFFLINE: 토스트 없음, 다음 프로필 받기에서 다시. BAD_REQUEST(옛 서버): 이번 실행 멈춤
func test_failure_retry_and_stop() -> void:
	var conns := []
	var c := _ctx()
	c.profile.settings["nick_intro_done"] = true
	var l := _server_lobby_with(c, conns)
	var failed := []
	c.request_failed.connect(func(code: String) -> void: failed.append(code))
	_adopt(c, conns, false)
	c.advance(0.016)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 1)
	conns.back().simulate_close()
	c.advance(0.016)
	assert_eq(failed, [], "토스트 없음")
	assert_eq(l.toast.text_label.text, "", "토스트 없음")
	# 다시 이어지면 프로필 받기 → 다시 보냄
	for i in 400:
		c.advance(0.05)
		if conns.back().is_open() and not conns.back().sent.is_empty():
			break
	_adopt(c, conns, false, 2)
	c.advance(0.016)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 2, "다시 보냄")
	conns.back().push({"t": "error", "code": "BAD_REQUEST"})
	c.advance(0.016)
	c.refresh_profile()
	_adopt(c, conns, false, 3)
	c.advance(0.016)
	assert_eq(_ops(conns, "nick_intro_seen").size(), 2, "옛 서버면 이번 실행 멈춤")


## 세 언어 글자가 창 안에 들어간다
func test_texts_fit_three_locales() -> void:
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var c := _ctx()
		var l := _lobby(c)
		var ov := l.nickname_intro
		assert_true(ov.visible)
		for b: Button in [ov.reroll_button, ov.pick_button, ov.ok_button]:
			assert_ne(b.text, "", loc)
		assert_ne(ov.desc_label.text, "NICK_INTRO_DESC", loc)
		var f := ov.desc_label.get_theme_font(&"font")
		var fs := ov.desc_label.get_theme_font_size(&"font_size")
		assert_lte(f.get_string_size(ov.desc_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, ov.desc_label.size.x, loc + " 설명 한 줄")
