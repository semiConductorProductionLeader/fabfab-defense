extends GutTest
## 구현사항 299: 슬롯 연출 건너뛰기 — 설정 값, SlotOverlay 한꺼번에 멈춤·누르기로 건너뛰기, Sim 그대로.
## 299 바뀜 1: 토글은 슬롯 창 안 (릴 아래 오른쪽).


func _make(skip: bool, seed_value: int = 11) -> MatchScreen:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	s.start(TestSim.config(seed_value, true), 0)
	add_child_autofree(s)
	s.slot_overlay.skip_spin = skip
	return s


## 슬롯을 돌리고 결과가 Sim에 나올 때까지
func _spin_until_result(s: MatchScreen) -> void:
	s.action_bar.slot_button.pressed.emit()
	assert_true(s.slot_overlay.spinning)
	var n := 0
	while s.session.sim.state.players[0].pending_slot.is_empty() and n < 40:
		s.step(0.05)
		n += 1
	assert_eq(s.session.sim.state.players[0].pending_slot.size(), 3, "결과가 나왔다")


func _release() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	return e


# ---- 설정 값 (299 §3) ----

func test_default_off_and_round_trip() -> void:
	var meta := MetaDefs.load_default()
	var p := Profile.new_from(meta)
	assert_false(p.settings["slot_skip"], "기본 끔")
	assert_eq(Profile.setting_default("slot_skip"), false)
	assert_eq(Profile.setting_default("shake"), true)
	p.settings["slot_skip"] = true
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_true(q.settings["slot_skip"], "저장 왕복")
	var r := Profile.from_dict({"settings": {"slot_skip": "yes"}}, meta)
	assert_false(r.settings["slot_skip"], "true만 켬")


func test_kept_on_delete() -> void:
	assert_has(MetaContext.KEEP_SETTINGS_ON_DELETE, "slot_skip")


func test_standalone_setting_is_off() -> void:
	assert_false(MatchScreen.slot_skip_setting(null))


# ---- SlotOverlay (299 §2) ----

func test_skip_reveals_all_at_once() -> void:
	var s := _make(true)
	_spin_until_result(s)
	assert_eq(s.slot_overlay.revealed, 3, "결과가 온 그 스텝에 셋 다")
	assert_false(s.slot_overlay.spinning)


func test_off_reveals_one_by_one() -> void:
	var s := _make(false)
	_spin_until_result(s)
	assert_lte(s.slot_overlay.revealed, 1, "끄면 아직 하나씩")
	assert_true(s.slot_overlay.spinning)


func test_tap_skips_after_result() -> void:
	var s := _make(false)
	_spin_until_result(s)
	s.slot_overlay.reel_button(2).gui_input.emit(_release())
	assert_eq(s.slot_overlay.revealed, 3, "누르면 남은 릴이 바로 멈춘다")
	assert_false(s.slot_overlay.spinning)
	assert_true(s.slot_overlay.visible, "누르기 건너뛰기는 닫지 않는다")


func test_panel_tap_skips_after_result() -> void:
	var s := _make(false)
	_spin_until_result(s)
	s.slot_overlay.panel.gui_input.emit(_release())
	assert_eq(s.slot_overlay.revealed, 3)


func test_tap_before_result_keeps_spinning() -> void:
	var s := _make(false)
	s.action_bar.slot_button.pressed.emit()
	s.slot_overlay.reel_button(0).gui_input.emit(_release())
	assert_true(s.slot_overlay.spinning, "결과 전에는 그대로 돈다")
	assert_eq(s.slot_overlay.revealed, 0)


func test_skip_pops_revealed_reels() -> void:
	var s := _make(true)
	_spin_until_result(s)
	assert_gt(s.slot_overlay.reel_button(0).scale.x, 1.0, "멈출 때 튄다")
	await get_tree().create_timer(SlotOverlay.POP_SEC + 0.1).timeout
	assert_almost_eq(s.slot_overlay.reel_button(0).scale.x, 1.0, 0.001, "돌아온다")


# ---- 창 안 토글 (299 바뀜 1) ----

func test_toggle_flips_and_emits() -> void:
	var s := _make(false)
	var so := s.slot_overlay
	watch_signals(so)
	s.action_bar.slot_button.pressed.emit()
	assert_true(so.skip_button.text.ends_with(tr("OFF")))
	so.skip_button.pressed.emit()
	assert_true(so.skip_spin)
	assert_true(so.skip_button.text.ends_with(tr("ON")))
	assert_eq(so.skip_button.theme_type_variation, &"TealButton", "켜면 색이 바뀐다")
	assert_signal_emitted_with_parameters(so, "skip_toggled", [true])
	so.skip_button.pressed.emit()
	assert_false(so.skip_spin)
	assert_signal_emitted_with_parameters(so, "skip_toggled", [false])


