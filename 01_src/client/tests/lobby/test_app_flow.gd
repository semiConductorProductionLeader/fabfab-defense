extends GutTest
## 구현사항 15 §2·§5·§6·§8: 앱 흐름 (타이틀 → 로비 → 판 → 결과 보상 → 로비/다시 하기)

const PATH := "user://test_app_profile.json"
const E := 1788220800

var app: App
var _ad_calls := 0


func after_each() -> void:
	# App._swap이 queue_free한 이전 화면을 고아 집계 전에 지운다
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _ctx() -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	# 튜토리얼 판은 test_tutorial_flow가 본다 (93): 타이틀 → 로비
	c.profile.settings["guide_done"] = true
	return c


func _app(args: PackedStringArray = PackedStringArray()) -> App:
	var a := App.new()
	a.ctx = _ctx()
	a.auto_boot = false
	a.auto_process = false
	# 기존 흐름은 타이틀부터 (스플래시는 41 테스트가 따로 본다)
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(args)
	return a


func _lobby() -> LobbyScreen:
	app = _app()
	(app.current as TitleScreen).tap()
	return app.current as LobbyScreen


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


func _match() -> MatchScreen:
	return app.current as MatchScreen


## 적이 나올 때까지 진행한 뒤 카운터 한도 0으로 끝낸다
func _finish_match() -> void:
	var s := _match()
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.enemies.size() > 0:
			break
	s.session.sim.state.counter_limit = 0
	for i in 3:
		s.step(0.05)
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE, "판이 끝났다")


func test_title_to_lobby_battle_tab() -> void:
	app = _app()
	assert_true(app.current is TitleScreen)
	(app.current as TitleScreen).tap()
	assert_true(app.current is LobbyScreen)
	assert_eq((app.current as LobbyScreen).tab, LobbyScreen.TAB_BATTLE)


## 113 §2: 첫 버전은 보통만 — 전투 탭에 난이도 고르기가 없다
func test_battle_tab_has_no_difficulty_choice() -> void:
	var lobby := _lobby()
	for m in ["diff_pill", "normal_button", "hard_button"]:
		assert_false(m in lobby.battle_tab, m)


func test_solo_match_uses_profile_config() -> void:
	var lobby := _lobby()
	app.ctx.profile.facility_levels["cleanroom_filter"] = 7
	app.ctx.save()
	lobby.battle_tab.solo_button.pressed.emit()
	assert_true(app.current is MatchScreen)
	assert_false(_match().standalone)
	assert_true(_match().session.sim.state.counter_limit == 102, "클린룸 7레벨 = +2 (151)")
	assert_true(_match().session.sim.state.players[0].controlled_by == 0)


func test_result_reward_applied_once_and_saved() -> void:
	var lobby := _lobby()
	lobby.battle_tab.solo_button.pressed.emit()
	var g0 := app.ctx.profile.gold
	_finish_match()
	var reward := MatchRewards.compute(app.ctx.meta, MatchRewards.result_from_state(_match().session.sim.state))
	assert_gt(reward["gold"], 0)
	assert_eq(app.ctx.profile.gold, g0 + reward["gold"])
	assert_eq(_saved().gold, g0 + reward["gold"], "바로 저장")
	for i in 20:
		_match().step(0.05)
	assert_eq(app.ctx.profile.gold, g0 + reward["gold"], "한 번만")
	assert_true(_match().result_overlay.visible)
	assert_true(_match().result_overlay.reward_gold_label.text.contains(str(reward["gold"])))


## 213 §6: 결과 창 열기 → 상점과 같은 카드 뒤집기 창에 받은 아이템, 첫 승리면 일반 상자부터
func test_result_open_items_shows_box_result() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	var m := _match()
	var items := [{"kind": "cards", "amount": 3, "unit_id": "silicon"}]
	m.reward_model.reward["items"] = items
	m.reward_model.reward["first_win"] = true
	m.result_overlay.show_reward(m.reward_model)
	assert_true(m.result_overlay.open_items_button.visible)
	m.result_overlay.open_items_button.pressed.emit()
	assert_not_null(m.items_overlay)
	assert_true(m.items_overlay.visible)
	assert_eq(m.items_overlay.shown.size(), 1)
	assert_true(m.items_overlay.cards_start() > 0.0, "첫 승리 = 상자 여는 연출부터")
	assert_true(m.items_overlay.get_index() > m.result_overlay.get_index(), "결과 창 위")
	m.reward_model.reward["first_win"] = false
	m.result_overlay.open_items_button.pressed.emit()
	assert_eq(m.items_overlay.cards_start(), 0.0, "판 카드만이면 상자 없이")


