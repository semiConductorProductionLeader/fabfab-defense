extends GutTest
## 구현사항 93·95: 협동 튜토리얼 (타이틀 → 로비 안내 → 같이 하기 → 튜토리얼 판 → 완료·보상 → 로비)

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


## 타이틀 → 로비 (전투 탭)
func _lobby() -> LobbyScreen:
	_tap()
	var l := app.current as LobbyScreen
	assert_not_null(l, "타이틀 → 로비")
	l.step(0.016)
	return l


func _tutorial() -> MatchScreen:
	app = _app()
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	assert_not_null(s, "바로 시작 → 튜토리얼 판 (332 §2)")
	s.step(0.05)
	return s


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


func test_title_starts_coop_tutorial() -> void:
	var s := _tutorial()
	assert_true(s.tutorial)
	assert_false(s.session.recording.config.solo, "협동 맵")
	assert_true(s.session.recording.config.tutorial)
	assert_ne(s.map_view.zone_colors(0)["top"], s.map_view.zone_colors(1)["top"], "동료 구역은 주황 (203 §14, 전 동료 칩)")
	assert_true(s.guide_view.visible)
	assert_eq(s.guide_view.label.text, tr("GUIDE_SLOT"), "97: 내 설명 먼저")
	assert_true((s.session.transport as ReplayTransport).hold_partner, "동료는 붙잡힘")
	assert_eq(app.last_mode, "solo", "튜토리얼은 마지막 모드를 바꾸지 않는다")


func test_finish_rewards_and_goes_to_battle_tab() -> void:
	var s := _tutorial()
	var g := app.ctx.profile.gold
	var d := app.ctx.profile.diamonds
	s.guide.skip_all()  # 모든 단계를 끝낸 것으로
	s.step(0.05)
	assert_false(s.tutorial_over, "101 §4: 안내가 끝나도 지금 웨이브가 끝날 때까지 같이 막는다")
	assert_true(_saved().settings["tutorial_claim"], "최종 리뷰 C1: 기다리는 웨이브 중 앱이 꺼져도 로비가 보상을 받는다")
	assert_false(s.guide_view.visible)
	s.session.sim.state.wave.number += 1  # 웨이브가 끝나고 다음 웨이브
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


## 놓기 단계까지 끝낸 튜토리얼 (338 §1-2: 그 전에는 말풍선 건너뛰기가 없다)
func _placed_tutorial() -> MatchScreen:
	var s := _tutorial()
	var sim := s.session.sim
	TestSim.give(sim, 0, "silicon")
	s.step(0.05)
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	s.step(0.05)
	assert_true(s.guide.is_done("place"))
	s.step(2.0)  # 다음 안내(more)는 1.5초 쉼 뒤 (99 §1)
	s.step(0.05)
	return s


func test_skip_asks_then_lobby_without_reward() -> void:
	var s := _placed_tutorial()
	var g := app.ctx.profile.gold
	assert_true(s.guide_view.skip_button.visible)
	s.guide_view.skip_button.pressed.emit()
	assert_true(s.confirm.visible)
	assert_eq(s.confirm.message_label.text, tr("TUTORIAL_SKIP_CONFIRM"))
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(app.ctx.profile.gold, g, "보상 없음")
	assert_false(_saved().tutorial_rewarded)
	assert_true(_saved().settings["guide_done"])
	# 다음 실행은 안내 없는 로비
	app = _app()
	var l := _lobby()
	assert_false(l.guide_view.visible)


func test_skip_cancel_keeps_tutorial() -> void:
	var s := _placed_tutorial()
	s.guide_view.skip_button.pressed.emit()
	s.confirm.cancel_button.pressed.emit()
	assert_eq(app.current, s)
	assert_false(s.tutorial_over)


func test_menu_leave_asks_same_confirm() -> void:
	var s := _tutorial()
	s.leave()
	assert_true(s.confirm.visible)
	assert_eq(s.confirm.message_label.text, tr("TUTORIAL_SKIP_CONFIRM"))


func test_rewarded_account_has_no_lobby_guide() -> void:
	app = _app()
	app.ctx.profile.tutorial_rewarded = true
	var l := _lobby()
	assert_false(l.guide_view.visible)
	l.battle_tab.random_button.pressed.emit()
	assert_eq(app.current, l, "보통 매칭")
	assert_true(l.matchmaking.visible)