func test_setter_refreshes_label() -> void:
	var so := SlotOverlay.new()
	add_child_autofree(so)
	assert_true(so.skip_button.text.ends_with(tr("OFF")))
	so.skip_spin = true
	assert_true(so.skip_button.text.ends_with(tr("ON")), "MatchScreen이 넣어도 글자가 맞다")


func test_toggle_on_while_revealing_reveals_all() -> void:
	var s := _make(false)
	_spin_until_result(s)
	assert_true(s.slot_overlay.spinning, "끔: 아직 하나씩 멈추는 중")
	s.slot_overlay.skip_button.pressed.emit()
	assert_eq(s.slot_overlay.revealed, 3, "켜는 순간 남은 릴이 바로 멈춘다")
	assert_false(s.slot_overlay.spinning)
	assert_true(s.slot_overlay.visible)


func test_toggle_on_before_result_applies_when_result_comes() -> void:
	var s := _make(false)
	s.action_bar.slot_button.pressed.emit()
	s.slot_overlay.skip_button.pressed.emit()
	assert_true(s.slot_overlay.spinning, "결과 전에는 그대로 돈다")
	_spin_until_result(s)
	assert_eq(s.slot_overlay.revealed, 3, "결과가 오면 한꺼번에")


func test_toggle_press_is_not_a_pick() -> void:
	var s := _make(false)
	var so := s.slot_overlay
	watch_signals(so)
	_spin_until_result(s)
	s.step(0.5)  # 다 멈춤
	assert_eq(so.revealed, 3)
	so.skip_button.pressed.emit()
	so.skip_button.pressed.emit()
	for i in 20:
		s.step(0.05)
	assert_signal_not_emitted(so, "picked")
	assert_true(so.visible, "토글은 창을 닫지 않는다")
	assert_eq(s.session.sim.state.players[0].pending_slot.size(), 3, "결과가 그대로 남아 있다")
	assert_eq(s.session.sim.state.players[0].bench.filter(func(u: Variant) -> bool: return u != null).size(), 0, "보관함에 들어가지 않았다")


func test_toggle_standalone_does_not_save() -> void:
	var s := _make(false)
	assert_null(s.ctx)
	s.slot_overlay.skip_button.pressed.emit()
	assert_true(s.slot_overlay.skip_spin, "단독 실행은 이 판에서만 켬")


func test_toggle_layout_inside_panel_below_reels() -> void:
	var so := SlotOverlay.new()
	add_child_autofree(so)
	var pr := Rect2(Vector2.ZERO, so.panel.size)
	var br := Rect2(so.skip_button.position, so.skip_button.size)
	assert_true(pr.encloses(br), "토글이 창 안")
	for i in 3:
		var b := so.reel_button(i)
		# 튐(POP_SCALE, 가운데 기준)까지 친 릴 칸
		var grow := b.size * (SlotOverlay.POP_SCALE - 1.0) / 2.0
		var rr := Rect2(b.position - grow, b.size + grow * 2.0)
		assert_false(rr.intersects(br), "릴 %d과 겹치지 않음" % i)
		assert_lt(rr.end.y, br.position.y, "토글은 릴 아래")
	var top := so.panel.position.y + Overlay.RIBBON_Y
	assert_gte(top, 0.0, "리본까지 화면 안")
	assert_lte(so.panel.position.y + so.panel.size.y, Overlay.SCREEN.y, "창이 화면 안")
	assert_almost_eq(so.panel.position.y + so.panel.size.y / 2.0, 840.0, 0.5, "세로 가운데는 전과 같다")


func test_toggle_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	var so := SlotOverlay.new()
	add_child_autofree(so)
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for on: bool in [false, true]:
			so.skip_spin = on
			var b := so.skip_button as UiButton
			var font := b.get_theme_font(&"font")
			var w := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.fs(32)).x
			assert_lte(w, b.size.x - 30, "%s %s 버튼 안" % [loc, b.text])
	TranslationServer.set_locale(prev)


# ---- Sim 그대로 (299 §1) ----

func test_sim_unchanged_by_skip() -> void:
	var hashes := []
	var picked := []
	for skip: bool in [false, true]:
		var s := _make(skip, 23)
		_spin_until_result(s)
		s.step(0.5)  # 끔도 다 멈추게
		s.slot_overlay.reel_button(1).pressed.emit()
		for i in 40:
			s.step(0.05)
		hashes.append(s.session.sim.compute_hash())
		picked.append(s.session.sim.state.players[0].bench[0].def.id)
	assert_eq(hashes[0], hashes[1], "켬·끔 두 판의 해시가 같다")
	assert_eq(picked[0], picked[1])
