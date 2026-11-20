extends GutTest
## 구현사항 89 §3·§5: 첫 판 안내 그리기 (GuideView + MatchScreen)

const PATH := "user://test_guide_profile.json"
const E := 1788220800

var app: App


func after_each() -> void:
	TranslationServer.set_locale("ko")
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


## 로비에서 혼자 하기 → 판 화면
func _solo(steps: Array = [], done := false) -> MatchScreen:
	app = _app()
	app.ctx.profile.settings["guide_steps"] = steps
	app.ctx.profile.settings["guide_done"] = done
	app.ctx.profile.tutorial_rewarded = true  # 튜토리얼 판 대신 로비 (93)
	(app.current as TitleScreen).tap()
	(app.current as LobbyScreen).battle_tab.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	s.step(0.05)
	return s


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


func _screen_rect(c: Control) -> Rect2:
	return c.get_global_rect()


func test_first_match_shows_slot_guide() -> void:
	var s := _solo()
	var v := s.guide_view
	assert_eq(v.get_parent(), s.overlay_root)
	assert_eq(v.get_index(), 0, "팝업이 위에 덮게 첫 자식")
	assert_true(v.visible)
	assert_eq(v.label.text, tr("GUIDE_SLOT"))
	var screen := Rect2(Vector2.ZERO, MatchScreen.SCREEN)
	assert_true(screen.encloses(_screen_rect(v.bubble)), "말풍선이 화면 안")
	assert_true(_screen_rect(v.glow).encloses(_screen_rect(s.action_bar.slot_button)), "빛 테두리가 슬롯 버튼 둘레")
	assert_true(v.bubble.position.y + v.bubble.size.y <= _screen_rect(s.action_bar.slot_button).position.y, "말풍선이 대상 위")
	assert_false(v.pointing_up)
	assert_eq(v.mouse_filter, Control.MOUSE_FILTER_IGNORE, "판 조작을 막지 않는다")


func test_moves_to_place_and_saves() -> void:
	var s := _solo()
	TestSim.give(s.session.sim, 0, "silicon")
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_PLACE"))
	var i := s.session.sim.state.players[0].bench.find_custom(func(u: UnitState) -> bool: return u != null)
	assert_true(_screen_rect(s.guide_view.glow).encloses(s.bench_bar.slot_rect(i)), "유닛이 든 보관함 칸 둘레")
	assert_eq(_saved().settings["guide_steps"], ["slot"], "끝난 단계는 저장")
	assert_false(_saved().settings["guide_done"])


func test_hidden_while_popup_open() -> void:
	var s := _solo()
	s.menu.open()
	s.step(0.05)
	assert_false(s.guide_view.visible)
	s.menu.close()
	s.step(0.05)
	assert_true(s.guide_view.visible)


func test_skip_hides_and_saves_done() -> void:
	var s := _solo()
	s.guide_view.skip_button.pressed.emit()
	assert_false(s.guide_view.visible)
	s.step(0.05)
	assert_false(s.guide_view.visible)
	assert_true(_saved().settings["guide_done"])
	assert_eq(_saved().settings["guide_steps"].size(), MatchGuide.STEPS.size())


func test_no_guide_when_done() -> void:
	var s := _solo([], true)
	assert_null(s.guide)
	assert_false(s.guide_view.visible)


func test_counter_bubble_below_target() -> void:
	var s := _solo(["slot", "place", "combine", "upgrade"])
	var st := s.session.sim.state
	st.counter_limit = 10
	for i in 2:
		TestSim.add_enemy(s.session.sim, "basic", 0, i * 100)
	s.step(0.001)
	var v := s.guide_view
	assert_eq(v.label.text, tr("GUIDE_COUNTER"))
	assert_true(v.pointing_up)
	var target := _screen_rect(s.hud.counter_chip)
	assert_true(v.bubble.position.y >= target.end.y, "말풍선이 대상 아래")
	assert_true(_screen_rect(v.glow).encloses(target))


