extends GutTest
## 구현사항 09 §8 오버레이. 프레임 대신 step()을 직접 부른다.

var screen: MatchScreen


func before_each() -> void:
	screen = _make(TestSim.config(11, true), 0)


func _make(cfg: MatchConfig, local_player: int) -> MatchScreen:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	s.start(cfg, local_player)
	add_child_autofree(s)
	return s


func _state() -> MatchState:
	return screen.session.sim.state


func _steps(n: int, dt: float = 0.05) -> void:
	for i in n:
		screen.step(dt)


func _give(zone: int, def_id: String, bench_idx: int) -> UnitState:
	var u := _state().new_unit(screen.defs.unit_by_id[def_id], zone)
	_state().players[zone].bench[bench_idx] = u
	return u


func test_slot_flow() -> void:
	screen.action_bar.slot_button.pressed.emit()
	assert_true(screen.slot_overlay.visible)
	assert_true(screen.slot_overlay.spinning)
	_steps(1)
	assert_eq(_state().players[0].pending_slot.size(), 3)
	_steps(10)
	assert_false(screen.slot_overlay.spinning)
	assert_eq(screen.slot_overlay.revealed, 3)
	var want: String = _state().players[0].pending_slot[1]
	screen.slot_overlay.reel_button(1).pressed.emit()
	assert_false(screen.slot_overlay.visible)
	_steps(1)
	assert_eq(_state().players[0].bench[0].def.id, want)


func test_slot_reopen_pending() -> void:
	screen.action_bar.slot_button.pressed.emit()
	screen.slot_overlay.close_button.pressed.emit()
	assert_false(screen.slot_overlay.visible)
	_steps(1)
	assert_eq(screen.action_bar.slot_state, HudModel.SLOT_PENDING)
	screen.action_bar.slot_button.pressed.emit()
	assert_true(screen.slot_overlay.visible)
	assert_eq(screen.slot_overlay.revealed, 3, "이미 나온 결과는 바로 보인다")


func test_recipe_overlay_combines() -> void:
	_give(0, "silicon", 0)
	_give(0, "germanium", 1)
	_give(0, "silicon_wafer", 2)
	screen.action_bar.recipe_button.pressed.emit()
	assert_true(screen.recipe_overlay.visible)
	screen.recipe_overlay.select_grade(2)
	screen.step(0.0)
	var idx := -1
	for r in screen.defs.recipes:
		if r.result == "transistor":
			idx = r.index
	var b := screen.recipe_overlay.combine_button(idx)
	assert_false(b.disabled)
	b.pressed.emit()
	_steps(1)
	var ids := []
	for u in _state().players[0].bench:
		if u != null:
			ids.append(u.def.id)
	assert_eq(ids, ["transistor"])


func test_recipe_button_disabled_without_materials() -> void:
	screen.action_bar.recipe_button.pressed.emit()
	screen.step(0.0)
	assert_true(screen.recipe_overlay.combine_button(0).disabled)


func test_upgrade_overlay_upgrades() -> void:
	_state().players[0].chips = 100
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	var b := screen.upgrade_overlay.upgrade_button(0)
	assert_false(b.disabled)
	b.pressed.emit()
	_steps(1)
	assert_eq(_state().players[0].grade_levels[0], 1)
	assert_eq(_state().players[0].chips, 92)


## 232 §2·§3 (193 §4를 바꿈): 칩 알약, 등급 카드 5개, 카드 안 얼굴 칸·버튼·점·효과 글자, 찬 점 = 금색
func test_upgrade_overlay_rows_and_pips() -> void:
	_state().players[0].chips = 100
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	var o := screen.upgrade_overlay
	var mx := screen.defs.rules.grade_upgrade_max
	assert_eq(o.chip_icon.texture, UiKit.icon("chip"))
	assert_eq(o.chip_icon.get_parent(), o.chips_pill, "칩 그림은 알약 안")
	assert_lte(o.chip_icon.position.x + o.chip_icon.size.x, o.chips_label.position.x, "그림 옆 글자")
	assert_eq(o.row_plates.size(), 5)
	for g in 5:
		var card: Panel = o.row_plates[g]
		var inner := Rect2(Vector2.ZERO, card.size)
		assert_true(Rect2(Vector2.ZERO, o.panel.size).encloses(Rect2(card.position, card.size)), "카드 창 안")
		var b := o.upgrade_button(g)
		assert_eq(b.get_parent(), card)
		assert_true(inner.encloses(Rect2(b.position, b.size)), "버튼이 카드 안")
		assert_true(inner.encloses(Rect2(o.face_wells[g].position, o.face_wells[g].size)), "얼굴 칸이 카드 안")
		assert_true(inner.encloses(Rect2(o.effect_labels[g].position, o.effect_labels[g].size)), "효과 글자가 카드 안")
		assert_true(inner.encloses(Rect2(o.max_stamps[g].position, o.max_stamps[g].size)), "도장이 카드 안")
		assert_lte(o.effect_labels[g].position.x + o.effect_labels[g].size.x, b.position.x, "효과 글자가 버튼 앞에서 끝남")
		assert_eq(o.level_pips[g].size(), mx)
		for pip: Panel in o.level_pips[g]:
			assert_true(inner.encloses(Rect2(pip.position, pip.size)), "점이 카드 안")
			assert_lte(pip.position.x + pip.size.x, b.position.x, "점이 버튼 앞")
		var sb := card.get_theme_stylebox(&"panel") as StyleBoxFlat
		assert_eq(sb.bg_color, ViewPalette.grade_color(g).darkened(UpgradeOverlay.CARD_DARK), "등급 색 짙은 판")
	o.upgrade_button(0).pressed.emit()
	_steps(1)
	o.refresh(_state(), screen.defs, 0)
	assert_eq(o.pip_color(0, 0), UpgradeOverlay.PIP_ON, "찬 점은 금색")
	assert_eq(o.pip_color(0, 1), UpgradeOverlay.PIP_OFF, "빈 점")
	assert_eq(o.pip_color(1, 0), UpgradeOverlay.PIP_OFF)
	assert_gt(UpgradeOverlay.PIP_ON.v, 0.9, "찬 점은 밝다")
	assert_lt(UpgradeOverlay.PIP_OFF.v, 0.2, "빈 점은 짙다")


## 193 §4 최종 리뷰 I-2 (232 §4): 판 도중 매 프레임 refresh — 상태가 같으면 점·효과 글자를 다시 칠하지 않는다
func test_upgrade_pips_not_restyled_when_unchanged() -> void:
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	var o := screen.upgrade_overlay
	var sb := (o.level_pips[0][0] as Panel).get_theme_stylebox(&"panel") as StyleBoxFlat
	watch_signals(sb)
	o.effect_labels[0].text = "x"
	o.refresh(_state(), screen.defs, 0)
	o.refresh(_state(), screen.defs, 0)
	assert_signal_not_emitted(sb, "changed", "같은 단계면 다시 칠하지 않음")
	assert_eq(o.effect_labels[0].text, "x", "같은 상태면 글자도 그대로")
	_state().players[0].grade_levels[0] = 2
	o.refresh(_state(), screen.defs, 0)
	for i in o.level_pips[0].size():
		assert_eq(o.pip_color(0, i), UpgradeOverlay.PIP_ON if i < 2 else UpgradeOverlay.PIP_OFF, "점 %d" % i)


## 232 §3: 효과 글자 "데미지 +a% → +b%", 최대면 "데미지 +a%"
func test_upgrade_effect_text() -> void:
	var o := screen.upgrade_overlay
	var r := screen.defs.rules
	var p := _state().players[0]
	p.grade_levels[0] = 0
	p.grade_levels[1] = 2
	p.grade_levels[3] = r.grade_upgrade_max
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	assert_eq(r.grade_upgrade_bp, 1000, "단계당 +10%")
	assert_eq(o.effect_labels[0].text, tr("UPGRADE_EFFECT").format({"a": "0", "b": "10"}))
	assert_eq(o.effect_labels[1].text, tr("UPGRADE_EFFECT").format({"a": "20", "b": "30"}))
	assert_eq(o.effect_labels[3].text, tr("UPGRADE_EFFECT_MAX").format({"a": "50"}))
	assert_eq(UpgradeOverlay.effect_pct(3, 250), "7.5", "100의 배수가 아니면 소수 한 자리")