func test_double_only_once() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	var g1 := app.ctx.profile.gold
	var reward: Dictionary = _match().reward_model.reward
	_match().result_overlay.double_button.pressed.emit()
	assert_eq(app.ctx.profile.gold, g1 + reward["gold"])
	assert_eq(_saved().gold, g1 + reward["gold"])
	assert_true(_match().result_overlay.double_button.disabled)
	_match().result_overlay.double_button.pressed.emit()
	assert_eq(app.ctx.profile.gold, g1 + reward["gold"], "판마다 한 번")


func test_double_ad_failed_gives_nothing() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	var g1 := app.ctx.profile.gold
	(app.ctx.ads as FakeAds).fail_next = true
	_match().result_overlay.double_button.pressed.emit()
	assert_eq(app.ctx.profile.gold, g1)
	assert_false(_match().result_overlay.double_button.disabled, "다시 시도할 수 있다")
	_match().result_overlay.double_button.pressed.emit()
	assert_gt(app.ctx.profile.gold, g1)


func test_double_ad_free_skips_ad() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	app.ctx.profile.ad_free = true
	app.ctx.ads.finished.connect(func(_k: String, _r: bool) -> void: _ad_calls += 1)
	_finish_match()
	var g1 := app.ctx.profile.gold
	_match().result_overlay.double_button.pressed.emit()
	assert_eq(_ad_calls, 0, "광고를 부르지 않는다")
	assert_gt(app.ctx.profile.gold, g1)


func test_retry_same_mode() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var first := _match()
	_finish_match()
	first.result_overlay.retry_button.pressed.emit()
	assert_true(app.current is MatchScreen)
	assert_ne(app.current, first, "새 판")
	assert_eq(_match().session.sim.defs.map.zone_tiles.size(), 1, "혼자 하기 유지 (혼자 하기 맵)")
	_finish_match()
	_match().result_overlay.lobby_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	var lobby := app.current as LobbyScreen
	lobby.battle_tab.random_button.pressed.emit()
	lobby.step(3.1)
	_finish_match()
	_match().result_overlay.retry_button.pressed.emit()
	assert_true(app.current is LobbyScreen, "협동 다시 하기는 매칭부터")
	assert_true((app.current as LobbyScreen).matchmaking.visible)


func test_random_match_starts_fake_coop() -> void:
	var lobby := _lobby()
	app.ctx.profile.facility_levels["cleanroom_filter"] = 20
	lobby.battle_tab.random_button.pressed.emit()
	assert_true(lobby.matchmaking.visible)
	lobby.step(1.0)
	assert_true(app.current is LobbyScreen)
	lobby.step(2.1)
	assert_true(app.current is MatchScreen)
	var s := _match()
	assert_eq(s.session.local_player, 0)
	assert_eq(s.session.delay_turns, 3)
	var rec := Recording.load_file(PartnerBot.ASSET_PATH)
	assert_eq(s.session.sim.state.counter_limit, 100 + (4 + rec.config.facility_bonus[1]) / 2, "20레벨 = +4 (151)")
	for i in 100:
		s.step(0.05)
	assert_false(s.session.desynced)


func test_matching_cancel_and_solo_start() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	lobby.matchmaking.cancel_button.pressed.emit()
	assert_false(lobby.matchmaking.visible)
	lobby.step(5.0)
	assert_true(app.current is LobbyScreen, "취소하면 판이 시작되지 않는다")
	lobby.battle_tab.random_button.pressed.emit()
	lobby.matchmaking.solo_button.pressed.emit()
	assert_true(app.current is MatchScreen)
	assert_eq(_match().session.sim.defs.map.zone_tiles.size(), 1, "혼자 하기 맵")