func test_match_end_counts_as_finished() -> void:
	var s := _tutorial()
	s.session.sim.state.players[0].spin_count = 1  # 첫 슬롯 뒤 (97: 그 전엔 끝 판정도 멈춤)
	TestSim.put(s.session.sim, 0, "copper", s.session.sim.defs.map.zone_tiles[0][0])  # 338 §1-1: 놓은 뒤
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


## 95 §1·§2·332 §2: 타이틀은 로비, 전투 탭 안내가 큰 시작 버튼을 가리킨다
func test_title_goes_to_lobby_with_start_guide() -> void:
	app = _app()
	var l := _lobby()
	assert_eq(l.tab, LobbyScreen.TAB_BATTLE)
	var v := l.guide_view
	assert_eq(v.get_parent(), l.overlay_root)
	assert_eq(v.get_index(), 0, "팝업이 위에 덮게 첫 자식")
	assert_true(v.visible)
	assert_eq(v.label.text, tr("GUIDE_LOBBY_START"))
	var btn := l.battle_tab.solo_button.get_global_rect()
	assert_true(v.glow.get_global_rect().encloses(btn), "빛 테두리가 바로 시작 둘레")
	assert_true(Rect2(Vector2.ZERO, l.size).encloses(v.bubble.get_global_rect()), "말풍선이 화면 안")
	assert_false(v.bubble.get_global_rect().intersects(btn), "말풍선이 버튼을 가리지 않음")
	var sb: StyleBoxFlat = v.glow.get_theme_stylebox("panel")
	assert_eq(sb.bg_color.a, 0.0, "버튼 색을 덮지 않게 빛 안쪽은 비움")
	assert_eq(sb.shadow_size, 0, "그림자도 안쪽을 덮는다")


func test_lobby_guide_hidden_on_other_tab_and_popup() -> void:
	app = _app()
	var l := _lobby()
	l.select_tab(LobbyScreen.TAB_SHOP)
	l.step(0.016)
	assert_false(l.guide_view.visible)
	l.select_tab(LobbyScreen.TAB_BATTLE)
	l.step(0.016)
	assert_true(l.guide_view.visible)
	l.settings.open()
	l.step(0.016)
	assert_false(l.guide_view.visible)


func test_lobby_skip_ends_guide_then_normal_matching() -> void:
	app = _app()
	var l := _lobby()
	l.guide_view.skip_button.pressed.emit()
	assert_true(l.confirm.visible)
	assert_eq(l.confirm.message_label.text, tr("TUTORIAL_SKIP_CONFIRM"))
	l.confirm.ok_button.pressed.emit()
	l.step(0.016)
	assert_false(l.guide_view.visible)
	assert_true(_saved().settings["guide_done"])
	assert_eq(_saved().settings["guide_steps"].size(), MatchGuide.TUTORIAL_STEPS.size())
	l.battle_tab.random_button.pressed.emit()
	assert_true(l.matchmaking.visible, "보통 매칭")


func test_random_is_normal_matching_while_tutorial_pending() -> void:
	# 332 §2: 튜토리얼 전 탈출구는 랜덤 매칭 (전에는 혼자 하기)
	app = _app()
	var l := _lobby()
	assert_true(app.ctx.needs_tutorial())
	l.battle_tab.random_button.pressed.emit()
	assert_eq(app.current, l, "튜토리얼 판이 아니라")
	assert_true(l.matchmaking.visible, "보통 매칭")
	# 매칭 대기의 혼자 시작 = 보통 혼자 판
	l.matchmaking.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_false(s.tutorial)
	assert_true(s.session.recording.config.solo)
	# 최종 리뷰 I1: 혼자 하기 안내를 끝내거나 건너뛰어 튜토리얼 보상을 모르고 잃지 않게, 튜토리얼 전엔 안내 없음
	assert_null(s.guide)
	assert_false(s.guide_view.visible)
	s.exit_requested.emit("lobby")
	var back := app.current as LobbyScreen
	back.step(0.016)
	assert_true(back.guide_view.visible, "돌아온 로비에 다시 안내")


func test_lobby_guide_text_fits_all_locales() -> void:
	app = _app()
	var v := _lobby().guide_view
	var font := v.label.get_theme_font("font")
	var fs := v.label.get_theme_font_size("font_size")
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t := tr("GUIDE_LOBBY_START")
		assert_ne(t, "GUIDE_LOBBY_START", loc)
		var h := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, v.label.size.x, fs).y
		assert_true(h <= v.label.size.y, "%s 높이 %d" % [loc, h])
	TranslationServer.set_locale(prev)