## 232 §3-2·§3-3: 최대 등급은 버튼 대신 금색 MAX 도장
func test_upgrade_maxed_shows_stamp() -> void:
	var o := screen.upgrade_overlay
	_state().players[0].chips = 1000
	_state().players[0].grade_levels[3] = screen.defs.rules.grade_upgrade_max
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	assert_eq(o.button_state(3), UpgradeOverlay.BTN_MAX)
	assert_false(o.upgrade_button(3).visible, "버튼 숨김")
	assert_true(o.upgrade_button(3).disabled)
	assert_true(o.max_stamps[3].visible, "도장")
	var stamp_label: Label = o.max_stamps[3].get_child(o.max_stamps[3].get_child_count() - 1)
	assert_eq(stamp_label.text, tr("UPGRADE_MAX_STAMP"))
	assert_eq((o.max_stamps[3].get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color, UpgradeOverlay.STAMP, "금색")
	for g in [0, 1, 2, 4]:
		assert_false(o.max_stamps[g].visible)
		assert_true(o.upgrade_button(g).visible)


## 232 §3-2: 칩 부족 = 꺼짐 + 빨간 값, 넉넉하면 노란 젤리 + 흰 값
func test_upgrade_short_shows_red_cost() -> void:
	var o := screen.upgrade_overlay
	var costs: Array = screen.defs.rules.grade_upgrade_chip_costs
	_state().players[0].chips = costs[0][0]
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	var ok := o.upgrade_button(0) as UiButton
	assert_eq(o.button_state(0), UpgradeOverlay.BTN_OK)
	assert_false(ok.disabled)
	assert_eq(ok.text, str(costs[0][0]), "값은 숫자만 (아이콘이 칩)")
	assert_eq(UiTheme.kit_name(ok.get_theme_stylebox(&"normal")), "btn_yellow", "노란 젤리")
	assert_eq(ok.layout_parts()["text_color"], UiTheme.TEXT)
	var short := o.upgrade_button(4) as UiButton
	assert_eq(o.button_state(4), UpgradeOverlay.BTN_SHORT)
	assert_true(short.disabled)
	assert_eq(short.text, str(costs[4][0]))
	assert_eq(short.layout_parts()["text_color"], UpgradeOverlay.SHORT_COST, "빨간 값")
	# 칩이 생기면 켜지고 빨강이 풀린다
	_state().players[0].chips = 1000
	o.refresh(_state(), screen.defs, 0)
	assert_false(short.disabled)
	assert_eq(short.layout_parts()["text_color"], UiTheme.TEXT)


## 232 §3-1: 등급마다 units.json 첫 유닛 얼굴
func test_upgrade_faces() -> void:
	var o := screen.upgrade_overlay
	for g in 5:
		var first := ""
		for d in screen.defs.units:
			if d.grade == g:
				first = d.id
				break
		assert_eq(o.face_ids[g], first, "등급 %d" % g)
		assert_eq(o.faces[g].texture, screen.vd.unit_texture(first))
		assert_not_null(o.faces[g].texture)
	assert_eq(o.face_ids[0], "silicon")
	assert_eq(o.face_ids[4], "gaming_pc")


## 153 §1: 첫 탭에 상단 띠, 띠의 판매 버튼 한 번으로 판다
func test_unit_info_sell() -> void:
	_give(0, "silicon", 0)
	var tile: int = screen.defs.map.zone_tiles[0][4]
	screen.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, tile))
	_steps(1)
	var coins := _state().players[0].coins
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_true(screen.info_bar.visible, "첫 탭 = 선택 + 띠")
	assert_true(screen.info_bar.sell_button.visible)
	screen.info_bar.sell_button.pressed.emit()
	assert_false(screen.info_bar.visible)
	assert_eq(screen.selected["kind"], "none")
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile))
	assert_eq(_state().players[0].coins, coins + 8)


func test_bench_unit_info() -> void:
	_give(0, "cpu", 3)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(3))
	assert_true(screen.info_bar.visible)
	assert_eq(screen.info_bar.name_label.text, screen.vd.name_of("units", "cpu"))
	assert_eq(screen.info_bar.location, Cmd.bench_location(3))
	screen.info_bar.sell_button.pressed.emit()
	_steps(1)
	assert_null(_state().players[0].bench[3], "보관함 유닛도 띠에서 판다")


func test_partner_unit_info_has_no_sell() -> void:
	screen = _make(TestSim.config(11, false), 0)
	var tile: int = screen.defs.map.zone_tiles[1][0]
	var u := _state().new_unit(screen.defs.unit_by_id["silicon"], 1)
	u.tile = tile
	_state().players[1].tiles[tile] = u
	screen.step(0.0)
	assert_false(screen.action_bar.zone_button.visible, "협동은 내 구역만")
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_true(screen.info_bar.visible)
	assert_false(screen.info_bar.sell_button.visible)


func test_speed_toast_and_boss_banner() -> void:
	screen.hud.speed_button.pressed.emit()
	_steps(1)
	assert_true(screen.toast.visible)
	assert_eq(screen.toast.text_label.text, tr("SPEED_SELF").format({"n": 2}))
	_steps(60)
	assert_false(screen.toast.visible, "2초 뒤 사라진다")
	screen._on_event({"type": SimConst.Ev.WAVE_STARTED, "wave": 10, "boss": true})
	assert_true(screen.banner.visible)


## 167 §4: 첫 웨이브에 "반짝 팹 방어 시작!" 띠 (튜토리얼은 안내가 있어 뺀다)
func test_fab_start_banner_on_first_wave() -> void:
	assert_false(screen.start_banner.visible)
	screen._on_event({"type": SimConst.Ev.WAVE_STARTED, "wave": 2, "boss": false})
	assert_false(screen.start_banner.visible, "둘째 웨이브는 안 뜸")
	screen._on_event({"type": SimConst.Ev.WAVE_STARTED, "wave": 1, "boss": false})
	assert_true(screen.start_banner.visible)
	assert_eq(screen.start_banner.text_label.text, tr("FAB_DEFEND_START"))
	assert_false(screen.banner.visible, "보스 띠와 따로")
	assert_eq(screen.start_banner.size, screen.banner.size, "보스 띠와 같은 자리·크기")
	assert_eq(screen.start_banner.position, screen.banner.position)
	_steps(60)
	assert_false(screen.start_banner.visible, "2초 뒤 사라진다")
	screen.tutorial = true
	screen._on_event({"type": SimConst.Ev.WAVE_STARTED, "wave": 1, "boss": false})
	assert_false(screen.start_banner.visible, "튜토리얼 판은 안 뜸")


func test_partner_speed_toast() -> void:
	screen._on_event({"type": SimConst.Ev.SPEED_CHANGED, "player": 1, "speed": 4})
	assert_eq(screen.toast.text_label.text, tr("SPEED_PARTNER").format({"n": 4}))


func test_emote_bubble() -> void:
	screen.action_bar.emote_button.pressed.emit()
	assert_true(screen.emote_picker.visible)
	screen.emote_picker.emote_button(0).pressed.emit()
	assert_false(screen.emote_picker.visible)
	_steps(1)
	assert_eq(screen.last_bubble_text, EmotePicker.EMOTES[0])


func test_result_overlay_on_outcome() -> void:
	_steps(1)
	TestSim.give(screen.session.sim, 0, "silicon")  # 빈손 패배면 까닭 대신 할 일이 보인다 (336 §4)
	_state().counter_limit = 0
	_steps(1)
	assert_true(screen.result_overlay.visible)
	assert_eq(screen.result_overlay.reason_label.text, tr("REASON_COUNTER"))
	screen.result_overlay.retry_button.pressed.emit()
	assert_false(screen.result_overlay.visible)
	assert_eq(_state().tick, 0)
	assert_eq(screen.enemy_layer.count(), 0)