func test_texts_fit_bubble_all_locales() -> void:
	var s := _solo()
	var v := s.guide_view
	var font := v.label.get_theme_font("font")
	var fs := v.label.get_theme_font_size("font_size")
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for k in ["GUIDE_SLOT", "GUIDE_PLACE", "GUIDE_COMBINE", "GUIDE_UPGRADE", "GUIDE_COUNTER"]:
			var t := tr(k)
			assert_ne(t, k, "%s %s 번역" % [loc, k])
			var h := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, v.label.size.x, fs).y
			assert_true(h <= v.label.size.y, "%s %s 높이 %d" % [loc, k, h])
		assert_ne(tr("GUIDE_SKIP"), "GUIDE_SKIP")
		var sw := font.get_string_size(tr("GUIDE_SKIP"), HORIZONTAL_ALIGNMENT_LEFT, -1, v.skip_button.get_theme_font_size("font_size")).x
		assert_true(sw <= v.skip_button.size.x - 16, "%s 건너뛰기 글자" % loc)


func test_fake_or_standalone_has_no_guide() -> void:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	add_child_autofree(s)
	s.step(0.05)
	assert_null(s.guide)
	assert_false(s.guide_view.visible)


## 최종 리뷰 I1: 건너뛰기가 보관함 칸·판 칸 위에 있으면 유닛을 누르다 안내가 영영 꺼진다
func test_skip_never_over_bench_or_tiles() -> void:
	var s := _solo()
	var v := s.guide_view
	var blocked: Array[Rect2] = []
	for i in s.defs.rules.bench_size:
		blocked.append(s.bench_bar.slot_rect(i))
	# 혼자 하기 판 칸 + 협동 8자 판 칸 (안내 자리는 판과 무관하게 같다)
	var coop := TestSim.make(3, false)
	for m in [[s.session.sim.defs.map, s.vt], [coop.defs.map, ViewTransform.for_player(coop.defs.map, 0)]]:
		for z in m[0].zone_tiles:
			for t in z:
				blocked.append(Rect2(m[1].tile_center_px(t) - Vector2(ViewTransform.TILE_W, ViewTransform.TILE_H) / 2, Vector2(ViewTransform.TILE_W, ViewTransform.TILE_H)))
	# 보관함을 채워 두고 (배치 안내 대상 칸 0~4) 모든 단계 대상을 돌린다
	for id in ["slot", "place", "combine", "upgrade", "counter"]:
		var n := 1 if id != "place" else s.defs.rules.bench_size
		for k in n:
			var st := s.session.sim.state
			for j in st.players[0].bench.size():
				st.players[0].bench[j] = null
			if id == "place":
				TestSim.give(s.session.sim, 0, "silicon", k)
			var target := s._guide_target(id)
			v.show_step(tr("GUIDE_" + id.to_upper()), target, s.guide_bottom_limit(target))
			var skip := v.skip_button.get_global_rect()
			assert_true(Rect2(Vector2.ZERO, MatchScreen.SCREEN).encloses(v.bubble.get_global_rect()), "%s 말풍선 화면 안" % id)
			for r in blocked:
				assert_false(skip.intersects(r), "%s %d: 건너뛰기 %s ↔ %s" % [id, k, skip, r])
			assert_false(v.bubble.get_global_rect().intersects(target), "%s 말풍선이 대상을 가리지 않음" % id)


# ── 혼자 하기 도우미 (구현사항 333) ──────────────────────────

## tips_seen: 팁(344 §4)은 기본으로 다 본 것으로 — 도우미만 본다
func _coach(coach_done := false, tips_seen: Array = ["upgrade", "counter"]) -> MatchScreen:
	app = _app()
	app.ctx.profile.settings["guide_done"] = true
	app.ctx.profile.settings["coach_done"] = coach_done
	app.ctx.profile.settings["tips_seen"] = tips_seen
	app.ctx.profile.tutorial_rewarded = true
	(app.current as TitleScreen).tap()
	(app.current as LobbyScreen).battle_tab.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	s.step(0.05)
	return s


func test_coach_after_guide_in_solo() -> void:
	var s := _coach()
	assert_null(s.guide)
	assert_not_null(s.coach)
	assert_false(s.guide_view.visible, "처음 2초는 기다림")
	for i in 45:
		s.step(0.05)
	assert_true(s.guide_view.visible)
	assert_eq(s.guide_view.label.text, tr("GUIDE_SLOT"))
	assert_true(_screen_rect(s.guide_view.glow).encloses(_screen_rect(s.action_bar.slot_button)))