func test_friend_room_create_and_join_error() -> void:
	var lobby := _lobby()
	lobby.battle_tab.friend_button.pressed.emit()
	assert_true(lobby.friend_room.visible)
	lobby.friend_room.join_mode_button.pressed.emit()
	lobby.friend_room.code_edit.text = "abc"
	lobby.friend_room.join_button.pressed.emit()
	assert_eq(lobby.friend_room.error_label.text, tr("ROOM_NOT_FOUND"))
	lobby.step(5.0)
	assert_true(app.current is LobbyScreen)
	lobby.friend_room.close()
	lobby.battle_tab.friend_button.pressed.emit()
	lobby.friend_room.create_button.pressed.emit()
	assert_true(Matchmaker.code_valid(lobby.friend_room.code_label.text), lobby.friend_room.code_label.text)
	lobby.step(3.1)
	assert_true(app.current is MatchScreen)
	assert_false(_match().session.sim.state.players[1].controlled_by == 0, "협동")


func test_fake_coop_arg_skips_lobby() -> void:
	app = _app(PackedStringArray(["--fake-coop"]))
	assert_true(app.current is MatchScreen)
	assert_eq(_match().session.delay_turns, 3)


## 최종 리뷰 I2: 2배 광고를 기다리는 동안 결과 화면을 떠날 수 없다
func test_double_ad_waiting_locks_exit_buttons() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	var g1 := app.ctx.profile.gold
	var ads := app.ctx.ads as FakeAds
	ads.hold = true
	var ro := _match().result_overlay
	ro.double_button.pressed.emit()
	assert_true(ro.lobby_button.disabled)
	assert_true(ro.retry_button.disabled)
	ro.lobby_button.pressed.emit()
	assert_true(app.current is MatchScreen, "떠나지 않음")
	ads.resolve(true)
	assert_gt(app.ctx.profile.gold, g1)
	assert_false(ro.lobby_button.disabled)
	assert_false(ro.retry_button.disabled)


# ---- 5단계: 뒤로 가기 (구현사항 17 §5) ----

## 구현사항 19 §5: 판 도중 뒤로 = 메뉴 열기 (판은 버리지 않는다)
func test_back_mid_match_opens_menu() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	s.step(0.05)
	app.back()
	assert_eq(app.current, s, "판 유지")
	assert_true(s.menu.visible, "메뉴가 열린다")
	app.back()
	assert_false(s.menu.visible, "다시 뒤로 = 닫기")
	s.recipe_overlay.open()
	app.back()
	assert_false(s.recipe_overlay.visible, "열린 오버레이는 닫는다")
	assert_false(s.menu.visible)
	assert_eq(app.current, s)


## 21 §4: 선택 중 뒤로 = 선택만 푼다, 다음 뒤로 = 메뉴
func test_back_clears_selection_first() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	var st := s.session.sim.state
	st.players[0].bench[0] = st.new_unit(s.defs.unit_by_id["silicon"], 0)
	s.step(0.0)
	s.debug_tap(s.bench_bar.slot_center(0))
	assert_eq(s.selected["kind"], "bench")
	app.back()
	assert_eq(s.selected["kind"], "none")
	assert_false(s.menu.visible)
	app.back()
	assert_true(s.menu.visible)


## 213 최종 리뷰 I2: 결과 창 위 카드 뒤집기 창이 열려 있으면 뒤로 가기는 그 창만 닫는다
func test_back_closes_items_overlay_first() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	var m := _match()
	m.reward_model.reward["items"] = [{"kind": "cards", "amount": 3, "unit_id": "silicon"}]
	m.result_overlay.show_reward(m.reward_model)
	m.result_overlay.open_items_button.pressed.emit()
	app.back()
	assert_true(app.current is MatchScreen, "로비로 가지 않는다")
	assert_false(m.items_overlay.visible)
	assert_true(m.result_overlay.visible)
	app.back()
	assert_true(app.current is LobbyScreen)


func test_back_on_result_goes_lobby() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	var ads := app.ctx.ads as FakeAds
	ads.hold = true
	_match().result_overlay.double_button.pressed.emit()
	app.back()
	assert_true(app.current is MatchScreen, "2배 광고 대기 중에는 무시")
	ads.resolve(false)
	app.back()
	assert_true(app.current is LobbyScreen)