func test_retry_from_coop_player1_is_playable_solo() -> void:
	screen = _make(TestSim.config(11, false), 1)
	_steps(1)
	_state().counter_limit = 0
	_steps(1)
	screen.result_overlay.retry_button.pressed.emit()
	assert_eq(screen.session.local_player, 0, "다시 하기 = 혼자 하기 (로컬 0)")
	assert_eq(HudModel.controlled_zones(_state(), screen.session.local_player), [0], "혼자 하기 맵 구역 하나")


# ---- 인게임 메뉴 (구현사항 19) ----

func test_menu_button_opens_menu() -> void:
	screen.hud.menu_button.pressed.emit()
	assert_true(screen.menu.visible)
	var t := _state().tick
	_steps(3)
	assert_gt(_state().tick, t, "메뉴가 열려 있어도 게임은 진행된다")


func test_standalone_menu_hides_settings() -> void:
	screen.hud.menu_button.pressed.emit()
	assert_false(screen.menu.sfx_row.visible, "단독 실행은 프로필이 없다")
	assert_false(screen.menu.bgm_row.visible)
	assert_false(screen.menu.vibration_button.visible)
	_steps(2)
	screen.menu.leave_button.pressed.emit()
	assert_true(screen.confirm.visible)
	assert_eq(screen.confirm.message_label.text, tr("LEAVE_CONFIRM_SOLO"))
	var old_session := screen.session
	screen.confirm.ok_button.pressed.emit()
	assert_false(screen.menu.visible)
	assert_false(screen.confirm.visible)
	assert_false(screen.result_overlay.visible, "결과 화면 없이")
	assert_ne(screen.session, old_session, "단독 실행은 새 혼자 하기")
	assert_false(screen.forfeited)
	var t := _state().tick
	_steps(2)
	assert_gt(_state().tick, t)


func test_leave_cancel_keeps_playing() -> void:
	screen.hud.menu_button.pressed.emit()
	screen.menu.leave_button.pressed.emit()
	screen.confirm.cancel_button.pressed.emit()
	assert_false(screen.confirm.visible)
	assert_false(screen.forfeited)
	var t := _state().tick
	_steps(2)
	assert_gt(_state().tick, t)


## 57 §3: 빠른 처치 글자(⚡ 아이콘 + TIME_SEC)가 모든 언어에서 칩 글자 칸 안에 들어간다
func test_fast_label_fits_all_locales() -> void:
	var l := screen.hud.fast_label
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		l.text = tr("TIME_SEC").format({"n": 120})
		UiKit.fit(l, Hud.FAST_FONT)  # refresh가 하는 대로 (105 §2)
		assert_lte(l.get_minimum_size().x, l.size.x, "%s: %s" % [loc, l.text])
		assert_gte(l.get_theme_font_size("font_size"), UiButton.MIN_FONT)
	TranslationServer.set_locale(prev)


## 224 §7-1: 서버 답 전에는 기기 추정 숫자 + 작은 로딩, 보류·실패는 글자 한 줄
func test_result_reward_pending_and_failed() -> void:
	var o := ResultOverlay.new()
	add_child_autofree(o)
	var m := ResultRewardModel.new({"gold": 28, "xp": 2, "bonus_xp": 0, "cards": 3, "first_win": false, "items": []})
	m.pending = true
	o.show_reward(m)
	assert_false(o.reward_label.visible, "추정 숫자를 바로 보인다")
	assert_eq(o.reward_gold_label.text, tr("REWARD_GOLD").format({"n": 28}))
	assert_true(o.reward_spinner.visible, "확정 전 작은 로딩")
	assert_eq(o.reward_cards_label.text, tr("REWARD_CARDS").format({"n": 3}), "추정 카드 장수")
	assert_true(o.open_items_button.visible and o.open_items_button.disabled, "확정 전 열기 잠김")
	assert_true(o.double_button.disabled, "응답 전 2배 막힘")
	assert_false(o.lobby_button.disabled)
	assert_false(o.retry_button.disabled)
	m.pending = false
	m.held = true
	o.show_reward(m)
	assert_eq(o.reward_label.text, tr("REWARD_HELD"))
	assert_true(o.reward_label.visible)
	assert_almost_eq(o.reward_label.position.y + o.reward_label.size.y / 2.0, o.reward_row.size.y / 2.0, 1.0, "213 최종 리뷰: 세 줄 칸 가운데")
	assert_false(o.reward_gold_label.visible or o.reward_xp_label.visible or o.reward_spinner.visible, "보류는 글자 한 줄만")
	assert_false(o.open_items_button.visible)
	assert_true(o.double_button.disabled, "보류는 2배 없음")
	m.held = false
	m.confirmed = true
	m.reward = {"gold": 30, "xp": 2}
	o.show_reward(m)
	assert_false(o.reward_spinner.visible)
	assert_eq(o.reward_gold_label.text, tr("REWARD_GOLD").format({"n": 30}))
	assert_eq(o.reward_xp_label.text, tr("REWARD_XP").format({"n": 2}))
	assert_false(o.reward_label.visible, "정해지면 아이콘 두 줄 (195 §2)")
	assert_true(o.reward_gold_label.visible and o.reward_xp_label.visible)
	assert_eq(o.reward_gold_icon.texture, UiKit.icon("cur_gold"))
	assert_eq(o.reward_xp_icon.texture, UiKit.icon("tab_pass"))
	assert_false(o.double_button.disabled)
	m.double_busy = true
	o.show_reward(m)
	assert_true(o.double_button.disabled, "2배 요청 중")
	# 189 §2-1: 오늘 첫 판 보너스 줄
	m.reward = {"gold": 30, "xp": 110, "bonus_xp": 50}
	o.show_reward(m)
	assert_eq(o.reward_xp_label.text, tr("REWARD_XP_FIRST").format({"n": 110, "b": 50}))
	m.reward = {"gold": 30, "xp": 60, "bonus_xp": 0}
	o.show_reward(m)
	assert_eq(o.reward_xp_label.text, tr("REWARD_XP").format({"n": 60}))
	var f := ResultRewardModel.new({"gold": 0, "xp": 0})
	f.failed = true
	o.show_reward(f)
	assert_eq(o.reward_label.text, tr("REWARD_FAILED"))
	assert_true(o.reward_label.visible)
	assert_false(o.reward_gold_icon.visible or o.reward_xp_icon.visible)
	assert_true(o.double_button.disabled)


# ---- 69 팝업·결과 ----

func test_match_overlays_ribbon_and_close() -> void:
	var all := OverlayCheck.all(screen)
	assert_gte(all.size(), 9)
	for o in all:
		for p in OverlayCheck.problems(o):
			fail_test(p)


func _result(outcome: int, solo: bool) -> ResultOverlay:
	var o := ResultOverlay.new()
	add_child_autofree(o)
	var st := _state()
	st.outcome = outcome
	o.show_outcome(st, 42, solo)
	return o


func test_result_ribbon_red_on_win_grey_on_lose() -> void:
	var o := _result(SimConst.Outcome.WIN, false)
	assert_eq(UiTheme.kit_name(o.ribbon.get_theme_stylebox("panel")), "btn_red")
	assert_eq(o.ribbon.size, Vector2(640, 120))
	assert_eq(o.ribbon.position, Vector2(130, -40))
	assert_eq(o.title_label.text, tr("RESULT_WIN"))
	assert_eq(o.title_label.get_theme_font_size("font_size"), UiTheme.fs(64))
	_state().outcome = SimConst.Outcome.LOSE_COUNTER
	o.show_outcome(_state(), 0, false)
	assert_eq(UiTheme.kit_name(o.ribbon.get_theme_stylebox("panel")), "btn_grey")
	assert_eq(o.title_label.text, tr("RESULT_LOSE"))
	assert_eq(o.reason_label.get_theme_color("font_color"), UiTheme.DANGER_INK)


func test_result_team_row_coop_and_solo() -> void:
	var o := _result(SimConst.Outcome.WIN, false)
	assert_eq(o.team_icon.texture, UiKit.icon("mode_friend"))
	assert_eq(o.team_label.text, tr("RESULT_TEAM_COOP"))
	o.show_outcome(_state(), 0, true)
	assert_eq(o.team_icon.texture, UiKit.icon("mode_solo"))
	assert_eq(o.team_label.text, tr("RESULT_TEAM_SOLO"))


