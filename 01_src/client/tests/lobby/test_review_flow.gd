extends GutTest
## 구현사항 313 §2-1·§2-3·§6: 앱 흐름 속 스토어 평가 요청 — 판 끝 → 로비 차례(출석 뒤) → OS 창, 포기·튜토리얼은 아님, 설정 줄

const PATH := "user://test_review_flow.json"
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


## guide_done = 튜토리얼을 마쳤나. 패치노트는 본 것으로, 출석은 받은 것으로 (자동 창 순서 테스트만 되돌린다)
func _ctx(guide_done := true) -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = guide_done
	c.profile.settings["nick_intro_done"] = true
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	c.profile.attendance_day = c.day()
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


func _fake() -> FakeReview:
	return app.ctx.review as FakeReview


func _match() -> MatchScreen:
	return app.current as MatchScreen


## 적이 나올 때까지 진행한 뒤 카운터 한도 0으로 끝낸다 (패배). won이면 결과만 승리로 바꾼다 — App은 outcome만 본다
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


func _solo() -> void:
	(app.current as LobbyScreen).battle_tab.solo_button.pressed.emit()
	assert_true(app.current is MatchScreen)


## 진 판은 센다, 요청은 없다
func test_lost_match_counts_but_no_ask() -> void:
	_lobby()
	_solo()
	_finish_match(false)
	_match().result_overlay.lobby_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(app.ctx.profile.settings["review_matches"], 1)
	assert_eq(app.ctx.profile.settings["review_wins"], 0)
	assert_eq(_fake().requests, 0)


## 첫 승리 → 결과 창 닫고 로비 → OS 창 한 번
func test_first_win_asks_in_lobby() -> void:
	_lobby()
	_solo()
	_finish_match(true)
	assert_eq(_fake().requests, 0, "결과 창에서는 아직")
	_match().result_overlay.lobby_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(_fake().requests, 1)
	assert_eq(app.ctx.profile.settings["review_asked_n"], 1)
	assert_eq(app.ctx.profile.settings["review_due"], "")
	# 다시 이겨도 두 번 묻지 않는다
	_solo()
	_finish_match(true)
	_match().result_overlay.lobby_button.pressed.emit()
	assert_eq(_fake().requests, 1)


## 336 §5: 5판째(이김 없이)는 더는 묻지 않는다
func test_fifth_match_no_longer_asks() -> void:
	_lobby()
	for i in 5:
		_solo()
		_finish_match(false)
		_match().result_overlay.lobby_button.pressed.emit()
		assert_true(app.current is LobbyScreen)
	assert_eq(_fake().requests, 0)


## 336 §5: 10웨이브 이상 돌파 보상을 받은 판(져도) → 로비에서 요청. 결과 창 보상 모델의 돌파 단계가 간다
func test_milestone_10_match_asks() -> void:
	_lobby()
	_solo()
	_finish_match(false)
	assert_not_null(_match().reward_model)
	_match().reward_model.reward["milestones"] = [5]
	assert_eq(App.best_milestone(_match().reward_model), 5)
	_match().result_overlay.lobby_button.pressed.emit()
	assert_eq(_fake().requests, 0, "5웨이브는 이르다")
	_solo()
	_finish_match(false)
	_match().reward_model.reward["milestones"] = [10, 15]
	assert_eq(App.best_milestone(_match().reward_model), 15)
	_match().result_overlay.lobby_button.pressed.emit()
	assert_eq(_fake().requests, 1)
	assert_eq(app.ctx.profile.settings["review_due"], "")
	assert_eq(App.best_milestone(null), 0)


## 혼자 하기 다시 하기는 로비를 거치지 않는다 → 다음 로비에서 묻는다
func test_retry_defers_to_next_lobby() -> void:
	_lobby()
	_solo()
	_finish_match(true)
	_match().result_overlay.retry_button.pressed.emit()
	assert_true(app.current is MatchScreen, "바로 새 판")
	assert_eq(_fake().requests, 0)
	assert_eq(app.ctx.profile.settings["review_due"], "first_win", "걸려 있다")
	_finish_match(false)
	_match().result_overlay.lobby_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(_fake().requests, 1)
	assert_eq(app.ctx.profile.settings["review_matches"], 2)


