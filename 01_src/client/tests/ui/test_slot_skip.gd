extends GutTest
## 구현사항 299: 슬롯 연출 건너뛰기 — 설정 값, SlotOverlay 한꺼번에 멈춤·누르기로 건너뛰기, Sim 그대로.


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