func test_result_stat_rows() -> void:
	_state().fast_boss_kills = 3
	var o := _result(SimConst.Outcome.WIN, false)
	assert_eq(o.stat_rows.size(), 3)
	var icons := ["wave", "enemy", "fast"]
	var want := [str(_state().wave.number), "42", "3"]
	for i in 3:
		var r: Panel = o.stat_rows[i]
		assert_eq(r.position, Vector2(60, 262 + i * 96))
		assert_eq(r.size, Vector2(780, 84))
		assert_eq(r.theme, UiTheme.on_cream())
		assert_eq(o.stat_icons[i].texture, UiKit.icon(icons[i]))
		assert_eq(o.stat_values[i].text, want[i])
	assert_false("stats_label" in o, "여러 줄 글자 대신 줄 칸")


func test_result_buttons_and_reward_row() -> void:
	var o := _result(SimConst.Outcome.WIN, false)
	o.show_reward(ResultRewardModel.new({"gold": 30, "xp": 2}))
	assert_eq(o.reward_label.get_parent(), o.reward_row)
	assert_true(o.reward_row.visible)
	assert_eq(o.double_button.theme_type_variation, &"PurpleButton")
	assert_eq((o.double_button as UiButton).icon_tex, UiKit.icon("ad"))
	assert_eq(o.lobby_button.theme_type_variation, &"")
	assert_eq((o.lobby_button as UiButton).icon_tex, UiKit.icon("home"))
	assert_eq((o.lobby_button as UiButton).icon_layout, UiButton.ICON_TOP)
	assert_eq(o.retry_button.theme_type_variation, &"PrimaryButton")
	assert_eq((o.retry_button as UiButton).icon_tex, UiKit.icon("retry"))
	assert_eq(o.retry_button.position, Vector2(320, 1154), "335 §3-2: 돌파 칸만큼 내림")
	assert_eq(o.lobby_button.position, Vector2(60, 1154))
	assert_eq(o.double_button.get_rect(), Rect2(60, 994, 780, 130))
	assert_eq(o.lobby_button.size.x, 240.0)
	assert_eq(o.retry_button.size.x, 520.0, "335 §3-2: 다시 하기가 더 크다")
	assert_eq(o.retry_button.get_rect().end.x, o.double_button.get_rect().end.x, "오른쪽 끝을 맞춘다")
	assert_almost_eq(o.panel.position.y + o.panel.size.y / 2.0, 960.0, 0.5, "창은 화면 가운데")
	assert_lte(o.lobby_button.position.y + o.lobby_button.size.y, o.panel.size.y - 40, "창 안")
	o.show_reward(null)
	assert_false(o.reward_row.visible)
	assert_eq(o.retry_button.position.x, 265.0, "보상 없으면 다시 하기 가운데")
	assert_eq(o.retry_button.size.x, 370.0)
	assert_false(o.milestone_row.visible, "보상 문맥이 없으면 돌파 칸도 없다")
	assert_almost_eq(o.retry_button.get_rect().get_center().x, o.panel.size.x / 2.0, 0.5)


## 195 §2: 보상 두 줄 — 아이콘은 글자 왼쪽, 모두 보상 칸 안
func test_result_reward_lines_inside_row() -> void:
	var o := _result(SimConst.Outcome.WIN, false)
	o.show_reward(ResultRewardModel.new({"gold": 120, "xp": 13}))
	var box := Rect2(Vector2.ZERO, o.reward_row.size)
	for pair in [[o.reward_gold_icon, o.reward_gold_label], [o.reward_xp_icon, o.reward_xp_label]]:
		var ic: TextureRect = pair[0]
		var lb: Label = pair[1]
		assert_eq(ic.get_parent(), o.reward_row)
		assert_true(box.encloses(Rect2(ic.position, ic.size)), "아이콘 칸 안")
		assert_true(box.encloses(Rect2(lb.position, lb.size)), "글자 칸 안")
		assert_lte(ic.position.x + ic.size.x, lb.position.x, "아이콘이 글자 왼쪽")
		assert_almost_eq(ic.position.y + ic.size.y / 2.0, lb.position.y + lb.size.y / 2.0, 1.0, "같은 줄 가운데")
	assert_lt(o.reward_gold_label.position.y, o.reward_xp_label.position.y, "골드 줄이 위")


## 213 §6: 셋째 줄 카드 N장 (+ 첫 승리 상자), 열기 버튼. 받은 아이템이 없으면 숨김
func test_result_reward_cards_line() -> void:
	var o := _result(SimConst.Outcome.WIN, false)
	o.show_reward(ResultRewardModel.new({"gold": 120, "xp": 13}))
	assert_false(o.reward_cards_label.visible or o.open_items_button.visible, "옛 답(items 없음)이면 숨김")
	var items := [{"kind": "cards", "amount": 3, "unit_id": "silicon"}, {"kind": "cards", "amount": 2, "unit_id": "alloy"}]
	o.show_reward(ResultRewardModel.new({"gold": 120, "xp": 13, "items": items, "first_win": false}))
	assert_true(o.reward_cards_label.visible and o.open_items_button.visible and o.reward_cards_icon.visible)
	assert_eq(o.reward_cards_label.text, tr("REWARD_CARDS").format({"n": 5}))
	assert_eq(o.reward_cards_icon.texture, UiKit.icon("card"))
	var box := Rect2(Vector2.ZERO, o.reward_row.size)
	for c: Control in [o.reward_cards_icon, o.reward_cards_label, o.open_items_button]:
		assert_eq(c.get_parent(), o.reward_row)
		var r := c.get_rect()
		r.size = r.size.max(c.get_combined_minimum_size())  # 스킨 최소 높이로 커져도 칸 안
		assert_true(box.encloses(r), "보상 칸 안")
	assert_lt(o.reward_xp_label.position.y, o.reward_cards_label.position.y, "경험치 줄 아래")
	assert_lte(o.reward_cards_label.position.x + o.reward_cards_label.size.x, o.open_items_button.position.x, "열기는 오른쪽")
	var box_items := items + [{"kind": "gold", "amount": 300}]
	o.show_reward(ResultRewardModel.new({"gold": 120, "xp": 13, "items": box_items, "first_win": true}))
	assert_eq(o.reward_cards_label.text, tr("REWARD_CARDS_FIRST_WIN").format({"n": 5}))
	var got := []
	o.open_items_pressed.connect(func() -> void: got.append(1))
	o.open_items_button.pressed.emit()
	assert_eq(got, [1])
	o.show_reward(ResultRewardModel.new({"gold": 0, "xp": 0, "items": [], "first_win": false}))
	assert_false(o.reward_cards_label.visible or o.open_items_button.visible, "받은 것이 없으면 숨김")
	var m := ResultRewardModel.new({"gold": 0, "xp": 0})
	m.pending = true
	o.show_reward(m)
	assert_false(o.open_items_button.visible, "기다리는 동안 숨김")


## 195 §1: 로비로·다시 하기 아이콘은 64 (글자 높이에 밀려 32로 줄지 않게), 아이콘·글자가 버튼 안 — 세 언어
func test_result_button_icons_64() -> void:
	var host := Control.new()
	host.theme = UiTheme.shared()  # 실제 스킨 여백 (테마 없으면 여백 4라 버그가 안 보인다)
	add_child_autofree(host)
	var o := ResultOverlay.new()
	host.add_child(o)
	var st := _state()
	st.outcome = SimConst.Outcome.WIN
	o.show_outcome(st, 42, false)
	o.show_reward(ResultRewardModel.new({"gold": 30, "xp": 2}))
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)  # 일본어는 글꼴이 달라 글자 높이가 크다 (195 최종 리뷰)
		o.lobby_button.text = tr("TO_LOBBY")
		o.retry_button.text = tr("RETRY")
		for b: UiButton in [o.lobby_button, o.retry_button]:
			var p := b.layout_parts()
			var c := b._content_rect()
			assert_eq((p["icon"] as Rect2).size, Vector2(64, 64), "%s %s" % [loc, b.text])
			assert_true(c.encloses(p["icon"]), "%s 아이콘 칸 안 %s %s" % [loc, c, p["icon"]])
			var f := b.get_theme_font(&"font")
			var fs: int = p["font_size"]
			var bottom: float = (p["text_pos"] as Vector2).y + f.get_descent(fs)
			assert_lte(bottom, c.end.y + 0.5, "%s %s 글자 칸 안" % [loc, b.text])
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)