## 포기는 세지 않고, 걸려 있던 요청도 지운다
func test_forfeit_clears_due() -> void:
	_lobby()
	_solo()
	_finish_match(true)
	_match().result_overlay.retry_button.pressed.emit()
	assert_eq(app.ctx.profile.settings["review_due"], "first_win")
	var s := _match()
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.wave.number >= 2:
			break
	s.hud.menu_button.pressed.emit()
	s.menu.leave_button.pressed.emit()
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(_fake().requests, 0)
	assert_eq(app.ctx.profile.settings["review_due"], "")
	assert_eq(app.ctx.profile.settings["review_matches"], 1, "포기한 판은 세지 않는다")


## 끊김으로 나온 로비도 묻지 않는다
func test_disconnected_clears_due() -> void:
	_lobby()
	_solo()
	app.ctx.profile.settings["review_due"] = "first_win"
	_match().exit_requested.emit("disconnected")
	assert_true(app.current is LobbyScreen)
	assert_eq(_fake().requests, 0)
	assert_eq(app.ctx.profile.settings["review_due"], "")


## 튜토리얼 판은 세지 않는다 (tutorial_done), 튜토리얼 전 로비는 묻지 않는다
func test_tutorial_never_asks() -> void:
	var c := _ctx(false)
	c.profile.settings["review_due"] = "first_win"
	_app(c)
	(app.current as TitleScreen).tap()
	var l := app.current as LobbyScreen
	assert_not_null(l)
	assert_true(l.ctx.needs_tutorial())
	assert_eq(_fake().requests, 0, "튜토리얼 전 로비")
	assert_eq(app.ctx.profile.settings["review_due"], "first_win", "로비는 지우지 않는다 (판이 지운다)")
	# 튜토리얼 판 끝 (tutorial_done): 세지 않고 지운다
	var m := MatchScreen.new()
	m.tutorial = true
	app._note_review_match(m, "tutorial_done")
	m.free()
	assert_eq(app.ctx.profile.settings["review_matches"], 0, "튜토리얼은 세지 않는다")
	assert_eq(app.ctx.profile.settings["review_due"], "")


## §2-3: 패치노트 → 출석 → 평가 순서. 앞 창을 닫을 때마다 다음
func test_order_after_patch_notes_and_attendance() -> void:
	var c := _ctx()
	c.profile.settings["patch_seen"] = ""
	c.profile.attendance_day = ""
	c.profile.settings["review_due"] = "first_win"
	_app(c)
	var l := app.show_lobby()
	assert_true(l.patch_notes.visible)
	assert_false(l.attendance.visible)
	assert_eq(_fake().requests, 0)
	l.patch_notes.close()
	assert_true(l.attendance.visible)
	assert_eq(_fake().requests, 0, "출석 창이 떠 있는 동안")
	l.attendance.close()
	assert_eq(_fake().requests, 1, "출석 창을 닫으면")
	assert_eq(app.ctx.profile.settings["review_due"], "")


## 그 밖의 창(설정 등)이 떠 있으면 그 창을 닫을 때
func test_waits_for_other_overlay() -> void:
	var l := _lobby()
	app.ctx.profile.settings["review_due"] = "milestone"
	l.settings_button.pressed.emit()
	assert_true(l.settings.visible)
	l.offer_review()
	assert_eq(_fake().requests, 0)
	l.offer_review()
	l.settings.close()
	assert_eq(_fake().requests, 1, "한 번만 연결")


## offers = false(다시 하기 뒤 로비 등)면 자동 창 없이 → 다음 로비
func test_no_offers_keeps_due() -> void:
	_lobby()
	app.ctx.profile.settings["review_due"] = "milestone"
	app.show_lobby(false)
	assert_eq(_fake().requests, 0)
	assert_eq(app.ctx.profile.settings["review_due"], "milestone")
	app.show_lobby()
	assert_eq(_fake().requests, 1)