func test_back_on_title_quits() -> void:
	app = _app()
	var quit := [0]
	app.quit_fn = func() -> void: quit[0] += 1
	app.back()
	assert_eq(quit[0], 1)


func test_tall_screen_fills_match_and_lobby() -> void:
	var l := _lobby()
	app.fit_screen(Vector2(1080, 2424))
	assert_eq(l.size.y, 2424.0)
	l.battle_tab.solo_button.pressed.emit()
	assert_eq(_match().position.y, 0.0, "203 §12: 판 화면이 높이를 채운다 (전 세로 가운데 252)")
	assert_eq(_match().screen_h, 2424.0)


## 최종 리뷰 M-1: 긴 화면에서 판 위아래 띠도 판 바닥색 (33 §4-5, 17 §5a)
func test_tall_screen_match_bands_use_ground_color() -> void:
	var l := _lobby()
	app.fit_screen(Vector2(1080, 2424))
	assert_false(app.ground.visible, "로비는 그라데이션")
	l.battle_tab.solo_button.pressed.emit()
	assert_true(app.ground.visible)
	assert_eq(app.ground.color, MapView.GROUND)
	assert_eq(app.ground.size, Vector2(1080, 2424))


## Android는 한 번 누름에 같은 프레임에 요청 두 번, 길게 누르면 약 400ms 뒤부터 반복 요청을 보낸다
## (에뮬레이터 logcat 확인) → 마지막 요청에서 BACK_REPEAT_MS 안에 온 요청은 무시 (누르고 있는 동안 계속 연장)
func test_back_request_debounced() -> void:
	var lobby := _lobby()
	var now := [1000]
	app.now_ms_fn = func() -> int: return now[0]
	lobby.nickname_intro.close()  # 처음 이름 정하기 창 (274)
	lobby.patch_notes.close()  # 새 버전 패치노트 자동 창 (179 §4)
	lobby.attendance.close()  # 그다음 출석 자동 창 (217 §5)
	lobby.settings.open()
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(lobby.settings.visible, "설정 닫힘")
	assert_false(lobby.confirm.visible, "같은 순간 두 번째 요청은 무시")
	for k in 3:
		now[0] += 400
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(lobby.confirm.visible, "길게 누름 반복은 무시")
	now[0] += App.BACK_REPEAT_MS + 1
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(lobby.confirm.visible, "손을 뗀 뒤 새로 누르면 받는다")


## 최종 리뷰: 긴 화면에서 타이틀 위아래 띠를 눌러도 시작한다
func test_title_fills_tall_screen() -> void:
	app = _app()
	app.fit_screen(Vector2(1080, 2424))
	var t := app.current as TitleScreen
	assert_true(t.get_global_rect().has_point(Vector2(540, 2410)), "아래 띠도 타이틀 입력 영역")
	assert_true(t.get_global_rect().has_point(Vector2(540, 10)), "위 띠도")


# ---- 인게임 메뉴 (구현사항 19) ----

func test_menu_volume_mute_saved_and_applied() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var m := _match().menu
	_match().hud.menu_button.pressed.emit()
	assert_true(m.sfx_row.visible)
	m.sfx_row.mute_button.pressed.emit()
	assert_eq(app.ctx.profile.settings["sfx_volume"], 0)
	assert_eq(_saved().settings["sfx_volume"], 0)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioSettings.BUS_SFX)), "판 안에서 바로 버스에")
	m.sfx_row.mute_button.pressed.emit()
	assert_eq(_saved().settings["sfx_volume"], 80, "다시 누르면 전 값")
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioSettings.BUS_SFX)))
	m.vibration_button.pressed.emit()
	assert_false(_saved().settings["vibration"])


func test_boot_applies_saved_volumes_to_buses() -> void:
	var a := App.new()
	a.ctx = _ctx()
	a.ctx.profile.settings["sfx_volume"] = 0
	a.ctx.profile.settings["bgm_volume"] = 50
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	var sfx := AudioServer.get_bus_index(AudioSettings.BUS_SFX)
	var bgm := AudioServer.get_bus_index(AudioSettings.BUS_BGM)
	assert_true(AudioServer.is_bus_mute(sfx), "15 §5 바뀜 1: 효과음 0 → 버스 끔")
	assert_false(AudioServer.is_bus_mute(bgm))
	assert_almost_eq(AudioServer.get_bus_volume_db(bgm), AudioSettings.volume_db(50), 0.01)
	AudioSettings.apply({})  # 다른 테스트를 위해 기본으로