## 세 언어에서 줄 이름·값·보상 글자가 칸 안
func test_result_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)  # 일본어는 글꼴이 달라 글자 높이가 크다 (195 최종 리뷰)
		_state().fast_boss_kills = 12
		var o := _result(SimConst.Outcome.LOSE_BOSS_TIMEOUT, false)
		var m := ResultRewardModel.new({"gold": 12345, "xp": 999})
		o.show_reward(m)
		var labels: Array[Label] = [o.team_label, o.reason_label, o.reward_gold_label, o.reward_xp_label]
		labels.append_array(o.stat_names)
		labels.append_array(o.stat_values)
		for l in labels:
			assert_lte(l.get_minimum_size().x, l.size.x, "%s: %s" % [loc, l.text])
			assert_lte(l.get_minimum_size().y, l.size.y, "%s: %s" % [loc, l.text])
		m.reward = {"gold": 12345, "xp": 999, "bonus_xp": 50}  # 189 §2-1: 첫 판 줄도 칸 안
		o.show_reward(m)
		var gl := o.reward_gold_label
		assert_lte(gl.get_theme_font(&"font").get_string_size(gl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, gl.get_theme_font_size(&"font_size")).x, gl.size.x, "%s: %s" % [loc, gl.text])
		var xl := o.reward_xp_label
		var xw := xl.get_theme_font(&"font").get_string_size(xl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, xl.get_theme_font_size(&"font_size")).x
		assert_lte(xw, xl.size.x, "%s: first %s" % [loc, xl.text])
		assert_gte(xl.get_theme_font_size(&"font_size"), UiButton.MIN_FONT)
		for s in ["REWARD_HELD", "REWARD_FAILED"]:
			m.held = s == "REWARD_HELD"
			m.failed = s == "REWARD_FAILED"
			o.show_reward(m)
			assert_lte(o.reward_label.get_minimum_size().y, o.reward_label.size.y, "%s: %s" % [loc, s])
		for b: UiButton in [o.double_button, o.lobby_button, o.retry_button]:
			assert_gte(b.layout_parts()["font_size"], UiButton.MIN_FONT, "%s: %s" % [loc, b.text])
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)


func test_result_passes_solo_from_match() -> void:
	screen = _make(TestSim.config(11, true), 0)
	_steps(1)
	_state().counter_limit = 0
	_steps(1)
	assert_eq(screen.result_overlay.team_label.text,
		tr("RESULT_TEAM_SOLO") if screen.session.recording.config.solo else tr("RESULT_TEAM_COOP"))


func test_info_bar_grade_outline() -> void:
	_give(0, "cpu", 0)
	screen.info_bar.show_unit(_state().players[0].bench[0], 0, true, _state(), screen.defs, screen.vd)
	assert_eq(screen.info_bar.grade_chip_label.get_theme_constant("outline_size"), UiTheme.OUTLINE_SIZE)


## 153 §1: 오버레이가 열리면 선택이 풀리고 띠도 닫힌다
func test_overlay_closes_info_bar() -> void:
	_give(0, "cpu", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	assert_true(screen.info_bar.visible)
	screen.action_bar.recipe_button.pressed.emit()
	screen.step(0.0)
	assert_false(screen.info_bar.visible)


## 69 §4: 메뉴 안내 = 경고 글자색, 나가기 = 빨간 버튼 (곱하기 없음)
func test_menu_colors() -> void:
	assert_eq(screen.menu.note_label.get_theme_color("font_color"), UiTheme.WARN_INK)
	assert_eq(screen.menu.note_label.modulate, Color.WHITE)
	assert_eq(screen.menu.leave_button.theme_type_variation, &"RedButton")
	assert_eq(screen.menu.leave_button.modulate, Color.WHITE)


## 69 §4 (232 §3에서 바뀜): 강화 등급 이름은 짙은 등급 판 위 흰 ButtonLabel, 슬롯 릴 이름은 흰 글자
func test_grade_and_reel_text() -> void:
	for n: Label in screen.upgrade_overlay.grade_names:
		assert_eq(n.theme_type_variation, &"ButtonLabel")
		assert_eq(n.get_theme_constant("outline_size"), UiTheme.BTN_OUTLINE_SIZE)
		assert_eq(n.get_theme_color("font_color"), UiTheme.TEXT)
	for n: Label in screen.slot_overlay._names:
		assert_eq(n.theme, UiTheme.shared())


## 69 §4: 이모트 말풍선은 크림 스킨, 글자는 진한 남색
func test_emote_bubble_cream() -> void:
	for b: Toast in screen._bubbles:
		var p: Panel = b.get_child(0)
		assert_eq(UiTheme.kit_name(p.get_theme_stylebox("panel")), "panel_cream")
		assert_eq(b.text_label.get_theme_color("font_color"), UiTheme.INK)


## 107 §2: 슬롯 결과 릴 바탕 = 그 유닛 등급 스킨
func test_slot_reels_use_grade_skin() -> void:
	screen.action_bar.slot_button.pressed.emit()
	_steps(11)
	assert_eq(screen.slot_overlay.revealed, 3)
	for i in 3:
		var id: String = _state().players[0].pending_slot[i]
		var g: int = screen.defs.unit_by_id[id].grade
		assert_eq(UiTheme.kit_name(screen.slot_overlay.reel_button(i).get_theme_stylebox("normal")), UiTheme.GRADE_KITS[g], id)


## 107 §2: 조합 결과 칸 = 결과 등급, 가진 재료 = 재료 등급, 없는 재료 = 어두운 회색 + 그림 흐림
func test_recipe_cells_use_grade_skin() -> void:
	_give(0, "silicon", 0)
	screen.action_bar.recipe_button.pressed.emit()
	screen.recipe_overlay.select_grade(2)
	screen.step(0.0)
	var r: RecipeDef = null
	for x in screen.defs.recipes:
		if x.result == "transistor":
			r = x
	var ro := screen.recipe_overlay
	assert_eq(UiTheme.kit_name(ro.result_cell(r.index).get_theme_stylebox("panel")), "btn_blue")
	var mats: Array = RecipeBookModel.rows(_state(), screen.defs, 0, 2).filter(func(x): return x["recipe_index"] == r.index)[0]["materials"]
	for j in mats.size():
		var cell: Panel = ro.material_cell(r.index, j)
		var icon: TextureRect = cell.get_child(0)
		if mats[j]["id"] == "silicon":
			assert_eq(UiTheme.kit_name(cell.get_theme_stylebox("panel")), "btn_grey", "가진 커먼 재료")
			assert_eq(icon.modulate.a, 1.0)
		else:
			assert_eq(UiTheme.kit_name(cell.get_theme_stylebox("panel")), "", "없는 재료는 등급 스킨 아님")
			assert_eq((cell.get_theme_stylebox("panel") as StyleBoxTexture).modulate_color, RecipeOverlay.MISSING)
			assert_almost_eq(icon.modulate.a, RecipeOverlay.MISSING_ICON_ALPHA, 0.001)


## 107 §1 (232 §7): 세 언어 — 강화 등급 이름이 점 앞에서 끝나고, 가장 긴 효과 글자·도장 글자가 칸 안
func test_upgrade_grade_names_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var o := UpgradeOverlay.new()
		add_child_autofree(o)
		for n: Label in o.grade_names:
			assert_lte(n.position.x + _label_w(n), UpgradeOverlay.PIP_X, "%s %s" % [loc, n.text])
		var e: Label = o.effect_labels[0]
		e.text = UpgradeOverlay.effect_text(4, 5, 1000)
		UiKit.fit(e, 30)
		assert_lte(_label_w(e), e.size.x, "%s %s" % [loc, e.text])
		var st: Panel = o.max_stamps[0]
		var sl: Label = st.get_child(st.get_child_count() - 1)
		assert_lte(_label_w(sl), st.size.x - 20, "%s 도장" % loc)
	TranslationServer.set_locale(prev)


func _label_w(n: Label) -> float:
	return n.get_theme_font("font").get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, n.get_theme_font_size("font_size")).x