## 97 §2: 첫 슬롯 전엔 적 없음, 동료는 안내가 partner에 이를 때까지 움직이지 않는다
func test_partner_waits_until_partner_step() -> void:
	var s := _tutorial()
	var st := s.session.sim.state
	for i in 40:
		s.step(0.05)
	assert_eq(st.enemies.size(), 0, "첫 슬롯 전 적 없음")
	assert_eq(st.players[1].spin_count, 0, "동료 멈춤")
	s.guide = MatchGuide.new(["slot", "place", "more", "combine", "upgrade", "counter"], true)
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_PARTNER"))
	assert_false((s.session.transport as ReplayTransport).hold_partner, "풀림")
	for i in 40:
		s.step(0.05)
	assert_gt(st.players[1].spin_count, 0, "동료가 움직인다")


## 99 §2: 배치 안내는 보관함 칸 → 내 구역 빈 칸으로 끄는 커서와 놓을 칸 테두리
func test_place_shows_drag_hint() -> void:
	var s := _tutorial()
	var v := s.guide_view
	assert_false(v.drag_cursor.visible, "슬롯 안내엔 없음")
	var sim := s.session.sim
	TestSim.give(sim, 0, "silicon")
	s.step(0.05)
	assert_eq(v.label.text, tr("GUIDE_PLACE"))
	assert_true(v.drag_cursor.visible)
	assert_true(v.drag_glow.visible)
	var p := sim.state.players[0]
	var target := Rect2(v.drag_glow.position, v.drag_glow.size)
	var hit := -1
	for t in sim.defs.map.zone_tiles[0]:
		if target.has_point(s.vt.tile_center_px(t)):
			hit = t
	assert_ne(hit, -1, "놓을 칸 = 내 구역 칸")
	assert_false(p.tiles.has(hit), "빈 칸")
	assert_false(v.bubble.get_rect().intersects(target), "말풍선에 가리지 않음")
	var a := v.drag_cursor.position
	s.step(0.3)
	assert_ne(v.drag_cursor.position, a, "커서가 움직인다")
	TestSim.put(sim, 0, "copper", hit)
	s.step(0.05)
	assert_false(v.drag_cursor.visible, "배치 뒤 숨김")
	assert_false(v.drag_glow.visible)


func test_more_text_fits_all_locales() -> void:
	var v := _tutorial().guide_view
	var font := v.label.get_theme_font("font")
	var fs := v.label.get_theme_font_size("font_size")
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t := tr("GUIDE_MORE")
		assert_ne(t, "GUIDE_MORE", loc)
		assert_true(font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, v.label.size.x, fs).y <= v.label.size.y, loc)
	TranslationServer.set_locale(prev)


func _glow_around(s: MatchScreen, c: Control) -> void:
	var v := s.guide_view
	assert_true(v.visible)
	assert_eq(v.get_index(), s.overlay_root.get_child_count() - 1, "팝업 위")
	assert_true(v.glow.get_global_rect().encloses(c.get_global_rect()), "대상 둘레 빛")
	var sb: StyleBoxFlat = v.glow.get_theme_stylebox("panel")
	assert_eq(sb.bg_color.a, 0.0, "팝업 버튼 색을 덮지 않게 채움 없음")
	assert_eq(sb.shadow_size, 0)
	assert_false(v.skip_button.visible, "최종 리뷰 I2: 팝업 버튼을 가리지 않게 건너뛰기 없음")


## 101 §2: 슬롯 고르기 팝업 위 안내
func test_pick_hint_on_slot_popup() -> void:
	var s := _tutorial()
	s.action_bar.slot_button.pressed.emit()
	for i in 60:
		s.step(0.05)
		if s.slot_overlay.visible and not s.slot_overlay.spinning and s.slot_overlay.revealed >= 3:
			break
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_PICK"))
	_glow_around(s, s.slot_overlay.reel_button(1))
	s.slot_overlay.reel_button(1).pressed.emit()
	s.step(0.05)
	assert_eq(s.guide_view.get_index(), 0, "팝업이 닫히면 제자리")
	var sb: StyleBoxFlat = s.guide_view.glow.get_theme_stylebox("panel")
	assert_gt(sb.bg_color.a, 0.0, "판 위 안내는 채움 그대로")
	s.step(0.05)
	assert_false(s.guide_view.skip_button.visible, "튜토리얼은 놓기 전엔 판 위 안내에도 건너뛰기 없음 (338 §1-2)")


