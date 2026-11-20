extends GutTest
## 구현사항 343 §2-1·§3·§4·§7: 로컬 알림 — 첫 판 뒤 "알림 받을까요?"(출석 뒤·평가 앞, 기기마다 한 번),
## 앱 뒤로 → 예약, 앞으로 → 모두 지움, 설정 "알림" 줄, 기기 값, 플레이 기록 push

const PATH := "user://test_notify_flow.json"
const E := 1788220800

var app: App


func before_each() -> void:
	TranslationServer.set_locale("ko")


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## 앞 시험이 둔 언어로 되돌린다 (뒤 시험의 글자 폭이 언어에 따라 다르다 — 남의 상태를 바꾸지 않게)
var _prev_locale := ""


func before_all() -> void:
	_prev_locale = TranslationServer.get_locale()


func after_all() -> void:
	TranslationServer.set_locale(_prev_locale)
	UiTheme.apply_locale_font(_prev_locale)


## 튜토리얼·이름·패치노트·출석은 끝낸 계정. available = 플러그인이 있는 빌드인가
func _ctx(available := true) -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	c.profile.attendance_day = c.day()
	(c.notify as FakeNotify).available_override = available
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


func _lobby(c: MetaContext = null) -> LobbyScreen:
	_app(c if c != null else _ctx())
	(app.current as TitleScreen).tap()
	return app.current as LobbyScreen


func _fake() -> FakeNotify:
	return app.ctx.notify as FakeNotify


func _match() -> MatchScreen:
	return app.current as MatchScreen


## 적이 나올 때까지 진행한 뒤 카운터 한도 0으로 끝낸다 (패배). won이면 결과만 승리로
func _finish_match(won := false) -> void:
	var s := _match()
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.enemies.size() > 0:
			break
	s.session.sim.state.counter_limit = 0
	for i in 3:
		s.step(0.05)
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE, "판이 끝났다")
	if won:
		s.session.sim.state.outcome = SimConst.Outcome.WIN


## 혼자 판 하나를 끝내고 결과 창에서 로비로
func _play_one(won := false) -> LobbyScreen:
	(app.current as LobbyScreen).battle_tab.solo_button.pressed.emit()
	assert_true(app.current is MatchScreen)
	_finish_match(won)
	_match().result_overlay.lobby_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	return app.current as LobbyScreen


# ---- §3 묻기 ----

func test_asks_after_first_match_then_grants() -> void:
	var l := _lobby()
	assert_false(l.notify_ask.visible, "판을 끝내기 전에는 묻지 않는다")
	l = _play_one()
	assert_true(l.notify_ask.visible, "튜토리얼 아닌 판을 처음 끝낸 뒤 로비")
	assert_eq(l.notify_ask.title_label.text, "알림 받을까요?")
	assert_string_contains(l.notify_ask.desc_label.text, "오전 8시~밤 9시")
	assert_true(l.notify_ask.desc_label.text.contains("\n"), "두 줄 (csv의 \\n)")
	assert_true(app.ctx.profile.settings["notify_asked"], "열 때 저장 — 기기마다 한 번")
	assert_true(LocalMetaStore.new(PATH).load_profile(app.ctx.meta).settings["notify_asked"])
	l.notify_ask.yes_button.pressed.emit()
	assert_eq(_fake().permission_requests, 1, "알림 받기 → OS 권한")
	assert_true(app.ctx.profile.settings["notify"], "허용 → 켬")
	assert_false(l.notify_ask.visible, "답이 오면 닫힌다")
	assert_true(app.ctx.notify_on())
	l = _play_one()
	assert_false(l.notify_ask.visible, "다시 묻지 않는다")