func test_menu_shake_toggle_reaches_death_fx() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	assert_true(s.effect_layer.death_fx().shake_enabled, "기본 켬")
	s.hud.menu_button.pressed.emit()
	s.menu.shake_button.pressed.emit()
	assert_false(_saved().settings["shake"])
	assert_false(s.effect_layer.death_fx().shake_enabled, "판에 바로")


func test_shake_setting_off_applies_at_match_start() -> void:
	var l := _lobby()
	app.ctx.profile.settings["shake"] = false
	l.battle_tab.solo_button.pressed.emit()
	assert_false(_match().effect_layer.death_fx().shake_enabled)


func test_slot_window_skip_toggle_saved() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	assert_false(s.slot_overlay.skip_spin, "299 §3: 기본 끔")
	assert_false("slot_skip_button" in s.menu, "299 바뀜 1: 판 안 메뉴에는 없다")
	s.action_bar.slot_button.pressed.emit()
	assert_true(s.slot_overlay.skip_button.text.ends_with(tr("OFF")))
	s.slot_overlay.skip_button.pressed.emit()
	assert_true(_saved().settings["slot_skip"], "창 안 토글이 기기 설정에 저장")
	assert_true(s.slot_overlay.skip_spin)
	assert_true(s.slot_overlay.skip_button.text.ends_with(tr("ON")))
	s.slot_overlay.skip_button.pressed.emit()
	assert_false(_saved().settings["slot_skip"], "다시 누르면 끔")


func test_slot_skip_setting_on_applies_at_match_start() -> void:
	var l := _lobby()
	app.ctx.profile.settings["slot_skip"] = true
	l.battle_tab.solo_button.pressed.emit()
	assert_true(_match().slot_overlay.skip_spin)


func test_solo_leave_goes_lobby_with_forfeit_reward() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.wave.number >= 2:
			break
	var st := s.session.sim.state
	st.wave.number = 8
	var res := MatchRewards.result_from_state(st)
	res["wave_reached"] = 7
	var expected := MatchRewards.compute(app.ctx.meta, res)
	assert_gt(expected["gold"], 0)
	expected["xp"] += app.ctx.meta.raw["match_rewards"]["first_match_xp"]  # 189 §2-1: 오늘 첫 판 (알림은 합계)
	var g0 := app.ctx.profile.gold
	var xp0: int = app.ctx.profile.pass_state["xp"]
	s.hud.menu_button.pressed.emit()
	s.menu.leave_button.pressed.emit()
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen, "결과 화면 없이 바로 로비")
	assert_eq(app.ctx.profile.gold, g0 + expected["gold"], "깬 웨이브(7)까지의 패배 보상")
	assert_eq(app.ctx.profile.pass_state["xp"], xp0 + expected["xp"], "경험치도 깬 웨이브 기준")
	assert_eq(_saved().gold, g0 + expected["gold"], "바로 저장")
	var lobby := app.current as LobbyScreen
	assert_true(lobby.toast.visible, "로비 알림")
	assert_eq(lobby.toast.text_label.text, tr("REWARD_GOLD").format({"n": expected["gold"]}) + " · " + tr("REWARD_XP").format({"n": expected["xp"]}))


## 19 §4: 깬 웨이브가 MatchScreen.FORFEIT_MIN_CLEARED 미만이면 포기 보상 없음 (포기·다시 하기 반복 방지)
func test_early_forfeit_gives_no_reward() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.wave.number >= 2:
			break
	s.session.sim.state.wave.number = MatchScreen.FORFEIT_MIN_CLEARED
	var g0 := app.ctx.profile.gold
	var xp0: int = app.ctx.profile.pass_state["xp"]
	s.leave()
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(app.ctx.profile.gold, g0)
	assert_eq(app.ctx.profile.pass_state["xp"], xp0)
	assert_false((app.current as LobbyScreen).toast.visible, "보상 없으면 알림 없음")