## 107 §1 (최종 리뷰 I-1): 슬롯 릴·조합 결과 이름이 칸 안 (세 언어, 모든 유닛)
func test_slot_and_recipe_names_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	var so := screen.slot_overlay
	var ro := screen.recipe_overlay
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for u: UnitDef in screen.defs.units:
			so.open_result(0, [u.id, u.id, u.id] as Array[String])
			so.revealed = 3
			so._refresh_reels()
			assert_lte(_label_w(so._names[0]), SlotOverlay.REEL.x, "%s 슬롯 %s" % [loc, so._names[0].text])
		so.close()
		screen.action_bar.recipe_button.pressed.emit()
		var seen := 0
		for g in RecipeOverlay.GRADES:
			ro.select_grade(g)
			screen.step(0.0)
			for n in ro._rows_root.get_children():
				if n is Label:
					seen += 1
					assert_lte(_label_w(n), 200.0, "%s 조합 %s" % [loc, n.text])
		assert_gt(seen, 10, "조합 이름을 봤다")
		ro.close()
	TranslationServer.set_locale(prev)


# ── 한 번에 조합 (구현사항 125 §4) ────────────────────────────────

func _recipe_of(result: String) -> int:
	for r in screen.defs.recipes:
		if r.result == result:
			return r.index
	return -1


func _put(zone: int, ids: Array) -> void:
	var zt: Array = screen.defs.map.zone_tiles[zone]
	for i in ids.size():
		var u := _state().new_unit(screen.defs.unit_by_id[ids[i]], zone)
		u.tile = zt[i]
		_state().players[zone].tiles[zt[i]] = u


func _press(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)


func _bench_ids() -> Array:
	var ids := []
	for u in _state().players[0].bench:
		if u != null:
			ids.append(u.def.id)
	return ids


func _open_legendary() -> RecipeOverlay:
	screen.action_bar.recipe_button.pressed.emit()
	var ro := screen.recipe_overlay
	ro.select_grade(4)
	screen.step(0.0)
	return ro


## 127 §3: 줄 버튼은 늘 "조합", 하위로만 만들 수 있으면 꺼짐. 초록 띠는 남는다
func test_recipe_row_plain_combine_with_craft_band() -> void:
	_give(0, "cpu", 0)
	_give(0, "gpu", 1)
	_give(0, "ram", 2)
	_put(0, ["resistor", "capacitor", "diode"])
	_state().wave.number = 13  # 전설 조합은 13웨이브부터 (303 §2)
	var ro := _open_legendary()
	var idx := _recipe_of("gaming_pc")
	assert_true(ro.craft_band(idx, 3).visible, "PSU는 눌러서 만들 수 있음 (311)")
	assert_false(ro.craft_band(idx, 0).visible)
	var b := ro.combine_button(idx)
	assert_true(b.disabled)
	assert_eq(b.text, tr("RECIPE"))


## 127 §2: 재료 칸 → 쌓인 창, 또 누르면 한 층 더, close는 한 층씩
func test_recipe_stack_push_and_pop() -> void:
	var ro := _open_legendary()
	_press(ro.material_cell(_recipe_of("gaming_pc"), 3))
	assert_eq(ro.stack_depth(), 1)
	assert_eq(ro.stack_top(), _recipe_of("psu"))
	assert_eq(ro.grade, 4, "탭은 그대로")
	screen.step(0.0)
	_press(ro.sub_material_cell(0))
	assert_eq(ro.stack_depth(), 2)
	assert_eq(ro.stack_top(), _recipe_of("resistor"))
	var path := ro.sub_path_label().text
	for id in ["gaming_pc", "psu", "resistor"]:
		assert_true(path.contains(screen.vd.name_of("units", id)), path)
	screen.step(0.0)
	_press(ro.sub_material_cell(0))
	assert_eq(ro.stack_depth(), 2, "커먼 재료는 레시피가 없어 그대로")
	ro.close()
	assert_eq(ro.stack_depth(), 1)
	assert_true(ro.visible)
	ro.close()
	assert_eq(ro.stack_depth(), 0)
	assert_true(ro.visible, "쌓인 창만 닫혔다")
	ro.close()
	assert_false(ro.visible)
	screen.action_bar.recipe_button.pressed.emit()
	assert_eq(ro.stack_depth(), 0)


## 127 §2: 쌓인 창에서 그 재료만 조합 → 한 층 닫히고 다음 턴에 보관함
func test_recipe_stack_combines_material() -> void:
	_give(0, "cpu", 0)
	_give(0, "gpu", 1)
	_give(0, "ram", 2)
	_put(0, ["resistor", "capacitor", "diode"])
	_state().wave.number = 13  # 전설 조합은 13웨이브부터 (303 §2)
	var ro := _open_legendary()
	_press(ro.material_cell(_recipe_of("gaming_pc"), 3))
	screen.step(0.0)
	var b := ro.sub_combine_button()
	assert_false(b.disabled)
	b.pressed.emit()
	assert_eq(ro.stack_depth(), 0, "누르면 한 층 닫힘")
	_steps(1)
	assert_true(_bench_ids().has("psu"))
	screen.step(0.0)
	assert_false(ro.combine_button(_recipe_of("gaming_pc")).disabled, "이제 게이밍PC 조합 가능")


func test_recipe_stack_button_disabled_without_materials() -> void:
	var ro := _open_legendary()
	_press(ro.material_cell(_recipe_of("gaming_pc"), 0))
	screen.step(0.0)
	assert_true(ro.sub_combine_button().disabled)


## 127 §2: 뒤로 가기 = 쌓인 창 한 층
func test_back_pops_recipe_stack() -> void:
	var ro := _open_legendary()
	_press(ro.material_cell(_recipe_of("gaming_pc"), 0))
	screen.back()
	assert_eq(ro.stack_depth(), 0)
	assert_true(ro.visible)
	screen.back()
	assert_false(ro.visible)


## 127 §5: 세 언어에서 길 글자가 칸 안
func test_recipe_stack_path_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var ro := _open_legendary()
		_press(ro.material_cell(_recipe_of("cooling_sys"), 3))
		screen.step(0.0)
		_press(ro.sub_material_cell(0))
		screen.step(0.0)
		var l := ro.sub_path_label()
		assert_lte(_label_w(l), l.size.x + 0.5, "%s %s" % [loc, l.text])
		ro.close()
		ro.close()
		ro.close()
	TranslationServer.set_locale(prev)


func test_legendary_materials_clear_button() -> void:
	screen.action_bar.recipe_button.pressed.emit()
	var ro := screen.recipe_overlay
	for g in RecipeOverlay.GRADES:
		ro.select_grade(g)
		screen.step(0.0)
		for r in screen.defs.recipes:
			if screen.defs.unit_by_id[r.result].grade != g:
				continue
			var b := ro.combine_button(r.index)
			for j in r.ingredients.size():
				var c := ro.material_cell(r.index, j)
				assert_lte(c.position.x + c.size.x, b.position.x - 10.0, "%s 재료 %d" % [r.result, j])


## 리뷰 I1: 다시 연결할 때 창을 모두 닫으면 쌓인 창과 레시피북이 함께 닫힌다
func test_close_overlays_closes_whole_recipe_stack() -> void:
	var ro := _open_legendary()
	_press(ro.material_cell(_recipe_of("gaming_pc"), 0))
	screen.close_overlays()
	assert_eq(ro.stack_depth(), 0)
	assert_false(ro.visible)


## 127 §2: 판 결과·새 판으로 숨기면 쌓인 창도 비운다
func test_hiding_recipe_book_clears_stack() -> void:
	var ro := _open_legendary()
	_press(ro.material_cell(_recipe_of("gaming_pc"), 0))
	ro.visible = false
	assert_eq(ro.stack_depth(), 0)


# ── 8v: 칩 뽑기 (129 §3) ──