func test_denied_or_no_turns_off() -> void:
	var l := _lobby()
	_fake().grant = false
	l = _play_one()
	l.notify_ask.yes_button.pressed.emit()
	assert_false(app.ctx.profile.settings["notify"], "거부 → 끔")
	assert_false(l.notify_ask.visible)
	# 괜찮아요
	app.ctx.profile.settings["notify_asked"] = false
	app.ctx.profile.settings["notify_due"] = true
	l.offer_notify_ask()
	assert_true(l.notify_ask.visible)
	var n := _fake().permission_requests
	l.notify_ask.no_button.pressed.emit()
	assert_false(l.notify_ask.visible)
	assert_eq(_fake().permission_requests, n, "괜찮아요는 OS 권한을 묻지 않는다")
	assert_false(app.ctx.profile.settings["notify"])
	# 닫기(X·바깥·뒤로)도 괜찮아요와 같다
	app.ctx.profile.settings["notify"] = true
	app.ctx.profile.settings["notify_asked"] = false
	app.ctx.profile.settings["notify_due"] = true
	l.offer_notify_ask()
	l.back()
	assert_false(l.notify_ask.visible)
	assert_false(app.ctx.profile.settings["notify"], "닫기 → 끔")


## OS 권한 답을 기다리는 동안 창은 떠 있고 버튼은 막힌다 (그동안 다른 자동 창이 겹치지 않게)
func test_waits_for_os_answer() -> void:
	var l := _lobby()
	_fake().auto_answer = false
	l = _play_one()
	l.notify_ask.yes_button.pressed.emit()
	assert_true(l.notify_ask.visible)
	assert_true(l.notify_ask.yes_button.disabled)
	assert_true(l.notify_ask.no_button.disabled)
	_fake().answer(true)
	assert_false(l.notify_ask.visible)
	assert_true(app.ctx.profile.settings["notify"])


func test_no_plugin_no_ask() -> void:
	var l := _lobby(_ctx(false))
	l = _play_one()
	assert_false(l.notify_ask.visible, "에디터·맥·헤드리스는 띄우지 않는다")
	assert_false(app.ctx.profile.settings["notify_asked"])
	assert_false(app.ctx.notify_ask_due())


func test_ask_rules() -> void:
	var c := _ctx()
	assert_false(c.notify_ask_due(), "판을 끝내기 전")
	c.note_match_done(false)
	assert_true(c.profile.settings["notify_due"])
	assert_true(c.notify_ask_due())
	c.profile.settings["guide_done"] = false
	assert_false(c.notify_ask_due(), "튜토리얼 전")
	c.profile.settings["guide_done"] = true
	c.mark_notify_asked()
	assert_false(c.notify_ask_due(), "물은 뒤로 없음")
	assert_false(c.profile.settings["notify_due"])
	c.note_match_done(true)
	assert_false(c.profile.settings["notify_due"], "물은 뒤에는 차례를 다시 적지 않는다")


## 출석 창이 떠 있으면 닫은 뒤, 평가 요청은 알림 창을 닫은 뒤 (343 §3 차례: 출석 → 알림 → 계정 권유 → 평가)
func test_order_attendance_then_ask_then_review() -> void:
	var c := _ctx()
	c.profile.attendance_day = ""  # 오늘 출석을 받을 수 있다
	var l := _lobby(c)
	var attendance_open := l.attendance.visible
	if attendance_open:
		l.attendance.close()
	# 첫 승리 → 평가 계기 + 알림 차례. 다시 하기(offers=false)가 아니라 로비로
	c.attendance_offered_day = ""
	l = _play_one(true)
	assert_true(l.attendance.visible, "출석이 먼저")
	assert_false(l.notify_ask.visible)
	assert_eq((c.review as FakeReview).requests, 0)
	l.attendance.close()
	assert_true(l.notify_ask.visible, "출석을 닫으면 알림")
	assert_eq((c.review as FakeReview).requests, 0, "평가는 알림 창 뒤")
	l.notify_ask.yes_button.pressed.emit()
	assert_false(l.notify_ask.visible)
	assert_eq((c.review as FakeReview).requests, 1, "알림 창을 닫으면 평가")


func test_ask_texts_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		var o := NotifyAskOverlay.new()
		add_child_autofree(o)
		o.setup()
		for k in ["NOTIFY_ASK_TITLE", "NOTIFY_ASK_BODY", "NOTIFY_ASK_YES", "NOTIFY_ASK_NO", "NOTIFICATIONS", "NOTIFY_DENIED_TOAST"]:
			assert_ne(tr(k), k, "%s %s 번역" % [loc, k])
		var d := o.desc_label
		var font := d.get_theme_font("font")
		var fs := d.get_theme_font_size("font_size")
		var h := font.get_multiline_string_size(d.text, HORIZONTAL_ALIGNMENT_CENTER, d.size.x, fs).y
		assert_lte(h, d.size.y, "%s 본문 높이 %d" % [loc, h])
		await wait_process_frames(1)
		for b in [o.yes_button, o.no_button]:
			if b is UiButton:
				assert_false((b as UiButton).layout_parts().has("text_scale_x"), "%s: %s 옆으로 눌림" % [loc, b.text])
			assert_lte(b.get_global_rect().end.y, o.panel.get_global_rect().end.y, "%s 버튼이 판 안" % loc)
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)