## 확인 창을 띄운 채 판이 끝나면 메뉴·확인은 닫히고 결과가 보이며 보상은 한 번
func test_match_end_hides_menu_and_confirm() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := _match()
	s.step(0.05)
	s.hud.menu_button.pressed.emit()
	s.menu.leave_button.pressed.emit()
	assert_true(s.confirm.visible)
	var g0 := app.ctx.profile.gold
	s.session.sim.state.counter_limit = 0
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.outcome != SimConst.Outcome.NONE:
			break
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE)
	s.step(0.05)
	assert_false(s.menu.visible)
	assert_false(s.confirm.visible)
	assert_true(s.result_overlay.visible)
	var g1 := app.ctx.profile.gold
	assert_gt(g1, g0 - 1)
	s.confirm.ok_button.pressed.emit()
	s.step(0.05)
	assert_eq(app.ctx.profile.gold, g1, "보상 한 번")


func test_coop_leave_goes_lobby_without_reward() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	lobby.step(3.1)
	var s := _match()
	for i in 100:
		s.step(0.05)
	var g0 := app.ctx.profile.gold
	var xp0: int = app.ctx.profile.pass_state["xp"]
	s.hud.menu_button.pressed.emit()
	s.menu.leave_button.pressed.emit()
	assert_eq(s.confirm.message_label.text, tr("LEAVE_CONFIRM_COOP"))
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(app.ctx.profile.gold, g0)
	assert_eq(app.ctx.profile.pass_state["xp"], xp0)


## 41 §4: 스플래시 → 타이틀
func _splash_app() -> App:
	var a := App.new()
	a.ctx = _ctx()
	a.auto_boot = false
	a.auto_process = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	return a


func test_boot_shows_splash_then_title() -> void:
	app = _splash_app()
	assert_true(app.current is SplashScreen)
	var sp := app.current as SplashScreen
	assert_false(sp.auto_process)
	sp.skip()
	sp.skip()
	assert_true(app.current is TitleScreen)


func test_back_on_splash_quits() -> void:
	app = _splash_app()
	var quit := [0]
	app.quit_fn = func() -> void: quit[0] += 1
	app.back()
	assert_eq(quit[0], 1)


func test_splash_fills_tall_screen() -> void:
	app = _splash_app()
	app.fit_screen(Vector2(1080, 2424))
	assert_eq(app.current.position, Vector2.ZERO)
	assert_eq(app.current.size.y, 2424.0)


func test_fake_coop_skips_splash() -> void:
	var a := App.new()
	a.ctx = _ctx()
	a.auto_boot = false
	a.auto_process = false
	add_child_autofree(a)
	a.boot(PackedStringArray(["--fake-coop"]))
	app = a
	assert_true(app.current is MatchScreen)


# ── 119: 웨이퍼 (판 시작 에너지) ──────────────────────────────


func _drain_wafers() -> void:
	app.ctx.profile.wafers = 4
	app.ctx.profile.wafer_at = app.ctx.now()
	app.ctx.save()


func test_solo_spends_wafers_locally() -> void:
	var lobby := _lobby()
	lobby.battle_tab.solo_button.pressed.emit()
	assert_true(app.current is MatchScreen)
	assert_eq(Wafers.count(app.ctx.profile, app.ctx.meta, app.ctx.now()), 25)
	assert_eq(_saved().wafers, 25, "저장")


func test_fake_coop_spends_wafers_locally() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	for i in 200:
		lobby.step(0.1)
		if app.current is MatchScreen:
			break
	assert_true(app.current is MatchScreen, "가짜 매칭 성립")
	assert_eq(app.ctx.profile.wafers, 25)


func test_short_wafers_open_overlay_instead_of_match() -> void:
	var lobby := _lobby()
	_drain_wafers()
	for b: Button in [lobby.battle_tab.solo_button, lobby.battle_tab.random_button, lobby.battle_tab.friend_button]:
		b.pressed.emit()
		assert_true(app.current is LobbyScreen, b.text)
		assert_true(lobby.wafer_overlay.visible, b.text)
		assert_false(lobby.matchmaking.visible)
		assert_false(lobby.friend_room.visible)
		lobby.wafer_overlay.close()
	assert_eq(app.ctx.profile.wafers, 4, "쓰지 않음")