## 101 §2: 조합 팝업 위 안내
func test_combine_hint_on_recipe_popup() -> void:
	var s := _tutorial()
	s.guide = MatchGuide.new(["slot", "place", "more"], true)
	var sim := s.session.sim
	var idx := -1
	for i in sim.defs.recipes.size():
		if sim.defs.recipes[i].result == "transistor":
			idx = i
	for ing in sim.defs.recipes[idx].ingredients:
		TestSim.give(sim, 0, ing)
	s.action_bar.recipe_button.pressed.emit()
	s.step(0.05)
	assert_true(s.recipe_overlay.visible)
	assert_eq(s.guide_view.label.text, tr("GUIDE_COMBINE_TAP"))
	_glow_around(s, s.recipe_overlay.combine_button(idx))


## 101 §2: 강화 팝업 위 안내
func test_upgrade_hint_on_upgrade_popup() -> void:
	var s := _tutorial()
	s.guide = MatchGuide.new(["slot", "place", "more", "combine"], true)
	s.action_bar.upgrade_button.pressed.emit()
	s.step(0.05)
	assert_true(s.upgrade_overlay.visible)
	assert_eq(s.guide_view.label.text, tr("GUIDE_UPGRADE_TAP"))
	_glow_around(s, s.upgrade_overlay.upgrade_button(0))


## 129 리뷰 I1: 강화할 칩이 없으면 칩 뽑기 버튼을 가리킨다
func test_upgrade_hint_points_at_draw_without_chips() -> void:
	var s := _tutorial()
	s.guide = MatchGuide.new(["slot", "place", "more", "combine"], true)
	var p := s.session.sim.state.players[0]
	p.chips = 0
	p.coins = 100
	s.action_bar.upgrade_button.pressed.emit()
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_DRAW_TAP"))
	_glow_around(s, s.upgrade_overlay.draw_button)


## 팝업 안내가 없는 팝업(메뉴)에선 여전히 숨김
func test_no_hint_on_menu_popup() -> void:
	var s := _tutorial()
	s.menu.open()
	s.step(0.05)
	assert_false(s.guide_view.visible)


## 101 §3: 동료가 붙잡힌 동안 아래를 가리키는 말풍선은 비어 있는 동료 구역 가운데
func test_bubble_parks_in_partner_zone_while_held() -> void:
	var s := _tutorial()
	var v := s.guide_view
	var zone := s._zone_rect(1 - s.session.local_player)
	assert_eq(v.label.text, tr("GUIDE_SLOT"))
	assert_false(v.pointing_up)
	var c := v.bubble.get_rect().get_center()
	assert_almost_eq(c.y, zone.get_center().y, 1.0, "말풍선 세로 가운데 = 동료 구역 가운데")
	assert_true(Rect2(Vector2.ZERO, MatchScreen.SCREEN).encloses(v.bubble.get_rect()), "화면 안")
	var target := s._guide_target("slot")
	assert_true(absf(v.arrow.position.x - target.get_center().x) < 1.0, "화살표는 대상 옆 그대로")
	# 풀리면 원래 자리 (대상 바로 위)
	(s.session.transport as ReplayTransport).hold_partner = false
	v.label.text = ""
	s.step(0.05)
	assert_gt(v.bubble.get_rect().get_center().y, zone.end.y, "풀린 뒤엔 대상 위 원래 자리")