# ---- §2-1 예약·지우기 ----

func test_pause_schedules_resume_clears() -> void:
	var l := _lobby()
	assert_gt(_fake().cancel_calls, 0, "앱 시작 때 지운다")
	app._notification(App.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(_fake().schedule_calls, 0, "알림이 꺼져 있으면 예약하지 않는다")
	app.ctx.profile.settings["notify"] = true
	app._notification(App.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(_fake().scheduled.size(), 4, "웨이퍼 가득 → 19:00 넷")
	var ids := _fake().scheduled.map(func(e: Dictionary) -> int: return e["id"])
	assert_eq(ids, [2, 3, 4, 5])
	for e: Dictionary in _fake().scheduled:
		assert_gt(e["at"], app.ctx.now())
		assert_eq(e["title"], "팹팹 랜덤디펜스")
	app._notification(App.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(_fake().scheduled, [], "앞으로 오면 모두 지운다")
	# 웨이퍼를 쓴 뒤 나가면 차는 때 알림 (같은 날 08~21시일 때만 — 시각은 계획 시험이 본다)
	app.ctx.profile.wafers = 0
	app.ctx.profile.wafer_at = app.ctx.now()
	app._notification(App.NOTIFICATION_WM_CLOSE_REQUEST)
	var expect := NotifyPlan.make(app.ctx.now(), app.ctx.device_utc_offset(), 0, 30, 360, 360, app.ctx.daily_unlocked(), 0).size()
	assert_eq(_fake().scheduled.size(), expect)
	app._notification(App.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(_fake().scheduled, [])
	assert_not_null(l)


func test_no_plugin_never_schedules() -> void:
	_lobby(_ctx(false))
	app.ctx.profile.settings["notify"] = true
	assert_false(app.ctx.notify_on())
	app._notification(App.NOTIFICATION_APPLICATION_PAUSED)
	app._notification(App.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(_fake().schedule_calls, 0)
	assert_eq(_fake().cancel_calls, 0)


# ---- §4 설정 줄 ----

func test_settings_row() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	var s := l.settings
	assert_not_null(s.notify_button)
	assert_eq(s.notify_button.text, "알림: 끄기")
	s.notify_button.pressed.emit()
	assert_eq(_fake().permission_requests, 1)
	assert_true(app.ctx.profile.settings["notify"])
	assert_eq(s.notify_button.text, "알림: 켜기")
	_fake().schedule(2, 1, "a", "b")
	s.notify_button.pressed.emit()
	assert_false(app.ctx.profile.settings["notify"])
	assert_eq(_fake().scheduled, [], "끄기 → 예약 모두 지움")
	assert_eq(s.notify_button.text, "알림: 끄기")
	# 거부(또는 iOS에서 예전에 거부) → 끈 채로 토스트
	_fake().grant = false
	s.notify_button.pressed.emit()
	assert_false(app.ctx.profile.settings["notify"])
	assert_eq(l.toast.text_label.text, "기기 설정에서 알림을 켜 주세요")
	# 줄 자리: 진동 줄 아래, 계정·패치노트 줄 위
	assert_gt(s.notify_button.position.y, s.vibration_button.position.y + s.vibration_button.size.y - 1)
	assert_gt(s.patch_notes_button.position.y, s.notify_button.position.y + s.notify_button.size.y - 1)


func test_settings_row_hidden_without_plugin() -> void:
	var c := _ctx(false)
	var s0 := SettingsOverlay.new()
	add_child_autofree(s0)
	s0.setup(c)
	assert_null(s0.notify_button, "플러그인이 없으면 줄이 없다")
	(c.notify as FakeNotify).available_override = true
	var s1 := SettingsOverlay.new()
	add_child_autofree(s1)
	s1.setup(c)
	assert_not_null(s1.notify_button)
	assert_eq(s1.panel.size.y, s0.panel.size.y + SettingsOverlay.NOTIFY_ROW, "줄만큼 커진다")
	assert_eq(s1.panel.position.y, s0.panel.position.y - SettingsOverlay.NOTIFY_ROW / 2.0, "세로 가운데 유지")
	assert_lt(s1.version_label.position.y + s1.version_label.size.y, s1.panel.size.y + 1, "패널 안")


# ---- 기기 값 ----

func test_profile_keeps_device_values() -> void:
	var c := _ctx()
	assert_false(c.profile.settings["notify"], "기본 끔 (물어본 뒤에만 켠다)")
	assert_false(c.profile.settings["notify_asked"])
	c.profile.settings["notify"] = true
	c.profile.settings["notify_asked"] = true
	c.save()
	var back := LocalMetaStore.new(PATH).load_profile(c.meta)
	assert_true(back.settings["notify"])
	assert_true(back.settings["notify_asked"])
	var old := Profile.from_dict({"settings": {"locale": "ko"}}, c.meta)
	assert_false(old.settings["notify"], "옛 저장 → 기본")
	assert_false(old.settings["notify_asked"])
	assert_false(old.settings["notify_due"])
	var junk := Profile.from_dict({"settings": {"notify": "yes", "notify_asked": 1}}, c.meta)
	assert_false(junk.settings["notify"], "bool true만")
	assert_false(junk.settings["notify_asked"])
	# 서버 프로필을 받아도 기기 값 그대로 (37 §7)
	c._on_adopted({}, 3)
	assert_true(c.profile.settings["notify"])
	# 계정 삭제·로그아웃 뒤 새 게스트도 기기 값 그대로
	c._reset_to_new_guest()
	assert_true(c.profile.settings["notify"])
	assert_true(c.profile.settings["notify_asked"])


# ---- §7 플레이 기록 ----

func test_telemetry_push() -> void:
	var c := _ctx()
	var sm := ServerMeta.new("ws://127.0.0.1:1", AccountStore.new())
	sm.connection_factory = func() -> ServerConnection: return FakeServerConnection.new()
	c.telemetry.server = sm
	c.note_match_done(false)
	c.mark_notify_asked()
	c.answer_notify_ask(true)
	c.set_notify_enabled(false)
	(c.notify as FakeNotify).grant = false
	c.set_notify_enabled(true)
	c.answer_notify_ask(false)
	(c.notify as FakeNotify).grant = true
	c.set_notify_enabled(true)
	assert_eq(c.notify_schedule(), 4)
	assert_eq(c.notify_schedule(), 4)
	var ev: Array = c.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "push") \
		.map(func(e: Dictionary) -> String: return "%s %d" % [e["k"], e["v"]])
	assert_eq(ev, ["ask_shown 0", "ask_yes 0", "granted 0", "toggle_off 0", "toggle_on 0", "denied 0", "ask_no 0",
		"toggle_on 0", "granted 0", "scheduled 4"], "예약은 세션마다 처음 한 번")
	assert_true("push" in Telemetry.NAMES)


## 1.0.10 최종 리뷰: 서버에 붙어 utc_offset_sec이 KST로 덮여도 알림은 기기 시간대 19:00 (미국 동부 −5시간)
func test_schedule_uses_device_timezone_not_server_kst() -> void:
	_lobby(_ctx(true))
	app.ctx.profile.settings["notify"] = true
	app.ctx.utc_offset_sec = ServerProtocol.AD_DAY_OFFSET_SEC
	app.ctx.device_utc_offset_override = -5 * 3600
	app._notification(App.NOTIFICATION_APPLICATION_PAUSED)
	assert_gt(_fake().scheduled.size(), 0)
	for e: Dictionary in _fake().scheduled:
		if e["id"] == 1:
			continue
		var local_sec: int = (int(e["at"]) - 5 * 3600) % 86400
		if local_sec < 0:
			local_sec += 86400
		assert_eq(local_sec, 19 * 3600, "기기 시각 19:00 (id %d)" % e["id"])