func test_upgrade_overlay_draw_button_spends_coins_for_chips() -> void:
	var p := _state().players[0]
	p.coins = 100
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	var b := screen.upgrade_overlay.draw_button
	assert_false(b.disabled)
	assert_string_contains(b.text, str(ChipSystem.cost(screen.defs, p)))
	b.pressed.emit()
	_steps(1)
	assert_eq(p.draw_count, 1)
	assert_gt(p.chips, 0)
	assert_eq(p.coins, 100 - screen.defs.rules.chip_draw_cost_base)
	screen.step(0.0)
	assert_string_contains(b.text, str(ChipSystem.cost(screen.defs, p)), "다음 값으로 바뀜")
	assert_string_contains(b.text, "30", "혼자 하기 둘째 값 20 + 20 / 2 (303 §5)")


## 11j (260 §2, 285 §2, 294 §9, 303 §4): 혼자 하기 슬롯 버튼 글자 = 혼자 하기 값 (11 + (3 × 26) / 8 = 20)
func test_solo_slot_button_shows_solo_cost() -> void:
	_state().players[0].spin_count = 3
	_state().players[0].coins = 100
	screen.step(0.0)
	assert_string_contains(screen.action_bar.slot_button.text, "20")


func test_draw_button_disabled_without_coins() -> void:
	_state().players[0].coins = ChipSystem.cost(screen.defs, _state().players[0]) - 1
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	assert_true(screen.upgrade_overlay.draw_button.disabled)


func test_draw_result_shows_amount() -> void:
	var p := _state().players[0]
	p.coins = 100
	screen.action_bar.upgrade_button.pressed.emit()
	screen.upgrade_overlay.draw_button.pressed.emit()
	_steps(1)
	var l := screen.upgrade_overlay.draw_result
	assert_true(l.visible)
	assert_string_contains(l.text, str(p.chips))


func test_draw_result_jackpot_text() -> void:
	screen.upgrade_overlay.show_draw(40, true)
	assert_eq(screen.upgrade_overlay.draw_result.text, tr("CHIP_JACKPOT").format({"n": 40}))
	screen.upgrade_overlay.show_draw(6, false)
	assert_eq(screen.upgrade_overlay.draw_result.text, tr("CHIP_DRAWN").format({"n": 6}))


## 동료가 뽑은 결과는 내 창에 띄우지 않는다
func test_partner_draw_not_shown() -> void:
	screen = _make(TestSim.config(11, false), 0)
	screen.action_bar.upgrade_button.pressed.emit()
	_state().players[1].coins = 100
	screen.session.sim.step_tick([Cmd.make(Cmd.DRAW_CHIPS, 1, 1)])
	for ev in _state().events:
		screen._on_event(ev)
	assert_false(screen.upgrade_overlay.draw_result.visible)


func test_draw_button_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var s := _make(TestSim.config(11, true), 0)
		s.action_bar.upgrade_button.pressed.emit()
		s.step(0.0)
		var b: UiButton = s.upgrade_overlay.draw_button
		b.text = tr("CHIP_DRAW").format({"n": 999})
		var parts := b.layout_parts()
		var tw := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, parts["font_size"]).x
		assert_gte(parts["font_size"], 24, loc)
		assert_lte(parts["text_pos"].x + tw, b.size.x - b.get_theme_stylebox("normal").content_margin_right + 0.01, "%s 칩 뽑기 글자" % loc)
		var l := s.upgrade_overlay.draw_result
		s.upgrade_overlay.show_draw(40, true)
		assert_lte(l.get_minimum_size().x, l.size.x, "%s 대박 글자" % loc)
	TranslationServer.set_locale(prev)


## 143 §4: 판 안 정보창은 주인의 켜진 스킬만 (해금 전 스킬은 안 보임)
func test_unit_info_lists_only_active_skills() -> void:
	var u := _give(0, "silicon", 0)
	screen.info_bar.show_unit(u, 0, true, _state(), screen.defs, screen.vd)
	assert_eq(screen.info_bar.skill_ids, [], "Lv1 커먼은 스킬 없음")
	_state().players[0].unlock_counts[u.def.index] = 1
	screen.info_bar.show_unit(u, 0, true, _state(), screen.defs, screen.vd)
	assert_eq(screen.info_bar.skill_ids, ["silicon_refine"])


## 266 §3-3: 2배 뒤 카드 줄은 더 받은 카드까지 합한 장수, 하루 횟수를 다 쓰면 "오늘 끝"·잠김·아이콘 없음
func test_result_double_adds_cards_and_done_today() -> void:
	var o := _result(SimConst.Outcome.WIN, false)
	var items := [{"kind": "cards", "amount": 3, "unit_id": "silicon"}, {"kind": "cards", "amount": 2, "unit_id": "cpu"}]
	var m := ResultRewardModel.new({"gold": 120, "xp": 13, "items": items, "first_win": false})
	o.show_reward(m)
	assert_eq(o.double_button.text, tr("DOUBLE_AD"))
	m.mark_doubled([{"kind": "cards", "amount": 3, "unit_id": "silicon"}])
	o.show_reward(m)
	assert_eq(o.reward_cards_label.text, tr("REWARD_CARDS").format({"n": 8}), "5 + 더 받은 3")
	assert_eq(o.reward_gold_label.text, tr("REWARD_GOLD").format({"n": 240}))
	assert_eq(o.double_button.text, tr("DOUBLED"))
	var d := ResultRewardModel.new({"gold": 120, "xp": 13, "items": items, "first_win": false})
	d.ads_left = 0
	o.show_reward(d)
	assert_true(o.double_button.disabled)
	assert_eq(o.double_button.text, tr("AD_DONE_TODAY"))
	assert_null((o.double_button as UiButton).icon_tex)


## 264 §5-1: 광고를 쓸 수 없는 빌드면 2배 버튼은 "광고 없음"으로 잠기고 광고 아이콘이 없다
func test_result_double_ad_unusable() -> void:
	var o := ResultOverlay.new()
	add_child_autofree(o)
	var m := ResultRewardModel.new({"gold": 28, "xp": 2, "bonus_xp": 0, "cards": 0, "first_win": false, "items": []})
	m.confirmed = true
	m.reward = {"gold": 30, "xp": 2}
	o.show_reward(m)
	assert_false(o.double_button.disabled)
	assert_eq(o.double_button.text, tr("DOUBLE_AD"))
	m.ad_usable = false
	o.show_reward(m)
	assert_true(o.double_button.disabled)
	assert_eq(o.double_button.text, tr("AD_UNAVAILABLE_SHORT"))
	assert_null((o.double_button as UiButton).icon_tex)


# ── 전설 조합 13웨이브부터 (구현사항 303 §4) ────────────────────────────────

## 13웨이브 전 전설 줄 버튼은 꺼진 채 "13웨이브부터", 13웨이브부터 "조합"
func test_legendary_row_locked_label() -> void:
	for i in 4:
		_give(0, ["cpu", "gpu", "ram", "psu"][i], i)
	_state().wave.number = 12
	var ro := _open_legendary()
	var idx := _recipe_of("gaming_pc")
	var b := ro.combine_button(idx)
	assert_true(b.disabled)
	assert_eq(b.text, tr("RECIPE_LOCKED").format({"n": 13}))
	assert_eq(ro.button_text(idx), b.text)
	assert_ne(tr("RECIPE_LOCKED"), "RECIPE_LOCKED", "번역 키가 있다")
	_state().wave.number = 13
	screen.step(0.0)
	assert_false(b.disabled)
	assert_eq(b.text, tr("RECIPE"))
	b.pressed.emit()
	_steps(10)
	assert_eq(_bench_ids(), ["gaming_pc"])


## 세 언어 모두 잠금 글자가 있고 웨이브 수가 들어간다
func test_legendary_locked_label_languages() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t := tr("RECIPE_LOCKED").format({"n": 13})
		assert_true(t.contains("13"), "%s %s" % [loc, t])
		assert_true(tr("RECIPE_LOCKED_TOAST").format({"n": 13}).contains("13"), loc)
	TranslationServer.set_locale(prev)