## §6: 설정의 "평가 남기기" — 스토어 주소가 있을 때만, 라이선스 줄 아래, 누르면 스토어
func test_settings_rate_row() -> void:
	var prev := TranslationServer.get_locale()
	var l := _lobby()
	app.ctx.profile.settings["locale"] = "en"  # 카페 단추는 한국어만 — 이 시험은 평가 줄 하나만 본다 (다시 그릴 때 App이 이 값으로 언어를 정함)
	TranslationServer.set_locale("en")
	l.rebuild_requested.emit()  # 설정 창은 로비와 같이 그려진다 — 언어를 정한 뒤 다시 그린다
	await wait_process_frames(2)
	l = app.current as LobbyScreen
	if l.settings.visible:
		l.settings.close()
	l.settings_button.pressed.emit()
	assert_null(l.settings.rate_button, "주소가 없는 빌드엔 줄이 없다")
	var h0 := l.settings.panel.size.y
	var y0 := l.settings.panel.position.y
	l.settings.close()
	_fake().available_override = true
	l.rebuild_requested.emit()
	await wait_process_frames(2)
	var l2 := app.current as LobbyScreen
	assert_true(l2.settings.visible)
	var s := l2.settings
	assert_not_null(s.rate_button)
	assert_eq(s.rate_button.text, tr("RATE_APP"))
	assert_eq(s.panel.size.y, h0 + SettingsOverlay.RATE_ROW, "패널이 줄만큼 커진다")
	assert_eq(s.panel.position.y, y0 - SettingsOverlay.RATE_ROW / 2.0, "세로 가운데 유지")
	assert_gt(s.rate_button.position.y, s.license_button.position.y + s.license_button.size.y - 1, "라이선스 아래")
	assert_gt(s.version_label.position.y, s.rate_button.position.y + s.rate_button.size.y - 1, "버전 글은 그 아래")
	assert_lt(s.version_label.position.y + s.version_label.size.y, s.panel.size.y + 1, "패널 안")
	assert_null(s.cafe_button, "영어 기기엔 카페 단추가 없다")
	s.rate_button.pressed.emit()
	assert_eq(_fake().opened, ["fake://store/review"])
	assert_eq(app.ctx.profile.settings["review_asked_n"], 0, "횟수와 무관")
	TranslationServer.set_locale(prev)


## 2026-10-09: 한국어 기기는 같은 줄에 "공식 카페" — 평가가 없으면 줄 전체, 있으면 반씩
func test_settings_cafe_button() -> void:
	var prev := TranslationServer.get_locale()
	var l := _lobby()
	app.ctx.profile.settings["locale"] = "ko"
	TranslationServer.set_locale("ko")
	l.rebuild_requested.emit()  # 설정 창은 로비와 같이 그려진다 — 언어를 정한 뒤 다시 그린다
	await wait_process_frames(2)
	l = app.current as LobbyScreen
	if l.settings.visible:
		l.settings.close()
	l.settings_button.pressed.emit()
	var s := l.settings
	assert_null(s.rate_button)
	assert_not_null(s.cafe_button)
	assert_eq(s.cafe_button.text, tr("OFFICIAL_CAFE"))
	assert_eq(s.cafe_button.size.x, 840.0, "평가가 없으면 줄 전체")
	assert_gt(s.cafe_button.position.y, s.license_button.position.y + s.license_button.size.y - 1, "라이선스 아래")
	assert_gt(s.version_label.position.y, s.cafe_button.position.y + s.cafe_button.size.y - 1, "버전 글은 그 아래")
	var opened: Array[String] = []
	s.open_url = func(url: String) -> void: opened.append(url)
	s.cafe_button.pressed.emit()
	assert_eq(opened, [SettingsOverlay.CAFE_URL])
	var h0 := s.panel.size.y
	s.close()
	_fake().available_override = true
	l.rebuild_requested.emit()
	await wait_process_frames(2)
	var s2 := (app.current as LobbyScreen).settings
	assert_not_null(s2.rate_button)
	assert_not_null(s2.cafe_button)
	assert_eq(s2.panel.size.y, h0, "한 줄을 나눠 쓴다 — 패널은 그대로")
	assert_eq(s2.rate_button.position.y, s2.cafe_button.position.y)
	assert_gt(s2.cafe_button.position.x, s2.rate_button.position.x + s2.rate_button.size.x - 1, "평가 오른쪽")
	TranslationServer.set_locale(prev)