func test_tutorial_is_free_even_when_short() -> void:
	var a := App.new()
	var c := _ctx()
	c.profile.settings["guide_done"] = false
	c.profile.wafers = 0
	c.profile.wafer_at = c.now()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	app = a
	(a.current as TitleScreen).tap()
	var lobby := a.current as LobbyScreen
	if lobby != null:
		lobby.battle_tab.solo_button.pressed.emit()
	assert_true(a.current is MatchScreen, "튜토리얼 판")
	assert_eq(c.profile.wafers, 0)


func test_solo_retry_when_short_goes_to_lobby_overlay() -> void:
	_lobby().battle_tab.solo_button.pressed.emit()
	_finish_match()
	_drain_wafers()
	_match().result_overlay.retry_button.pressed.emit()
	for i in 3:
		if app.current is MatchScreen:
			_match().step(0.05)
	assert_true(app.current is LobbyScreen)
	assert_true((app.current as LobbyScreen).wafer_overlay.visible)


## 149 §6: 웨이퍼는 위 재화 줄 칸 (전투 탭 알약은 없앰). 다음 충전 시간은 웨이퍼 창
func test_top_bar_wafer_chip_opens_overlay() -> void:
	var lobby := _lobby()
	var i := LobbyModel.CURRENCIES.find("wafers")
	assert_eq(lobby.currency_labels[i].text, "30/30")
	Wafers.spend(app.ctx.profile, app.ctx.meta, app.ctx.now())
	app.ctx.save()
	assert_eq(lobby.currency_labels[i].text, "25/30")
	lobby.wafer_chip_button.pressed.emit()
	assert_true(lobby.wafer_overlay.visible)
	assert_string_contains(lobby.wafer_overlay.next_label.text, "6:00")
	# 창을 연 채로 시간이 가면 다음 충전 글자도 1초마다 (리뷰 M-1)
	lobby.wafer_overlay.next_label.text = ""
	lobby.step(1.1)
	assert_ne(lobby.wafer_overlay.next_label.text, "")


func test_wafer_overlay_ad_and_refill() -> void:
	var lobby := _lobby()
	var p := app.ctx.profile
	_drain_wafers()
	var o := lobby.wafer_overlay
	o.open_overlay()
	assert_string_contains(o.count_label.text, "4/30")
	assert_string_contains(o.ad_button.text, "+5")
	o.ad_button.pressed.emit()
	assert_eq(p.wafers, 9)
	assert_string_contains(o.count_label.text, "9/30")
	o.ad_button.pressed.emit()
	assert_eq(p.wafers, 14)
	assert_true(o.ad_button.disabled, "하루 2번")
	p.diamonds = 29
	o.refresh()
	assert_true(o.refill_button.disabled)
	p.diamonds = 30
	o.refresh()
	assert_eq(o.refill_button.text, "다이아 30", "가격만 (→ +30 없음)")
	assert_false(o.refill_button.disabled)
	o.refill_button.pressed.emit()
	assert_eq(p.wafers, 44)
	assert_eq(p.diamonds, 0)
	assert_eq(_saved().wafers, 44)


# ── 272: 단어 조합 닉네임 화면 ─────────────────────────


func test_fake_random_found_phase_and_partner_tag() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	var mine := Nickname.full_text(app.ctx.profile.nickname)
	assert_ne(mine, "")
	assert_eq(lobby.matchmaking.my_name_label.text, tr("MY_NAME").format({"name": mine}), "기다림 판에 내 이름")
	lobby.step(2.9)
	lobby.step(0.15)
	assert_true(lobby.matchmaking.is_found(), "성사 판")
	assert_true(app.current is LobbyScreen)
	assert_eq(lobby.matchmaking.title_label.text, tr("MATCH_FOUND"))
	var partner: Dictionary = app.ctx.matchmaker.partner_name(0)
	assert_true(Nickname.valid(partner))
	assert_eq(lobby.matchmaking.found_tag.text(), Nickname.full_text(partner))
	lobby.step(MatchmakingOverlay.FOUND_SEC)
	assert_true(app.current is MatchScreen)
	var s := _match()
	assert_eq(s.partner_tag.text(), Nickname.full_text(partner), "판 이름표 = 성사 판의 동료")
	assert_eq(s.names[0], app.ctx.profile.nickname, "내 자리 = 내 프로필")
	_finish_match()
	assert_true(s.result_overlay.partner_tag.visible, "결과에 동료 이름")
	assert_false(s.result_overlay.team_label.visible)
	assert_eq(s.result_overlay.partner_tag.text(), Nickname.full_text(partner))