## 101 §4: 동료를 풀 때 동료 말풍선 인사
func test_partner_says_hello_on_release() -> void:
	var s := _tutorial()
	var partner := 1 - s.session.local_player
	assert_false(s._bubbles[partner].visible)
	s.guide = MatchGuide.new(["slot", "place", "more", "combine", "upgrade", "counter"], true)
	s.step(0.05)
	assert_true(s._bubbles[partner].visible)
	assert_eq(s._bubbles[partner].text_label.text, tr("PARTNER_HELLO"))
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var b: Toast = s._bubbles[partner]
		b.show_line(tr("PARTNER_HELLO"))
		var l := b.text_label
		var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		assert_true(w <= b.size.x - 24, "%s 인사가 말풍선 안 (%d / %d)" % [loc, w, b.size.x])
		assert_almost_eq(b.get_rect().get_center().x, s._zone_center(partner).x, 1.0, "%s 최종 리뷰 M1: 가운데" % loc)
		assert_true(Rect2(Vector2.ZERO, MatchScreen.SCREEN).encloses(b.get_rect()), "%s 화면 안" % loc)
	TranslationServer.set_locale("ko")
	# 이모트는 다시 원래 크기 (177 §4: 그림 말풍선)
	var b0: Toast = s._bubbles[partner]
	b0.show_icon(EmotePicker.icon(0))
	assert_eq(b0.size, Toast.ICON_BOX)
	assert_almost_eq(b0.get_rect().get_center().x, s._zone_center(partner).x, 1.0)
	assert_eq(b0.text_label.get_theme_font_size("font_size"), UiTheme.fs(80))


## 101 §5: 실제로 유닛을 끄는 동안엔 끌기 손짓을 숨긴다
func test_drag_hint_hidden_while_dragging() -> void:
	var s := _tutorial()
	var v := s.guide_view
	TestSim.give(s.session.sim, 0, "silicon")
	s.step(0.05)
	assert_true(v.drag_cursor.visible)
	var from := s.bench_bar.slot_rect(0).get_center()
	s._press(from)
	s._motion(from + Vector2(0, -200))
	s.step(0.05)
	assert_true(v.visible, "말풍선은 그대로")
	assert_false(v.drag_cursor.visible, "끄는 중엔 손짓 없음")
	assert_false(v.drag_glow.visible)


func test_new_texts_fit_all_locales() -> void:
	var v := _tutorial().guide_view
	var font := v.label.get_theme_font("font")
	var fs := v.label.get_theme_font_size("font_size")
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for k in ["GUIDE_PICK", "GUIDE_COMBINE_TAP", "GUIDE_UPGRADE_TAP", "GUIDE_DRAW_TAP", "GUIDE_UPGRADE", "GUIDE_PARTNER", "PARTNER_HELLO"]:
			var t := tr(k)
			assert_ne(t, k, "%s %s 번역" % [loc, k])
			var h := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, v.label.size.x, fs).y
			assert_true(h <= v.label.size.y, "%s %s 높이 %d" % [loc, k, h])
	TranslationServer.set_locale("ko")
	assert_eq(tr("GUIDE_PARTNER"), "동료가 왔어요! 옆 구역 동료와 함께 이번 웨이브를 막아 봐요")


## 101 §4: 안내를 다 본 뒤 마지막 웨이브 중에 나가면 확인 없이 완료(보상)
func test_leave_after_guide_finishes_with_reward() -> void:
	var s := _tutorial()
	var g := app.ctx.profile.gold
	s.guide.skip_all()
	s.step(0.05)
	assert_false(s.tutorial_over)
	s.leave()
	assert_false(s.confirm.visible, "건너뛰기 확인 없음")
	assert_true(s.tutorial_over)
	assert_eq(app.ctx.profile.gold, g + 1000)


## 최종 리뷰 I1: 팝업 위 안내 중 확인 창이 열리면 안내는 확인 창을 덮지 않는다
func test_popup_hint_hides_under_confirm() -> void:
	var s := _tutorial()
	s.guide = MatchGuide.new(["slot", "place", "more", "combine"], true)
	s.action_bar.upgrade_button.pressed.emit()
	s.step(0.05)
	assert_true(s.guide_view.visible)
	s.leave()
	assert_true(s.confirm.visible)
	s.step(0.05)
	assert_false(s.guide_view.visible, "확인 창이 맨 위면 안내 숨김")
	assert_lt(s.guide_view.get_index(), s.confirm.get_index())


## 103 §2: 조합 뒤 강화 전에 조합 유닛(이름 포함)을 끌어 배치하라는 안내
func test_deploy_hint_after_combine() -> void:
	var s := _tutorial()
	var sim := s.session.sim
	s.guide = MatchGuide.new(["slot", "place", "more"], true)
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	TestSim.give(sim, 0, "silicon")
	TestSim.give(sim, 0, "transistor")
	sim.state.players[0].chips = 999
	s.step(0.05)
	var v := s.guide_view
	var name := s.vd.name_of("units", "transistor")
	assert_eq(name, "트랜지스터")
	assert_eq(v.label.text, tr("GUIDE_DEPLOY") % name)
	var i := MatchGuide.deploy_slot(sim.state.players[0])
	assert_eq(sim.state.players[0].bench[i].def.id, "transistor")
	assert_true(v.glow.get_rect().encloses(s.bench_bar.slot_rect(i)), "조합 유닛 칸 둘레 (실리콘 칸 아님)")
	assert_true(v.drag_cursor.visible, "끌기 손짓")
	assert_true(v.drag_glow.visible)
	assert_true(v.drag_cursor.position.distance_to(s.bench_bar.slot_rect(i).get_center()) < 200.0, "손짓은 조합 유닛 칸에서 시작")