func test_coach_place_drags_to_tile() -> void:
	var s := _coach()
	TestSim.give(s.session.sim, 0, "silicon")
	for i in 45:
		s.step(0.05)
	var v := s.guide_view
	assert_eq(v.label.text, tr("COACH_PLACE"))
	assert_true(v.drag_glow.visible, "놓을 칸 빛")
	var to: int = SoloCoach.hint(s.session.sim.state, s.session.sim.defs, 0).get("to", -1)
	assert_true(v.drag_glow.get_global_rect().has_point(s._tile_rect(to).get_center()), "길 옆 칸")
	assert_false(v.bubble.get_global_rect().intersects(v.drag_glow.get_global_rect()), "말풍선이 놓을 칸을 가리지 않음")


func test_coach_hidden_while_popup_open() -> void:
	var s := _coach()
	for i in 45:
		s.step(0.05)
	assert_true(s.guide_view.visible)
	s.action_bar.slot_button.pressed.emit()
	s.step(0.05)
	assert_false(s.guide_view.visible)


func test_coach_ends_at_wave_5_and_saves() -> void:
	var s := _coach()
	s.session.sim.state.wave.number = SoloCoach.DONE_WAVE
	s.step(0.05)
	assert_null(s.coach)
	assert_false(s.guide_view.visible)
	assert_true(_saved().settings["coach_done"])


func test_coach_skip_saves_done() -> void:
	var s := _coach()
	for i in 45:
		s.step(0.05)
	s.guide_view.skip_pressed.emit()
	assert_null(s.coach)
	assert_false(s.guide_view.visible)
	assert_true(_saved().settings["coach_done"])


func test_no_coach_when_done() -> void:
	var s := _coach(true)
	assert_null(s.coach)


# ── 336 §3·§4: 도우미 기록, 빈손 패배 ──────────────────────────

func _telemetry_on() -> void:
	var sm := ServerMeta.new("ws://127.0.0.1:1", AccountStore.new())
	sm.connection_factory = func() -> ServerConnection: return FakeServerConnection.new()
	app.ctx.telemetry.server = sm


func _coach_events() -> Array:
	return app.ctx.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "coach") \
		.map(func(e: Dictionary) -> String: return "%s %d" % [e["k"], e["v"]])


## 적이 나올 때까지 진행한 뒤 카운터 한도 0으로 끝낸다 (패배)
func _lose(s: MatchScreen) -> void:
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.enemies.size() > 0:
			break
	s.session.sim.state.counter_limit = 0
	for i in 3:
		s.step(0.05)
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE, "판이 끝났다")


func test_coach_event_once_per_hint_then_skip() -> void:
	var s := _coach()
	_telemetry_on()
	for i in 45:
		s.step(0.05)
	assert_eq(_coach_events(), ["slot 1"], "처음 보일 때 한 번")
	for i in 20:
		s.step(0.05)
	assert_eq(_coach_events(), ["slot 1"], "같은 안내는 다시 적지 않는다")
	s.guide_view.skip_pressed.emit()
	assert_eq(_coach_events(), ["slot 1", "skip 1"])
	assert_true("coach" in Telemetry.NAMES)


func test_coach_event_done_at_wave_5() -> void:
	var s := _coach()
	_telemetry_on()
	s.session.sim.state.wave.number = SoloCoach.DONE_WAVE
	s.step(0.05)
	assert_eq(_coach_events(), ["done 5"])


func test_empty_handed_loss_rearms_coach_and_shows_line() -> void:
	var s := _coach(true)
	assert_null(s.coach)
	_lose(s)
	assert_true(s.lost_empty_handed())
	assert_eq(s.result_overlay.reason_label.text, tr("RESULT_NO_UNITS"))
	assert_false(_saved().settings["coach_done"], "건너뛴 도우미를 다음 판에 다시")


func test_loss_with_units_keeps_reason_and_coach_done() -> void:
	var s := _coach(true)
	TestSim.give(s.session.sim, 0, "silicon")
	_lose(s)
	assert_false(s.lost_empty_handed(), "보관함에 유닛이 있었다")
	assert_eq(s.result_overlay.reason_label.text, tr("REASON_COUNTER"))
	assert_true(app.ctx.profile.settings["coach_done"], "그대로")


# ── 혼자 판 팁 (구현사항 344 §4) ──────────────────────────────

## 도우미가 끝난 혼자 판, 팁은 아직 안 봄
func _tips() -> MatchScreen:
	return _coach(true, [])