func test_friend_room_my_name_and_found() -> void:
	var lobby := _lobby()
	lobby.battle_tab.friend_button.pressed.emit()
	lobby.friend_room.create_button.pressed.emit()
	assert_eq(lobby.friend_room.my_name_label.text,
		tr("MY_NAME").format({"name": Nickname.full_text(app.ctx.profile.nickname)}), "방 만든 쪽에 내 이름")
	lobby.step(2.9)
	lobby.step(0.15)
	assert_true(lobby.friend_room.is_found())
	assert_eq(lobby.friend_room.title_label.text, tr("FRIEND_JOINED"))
	assert_eq(lobby.friend_room.found_tag.text(), Nickname.full_text(app.ctx.matchmaker.partner_name(0)))
	lobby.friend_room.close()
	assert_true(lobby.friend_room.visible, "성사 판은 닫히지 않는다")
	lobby.step(MatchmakingOverlay.FOUND_SEC)
	assert_true(app.current is MatchScreen)


## 344 §2: 튜토리얼은 혼자 맵이라 동료 이름표가 없다 (전: 녹화 동료 닉네임)
func test_tutorial_has_no_partner_tag() -> void:
	app = _app()
	app.start_match("tutorial")
	assert_true(_match().session.recording.config.solo)
	assert_null(_match().partner_pill)


func test_solo_result_keeps_solo_line() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	lobby.matchmaking.solo_button.pressed.emit()
	assert_null(_match().partner_pill, "혼자 하기는 이름표 없음")
	_finish_match()
	assert_false(_match().result_overlay.partner_tag.visible)
	assert_eq(_match().result_overlay.team_label.text, tr("RESULT_TEAM_SOLO"))


func test_settings_nickname_row_and_change() -> void:
	var lobby := _lobby()
	var p := app.ctx.profile
	lobby.settings_button.pressed.emit()
	var st := lobby.settings
	assert_eq(st.nick_tag.text(), Nickname.full_text(p.nickname), "설정 맨 위 내 이름")
	assert_lt(st.nick_button.position.y, st.locale_buttons[""].position.y, "언어 위")
	st.nick_button.pressed.emit()
	var ov := lobby.nickname_overlay
	assert_true(ov.visible)
	assert_eq(ov.preview.text(), Nickname.full_text(p.nickname))
	assert_true(ov.save_button.disabled, "같은 이름이면 저장 꺼짐")
	var a := (int(p.nickname["a"]) + 1) % Nickname.adj_count()
	(ov.buttons["a"][a] as Button).pressed.emit()
	(ov.buttons["n"][2] as Button).pressed.emit()
	assert_true((ov.buttons["a"][a] as Button).button_pressed, "고른 칸")
	assert_eq(ov.picked["a"], a)
	assert_eq(ov.picked["n"], 2)
	assert_false(ov.save_button.disabled)
	var num: int = p.nickname["num"]
	ov.save_button.pressed.emit()
	assert_false(ov.visible, "저장하면 닫힌다")
	assert_eq(p.nickname, {"a": a, "n": 2, "num": num}, "번호는 그대로")
	assert_eq(st.nick_tag.text(), Nickname.full_text(p.nickname), "설정 줄도 새 이름")
	st.nick_button.pressed.emit()
	ov.reroll_button.pressed.emit()
	assert_true(ov.picked["a"] != a or ov.picked["n"] != 2, "다시 뽑기 = 다른 조합")
	assert_eq(ov.picked["num"], num)
	assert_eq(p.nickname["a"], a, "저장 전에는 프로필 그대로")
	ov.close()

