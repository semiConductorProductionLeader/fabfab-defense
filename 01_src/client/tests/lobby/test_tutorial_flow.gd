extends GutTest
## 구현사항 93: 협동 튜토리얼 판 (타이틀 → 튜토리얼 → 완료·보상 → 로비)

const PATH := "user://test_tutorial_profile.json"
const E := 1788220800

var app: App


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _app() -> App:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	return a


func _tap() -> void:
	(app.current as TitleScreen).tap()


func _tutorial() -> MatchScreen:
	app = _app()
	_tap()
	var s := app.current as MatchScreen
	assert_not_null(s, "타이틀 → 튜토리얼 판")
	s.step(0.05)
	return s


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


func test_title_starts_coop_tutorial() -> void:
	var s := _tutorial()
	assert_true(s.tutorial)
	assert_false(s.session.recording.config.solo, "협동 맵")
	assert_true(s.session.recording.config.tutorial)
	assert_true(s.partner_tag.visible, "동료 칩")
	assert_true(s.guide_view.visible)
	assert_eq(s.guide_view.label.text, tr("GUIDE_PARTNER"))
	assert_eq(app.last_mode, "solo", "튜토리얼은 마지막 모드를 바꾸지 않는다")


func test_finish_rewards_and_goes_to_battle_tab() -> void:
	var s := _tutorial()
	var g := app.ctx.profile.gold
	var d := app.ctx.profile.diamonds
	s.guide.skip_all()  # 모든 단계를 끝낸 것으로
	s.step(0.05)
	assert_true(s.tutorial_over)
	assert_true(s.tutorial_done.visible)
	assert_false(s.guide_view.visible)
	assert_eq([app.ctx.profile.gold, app.ctx.profile.diamonds], [g + 1000, d + 50])
	assert_true(_saved().tutorial_rewarded)
	assert_true(_saved().settings["guide_done"])
	assert_string_contains(s.tutorial_done.reward_label.text, "1000")
	var tick := s.session.sim.state.tick
	s.step(0.5)
	assert_eq(s.session.sim.state.tick, tick, "완료 뒤 판은 멈춘다")
	s.tutorial_done.go_button.pressed.emit()
	var l := app.current as LobbyScreen
	assert_not_null(l)
	assert_eq(l.tab, LobbyScreen.TAB_BATTLE)


func test_skip_asks_then_lobby_without_reward() -> void:
	var s := _tutorial()
	var g := app.ctx.profile.gold
	s.guide_view.skip_button.pressed.emit()
	assert_true(s.confirm.visible)
	assert_eq(s.confirm.message_label.text, tr("TUTORIAL_SKIP_CONFIRM"))
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(app.ctx.profile.gold, g, "보상 없음")
	assert_false(_saved().tutorial_rewarded)
	assert_true(_saved().settings["guide_done"])
	# 다음 실행은 로비
	app = _app()
	_tap()
	assert_true(app.current is LobbyScreen)


func test_skip_cancel_keeps_tutorial() -> void:
	var s := _tutorial()
	s.guide_view.skip_button.pressed.emit()
	s.confirm.cancel_button.pressed.emit()
	assert_eq(app.current, s)
	assert_false(s.tutorial_over)


func test_menu_leave_asks_same_confirm() -> void:
	var s := _tutorial()
	s.leave()
	assert_true(s.confirm.visible)
	assert_eq(s.confirm.message_label.text, tr("TUTORIAL_SKIP_CONFIRM"))


func test_rewarded_account_goes_to_lobby() -> void:
	app = _app()
	app.ctx.profile.tutorial_rewarded = true
	_tap()
	assert_true(app.current is LobbyScreen)


func test_match_end_counts_as_finished() -> void:
	var s := _tutorial()
	TestSim.add_enemy(s.session.sim, "basic", 0, 100)
	s.session.sim.state.counter_limit = 0
	for i in 5:
		s.step(0.05)
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE)
	assert_true(s.tutorial_over)
	assert_true(s.tutorial_done.visible)
	assert_false(s.result_overlay.visible, "결과 화면 대신 완료")
	assert_true(app.ctx.profile.tutorial_rewarded)


func test_partner_target_is_partner_zone() -> void:
	var s := _tutorial()
	var r := s._guide_target("partner")
	var partner := 1 - s.session.local_player
	for t in s.session.sim.defs.map.zone_tiles[partner]:
		assert_true(r.has_point(s.vt.tile_center_px(t)))
	for t in s.session.sim.defs.map.zone_tiles[s.session.local_player]:
		assert_false(r.has_point(s.vt.tile_center_px(t)), "내 구역 칸은 밖")


## 최종 리뷰 I1: 받기 실패는 "이미 받음"이 아니라 연결 실패 + 다시 받기. 기다리는 동안은 받는 중
func test_claim_failure_offers_retry() -> void:
	var s := _tutorial()
	s._finish_tutorial_ui()
	assert_true(s.tutorial_done.visible, "바로 창")
	assert_eq(s.tutorial_done.reward_label.text, tr("TUTORIAL_CLAIMING"))
	assert_true(s.tutorial_done.go_button.disabled, "받는 중엔 못 나감")
	s.back()
	assert_eq(app.current, s, "받는 중엔 뒤로도 막음 (M2)")
	s._on_tutorial_claim(false, {"code": "OFFLINE"})
	assert_eq(s.tutorial_done.reward_label.text, tr("SERVER_UNREACHABLE"))
	assert_true(s.tutorial_done.retry_button.visible)
	assert_false(s.tutorial_done.go_button.disabled)
	assert_true(app.ctx.profile.settings["tutorial_claim"], "로비에서 다시 받게 남김")
	# 다시 받기 → (로컬) 받음
	s.tutorial_done.retry_button.pressed.emit()
	assert_true(app.ctx.profile.tutorial_rewarded)
	assert_string_contains(s.tutorial_done.reward_label.text, "1000")
	assert_false(s.tutorial_done.retry_button.visible)
	assert_false(_saved().settings["tutorial_claim"])


func test_claim_denied_is_already_taken() -> void:
	var s := _tutorial()
	s._finish_tutorial_ui()
	s._on_tutorial_claim(false, {"code": "DENIED"})
	assert_eq(s.tutorial_done.reward_label.text, tr("TUTORIAL_REWARD_TAKEN"))
	assert_false(s.tutorial_done.retry_button.visible)
	assert_false(app.ctx.profile.settings["tutorial_claim"])


## 받지 못하고 나갔으면 로비가 다시 받는다
func test_lobby_retries_pending_claim() -> void:
	var s := _tutorial()
	s._finish_tutorial_ui()
	s._on_tutorial_claim(false, {"code": "OFFLINE"})
	var g := app.ctx.profile.gold
	s.tutorial_done.go_button.pressed.emit()
	var l := app.current as LobbyScreen
	assert_not_null(l)
	assert_eq(app.ctx.profile.gold, g + 1000)
	assert_false(app.ctx.profile.settings["tutorial_claim"])
	assert_true(l.toast.visible)