func test_deploy_text_fits_all_locales() -> void:
	var s := _tutorial()
	var v := s.guide_view
	var font := v.label.get_theme_font("font")
	var fs := v.label.get_theme_font_size("font_size")
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t := tr("GUIDE_DEPLOY")
		assert_ne(t, "GUIDE_DEPLOY", loc)
		assert_string_contains(t, "%s")
		t = t % s.vd.name_of("units", "transistor")
		var h := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, v.label.size.x, fs).y
		assert_true(h <= v.label.size.y, "%s 높이 %d" % [loc, h])
	TranslationServer.set_locale("ko")


## 338 §1-2: 유닛을 놓기 전에는 말풍선 건너뛰기가 없다 (눌러도 무시). 메뉴 나가기는 그대로 확인
func test_skip_hidden_until_placed() -> void:
	var s := _tutorial()
	assert_eq(s.guide_view.label.text, tr("GUIDE_SLOT"))
	assert_false(s.guide_view.skip_button.visible, "슬롯 안내엔 건너뛰기 없음")
	s.guide_view.skip_button.pressed.emit()
	assert_false(s.confirm.visible, "숨긴 동안 눌림 무시")
	TestSim.give(s.session.sim, 0, "silicon")
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_PLACE"))
	assert_false(s.guide_view.skip_button.visible, "놓기 안내에도 없음")
	s.leave()
	assert_true(s.confirm.visible, "메뉴 나가기는 그대로")
	s.confirm.cancel_button.pressed.emit()
	TestSim.put(s.session.sim, 0, "copper", s.session.sim.defs.map.zone_tiles[0][0])
	s.step(0.05)
	s.step(2.0)  # 다음 안내(more)는 1.5초 쉼 뒤 (99 §1)
	s.step(0.05)
	assert_true(s.guide_view.visible)
	assert_true(s.guide_view.skip_button.visible, "놓은 뒤엔 보인다")


## 338 §1-3: 놓기 안내가 10초 보이면 손짓 칸에 한 번 대신 놓는다 (팝업이 떠 있는 동안은 세지 않음)
func test_assist_places_after_ten_seconds() -> void:
	var s := _tutorial()
	var sim := s.session.sim
	var p := sim.state.players[0]
	TestSim.give(sim, 0, "silicon")
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_PLACE"))
	var drop := s._drag_drop_tile()
	assert_ne(drop, -1)
	s.recipe_overlay.open()
	for i in 30:
		s.step(0.5)
	s.recipe_overlay.close()
	assert_true(p.tiles.is_empty(), "팝업이 떠 있는 동안은 세지 않음")
	for i in 19:
		s.step(0.5)
	assert_true(p.tiles.is_empty(), "10초 전엔 그대로")
	s.step(0.6)
	for i in 10:
		s.step(0.05)  # 입력 지연 뒤 반영
	assert_true(p.tiles.has(drop), "손짓 칸에 놓였다")
	assert_eq(s.toast.text_label.text, tr("GUIDE_ASSIST_PLACE"))
	assert_true(s.guide.is_done("place"))
	assert_eq(s._assisted, ["place"] as Array[String], "한 번만")


## 338 §1-3: 혼자 하기 판 안내(89)에는 대신 놓기가 없다
func test_no_assist_in_normal_guide() -> void:
	var s := _tutorial()
	s.tutorial = false
	s.step(0.05)
	for i in 30:
		s._track_assist("place", 0.5)
	assert_true(s._assisted.is_empty())


## 토스트는 긴 글을 줄 바꿈한다 — 세 언어 번역만 본다
func test_assist_text_translated() -> void:
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		assert_ne(tr("GUIDE_ASSIST_PLACE"), "GUIDE_ASSIST_PLACE", loc)
	TranslationServer.set_locale("ko")