## 강화 팁: 4웨이브·칩 뽑기 코인 → 강화 버튼 빛 + 말풍선, 기기 값·기록 한 번
func test_upgrade_tip_points_at_upgrade_button_once() -> void:
	var s := _tips()
	_telemetry_on()
	assert_not_null(s.tips)
	assert_false(s.guide_view.visible, "3웨이브 전엔 없음")
	s.session.sim.state.wave.number = 4
	s.step(0.05)
	var v := s.guide_view
	assert_true(v.visible)
	assert_eq(v.label.text, tr("TIP_UPGRADE"))
	assert_true(_screen_rect(v.glow).encloses(_screen_rect(s.action_bar.upgrade_button)))
	assert_false(v.skip_button.visible, "팁엔 건너뛰기 없음")
	assert_false(v.bubble.get_global_rect().intersects(_screen_rect(s.action_bar.upgrade_button)), "버튼을 가리지 않음")
	assert_eq(_saved().settings["tips_seen"], ["upgrade"])
	assert_eq(_coach_events(), ["tip_upgrade 4"])
	for i in 130:
		s.step(0.05)
	assert_false(v.visible, "6초 뒤 닫힘")
	assert_eq(_coach_events(), ["tip_upgrade 4"], "한 번만")


## 강화 버튼을 누르면 팁은 닫히고 창 안 안내 (칩이 없으면 칩 뽑기부터, 강화하면 끝)
func test_upgrade_tip_then_popup_hints() -> void:
	var s := _tips()
	var p := s.session.sim.state.players[0]
	p.chips = 0
	s.session.sim.state.wave.number = 4
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("TIP_UPGRADE"))
	s.action_bar.upgrade_button.pressed.emit()
	s.step(0.05)
	assert_true(s.upgrade_overlay.visible)
	assert_eq(s.tips.current, "", "누르면 닫힘")
	assert_true(s.guide_view.visible)
	assert_eq(s.guide_view.label.text, tr("GUIDE_DRAW_TAP"))
	assert_eq(s.guide_view.get_index(), s.overlay_root.get_child_count() - 1, "팝업 위")
	p.chips = 999
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_UPGRADE_TAP"))
	p.grade_levels[0] = 1
	s.step(0.05)
	assert_false(s.guide_view.visible, "강화했으면 끝")
	s.upgrade_overlay.close()
	s.step(0.05)
	assert_false(s.guide_view.visible, "팁은 다시 없음")


## 카운터 팁: 적이 한도의 60% → 위 카운터 알약
func test_counter_tip_points_at_counter() -> void:
	var s := _coach(true, ["upgrade"])
	var st := s.session.sim.state
	st.counter_limit = 10
	for i in 6:
		TestSim.add_enemy(s.session.sim, "basic", 0, i * 50)
	s.step(0.05)
	var v := s.guide_view
	assert_eq(v.label.text, tr("TIP_COUNTER"))
	assert_true(_screen_rect(v.glow).encloses(_screen_rect(s.hud.counter_chip)))
	assert_true(v.pointing_up)
	assert_true(Rect2(Vector2.ZERO, MatchScreen.SCREEN).encloses(v.bubble.get_rect()), "화면 안")


## 다른 창이 떠 있으면 기다렸다 보인다
func test_tip_waits_for_popup() -> void:
	var s := _tips()
	s.session.sim.state.wave.number = 4
	s.menu.open()
	s.step(0.05)
	assert_false(s.guide_view.visible)
	assert_false(_saved().settings["tips_seen"].has("upgrade"), "아직 안 봄")
	s.menu.close()
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("TIP_UPGRADE"))


## 도우미 말풍선(기다리는 중 포함)이 있으면 도우미가 먼저
func test_coach_before_tip() -> void:
	var s := _coach(false, [])
	s.session.sim.state.wave.number = 4
	s.step(0.05)
	assert_false(s.guide_view.visible, "도우미가 기다리는 동안 팁도 기다림")
	for i in 45:
		s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("GUIDE_SLOT"), "도우미 슬롯 안내")
	assert_eq(s.tips.current, "")
	# 도우미 안내가 사라지면 (유닛을 놓음) 팁
	for t in [0, 1, 2, 3]:
		TestSim.put(s.session.sim, 0, "copper", s.session.sim.defs.map.zone_tiles[0][t])
	s.session.sim.state.players[0].coins = 999
	s.step(0.05)
	assert_eq(s.guide_view.label.text, tr("TIP_UPGRADE"))


func test_no_tips_when_seen() -> void:
	assert_null(_coach(true).tips, "다 봄")


func test_tips_alongside_coach() -> void:
	var s := _coach(false, [])
	assert_not_null(s.coach)
	assert_not_null(s.tips, "도우미와 따로")