## 잠긴 명령이 그대로 들어가면(버튼이 막히기 전에 보낸 명령 등) 까닭을 토스트로
func test_locked_combine_toast() -> void:
	for i in 4:
		_give(0, ["cpu", "gpu", "ram", "psu"][i], i)
	_state().wave.number = 12
	screen.submit(Cmd.make(Cmd.COMBINE, 0, 0, _recipe_of("gaming_pc")))
	_steps(10)
	assert_true(screen.toast.visible)
	assert_eq(screen.toast.text_label.text, tr("RECIPE_LOCKED_TOAST").format({"n": 13}))
	assert_eq(_bench_ids(), ["cpu", "gpu", "ram", "psu"])


## 309 뒤: 한 등급 줄이 창보다 많으면 스크롤 — 마지막 줄까지 스크롤 안에 들어가고 창 밖으로 그리지 않는다
func test_recipe_rows_scroll_inside_panel() -> void:
	screen.action_bar.recipe_button.pressed.emit()
	var ro := screen.recipe_overlay
	for g in RecipeOverlay.GRADES:
		ro.select_grade(g)
		screen.step(0.0)
		var n := RecipeBookModel.rows(_state(), screen.defs, 0, g).size()
		assert_eq(ro.scroll.position.y + ro.scroll.size.y, ro.panel.size.y - RecipeOverlay.LIST_BOTTOM, "스크롤은 창 안")
		assert_true(ro.scroll.clip_contents, "넘는 줄은 잘려 보인다")
		assert_eq(ro.scroll.get_child(0).custom_minimum_size.y, n * RecipeOverlay.ROW_H, "등급 %d: 줄 수만큼 내용 높이" % g)
	ro.select_grade(3)
	screen.step(0.0)
	assert_gt(RecipeBookModel.rows(_state(), screen.defs, 0, 3).size() * RecipeOverlay.ROW_H, ro.scroll.size.y, "유니크는 창을 넘는다 (스크롤 필요)")


## 스크롤을 시작하면 재료 칸 누름은 취소된다 (끌다 뗀 칸의 레시피 창이 뜨지 않음). 누르고 떼면 뜬다
func test_recipe_material_tap_cancelled_by_scroll() -> void:
	var ro := _open_legendary()
	var cell := ro.material_cell(_recipe_of("gaming_pc"), 0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	cell.gui_input.emit(down)
	ro.scroll.scroll_started.emit()
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	cell.gui_input.emit(up)
	assert_eq(ro.stack_depth(), 0, "스크롤한 뒤 뗌은 누름 아님")
	_press(cell)
	assert_eq(ro.stack_depth(), 1, "누르고 떼면 쌓인다")


## 등급을 바꾸면 목록이 맨 위부터
func test_recipe_grade_switch_resets_scroll() -> void:
	screen.action_bar.recipe_button.pressed.emit()
	var ro := screen.recipe_overlay
	ro.select_grade(3)
	screen.step(0.0)
	ro.scroll.scroll_vertical = 100
	ro.select_grade(4)
	screen.step(0.0)
	assert_eq(ro.scroll.scroll_vertical, 0)


## 335 §3-2: 돌파 칸 — 받은 줄·다음 줄, 받은 것이 없으면 다음 단계만, 모두 받았으면 한 줄
func test_result_milestone_row() -> void:
	TranslationServer.set_locale("ko")
	var meta := MetaDefs.load_default()
	var o := _result(SimConst.Outcome.LOSE_COUNTER, true)
	o.show_reward(ResultRewardModel.new({"gold": 30, "xp": 2}))
	assert_false(o.milestone_row.visible, "메타를 모르면 숨긴다")
	# 12웨이브에서 짐 (깬 웨이브 11), 처음 → 5·10 받음, 다음 15
	var m := ResultRewardModel.new({"gold": 150, "xp": 24, "cards": 4, "items": [], "milestones": [5, 10], "cleared": 11})
	m.meta = meta
	m.cleared = 11
	m.pending = true
	o.show_reward(m)
	assert_true(o.milestone_row.visible)
	assert_true(Rect2(Vector2.ZERO, o.panel.size).encloses(o.milestone_row.get_rect()))
	assert_gte(o.milestone_row.position.y, o.reward_row.get_rect().end.y)
	assert_lte(o.milestone_row.get_rect().end.y, o.double_button.position.y)
	assert_eq(o.milestone_title.text, "5·10웨이브 첫 돌파!")
	assert_eq(o.milestone_sum.text, "다이아 +60 · 전설 카드 +1 · 카드 +5")
	assert_eq(o.milestone_next.text, "다음 보상 15웨이브 (4 남음) · 다이아 20 · 카드 5")
	assert_true(o.milestone_next.visible)
	assert_lte(o.milestone_next.get_rect().end.y, ResultOverlay.MILESTONE_INNER, "아래 턱 위")
	assert_eq(o.milestone_title.get_theme_color("font_color"), UiTheme.WARN_INK)
	# 서버 답: 꼬리표 항목은 카드 줄에 세지 않는다
	m.pending = false
	m.confirmed = true
	m.reward = {"gold": 150, "xp": 24, "first_win": false, "milestones": [5, 10], "items": [
		{"kind": "cards", "amount": 4, "unit_id": "silicon"},
		{"kind": "diamonds", "amount": 20, "milestone": 5}, {"kind": "cards", "amount": 5, "unit_id": "copper", "milestone": 5},
		{"kind": "diamonds", "amount": 40, "milestone": 10}, {"kind": "cards", "amount": 1, "unit_id": "silicon", "milestone": 10}]}
	o.show_reward(m)
	assert_eq(o.reward_cards_label.text, tr("REWARD_CARDS").format({"n": 4}))
	assert_eq(o.milestone_title.text, "5·10웨이브 첫 돌파!")
	# 옛 서버 답 (milestones 없음): 받은 줄 없이 다음 단계만
	m.reward = {"gold": 150, "xp": 24, "first_win": false, "items": []}
	o.show_reward(m)
	assert_eq(o.milestone_title.text, "다음 보상 5웨이브 (1 남음)", "남은 수는 1 아래로 내려가지 않는다")
	assert_eq(o.milestone_sum.text, "다이아 20 · 카드 5")
	assert_false(o.milestone_next.visible)
	assert_eq(o.milestone_title.get_theme_color("font_color"), UiTheme.INK)
	# 이미 10까지 받은 계정이 8웨이브에서 짐 → 다음 15, 8 남음
	var n := ResultRewardModel.new({"gold": 90, "xp": 16, "items": [], "milestones": []})
	n.meta = meta
	n.milestone_before = 10
	n.cleared = 7
	o.show_reward(n)
	assert_eq(o.milestone_title.text, "다음 보상 15웨이브 (8 남음)")
	# 보류: 받은 줄 없음
	var h := ResultRewardModel.new({"gold": 150, "xp": 24, "milestones": [5, 10]})
	h.meta = meta
	h.cleared = 11
	h.held = true
	o.show_reward(h)
	assert_eq(o.milestone_title.text, "다음 보상 5웨이브 (1 남음)")
	# 모두 받음
	var d := ResultRewardModel.new({"gold": 950, "xp": 110, "items": []})
	d.meta = meta
	d.milestone_before = 50
	d.cleared = 50
	o.show_reward(d)
	assert_eq(o.milestone_title.text, tr("MILESTONE_ALL_DONE"))
	assert_false(o.milestone_sum.visible)
	assert_false(o.milestone_next.visible)


## 335 §3-2: 돌파 칸 글자가 세 언어 모두 칸 폭 안
func test_result_milestone_row_fits_all_locales() -> void:
	var meta := MetaDefs.load_default()
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		var o := _result(SimConst.Outcome.WIN, true)
		var m := ResultRewardModel.new({"gold": 950, "xp": 110, "items": [], "milestones": [5, 10, 15, 20, 25, 30, 35, 40]})
		m.meta = meta
		m.cleared = 44
		o.show_reward(m)
		for l: Label in [o.milestone_title, o.milestone_sum, o.milestone_next]:
			var f := l.get_theme_font("font")
			var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			assert_lte(w, ResultOverlay.MILESTONE_W + 1.0, "%s %s" % [loc, l.text])
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)
