extends GutTest
## 구현사항 153 §2·155 §2: 상단 유닛 정보 띠 (모달 아님, 고르면 바로 보임), 이름 옆 칩, 스킬 아이콘 → 아래로 설명

var sim: Simulation
var vd: ViewData
var bar: UnitInfoBar


func before_each() -> void:
	sim = TestSim.make(11, false)
	vd = ViewData.new(DataFiles.load_raw())
	bar = autofree(UnitInfoBar.new())


func _show(u: UnitState, can_sell: bool = true) -> void:
	bar.show_unit(u, 3, can_sell, sim.state, sim.defs, vd)


func test_rect_stays_above_first_tiles() -> void:
	assert_eq(Rect2(bar.position, bar.size), UnitInfoBar.RECT)
	assert_eq(UnitInfoBar.RECT.position.y, 130.0, "HUD 바로 아래")
	assert_lte(UnitInfoBar.RECT.end.y, ViewTransform.BOARD_TOP + ViewTransform.TILE_H, "배치 칸을 덮지 않음")
	assert_false(bar.visible, "처음엔 숨김")
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_STOP)


func test_fills_name_grade_and_stats() -> void:
	var u := TestSim.give(sim, 0, "cpu")
	_show(u)
	assert_true(bar.visible)
	assert_eq(bar.unit, u)
	assert_eq(bar.location, 3)
	assert_eq(bar.name_label.text, vd.name_of("units", "cpu"))
	assert_eq(bar.grade_chip_label.text, tr("GRADE_%d" % u.def.grade))
	assert_eq(bar.type_chip_label.text, tr("ATK_%d" % u.def.attack_type))
	assert_eq(bar.stat_labels.size(), 3)
	assert_eq(bar.stat_labels[0].text, str(CombatSystem.unit_damage(sim.state, sim.defs, u)))
	assert_eq(bar.stat_labels[1].text, tr("STAT_RANGE_V").format({"n": String.num(u.def.attack_range / float(SimConst.TILE), 1)}))
	var secs := CombatSystem.attack_interval(sim.state, u) / float(SimConst.TICKS_PER_SEC)
	assert_eq(bar.stat_labels[2].text, tr("STAT_INTERVAL_V").format({"n": String.num(secs, 2)}))


func test_support_unit_damage_is_dash() -> void:
	var sup: UnitDef = null
	for d in sim.defs.units:
		if d.attack_type == SimConst.AttackType.SUPPORT:
			sup = d
			break
	if sup == null:
		pass_test("지원형 유닛 없음")
		return
	_show(TestSim.give(sim, 0, sup.id))
	assert_eq(bar.stat_labels[0].text, "—")


func test_only_active_skills() -> void:
	var u := TestSim.give(sim, 0, "silicon")
	_show(u)
	assert_eq(bar.skill_ids, [], "Lv1 커먼은 스킬 없음")
	assert_false(bar.hint_label.visible, "스킬이 없으면 안내도 없음")
	sim.state.players[0].unlock_counts[u.def.index] = 1
	bar.refresh(sim.state, sim.defs, vd)
	assert_eq(bar.skill_ids, ["silicon_refine"])
	assert_true(bar.skill_buttons[0].visible)
	assert_false(bar.skill_buttons[1].visible)
	assert_true(bar.hint_label.visible, "눌러서 설명")
	assert_eq(bar.hint_label.text, tr("SKILL_TAP_HINT"))


func test_at_most_four_skill_icons() -> void:
	var def := TestSim.with_skills("silicon", ["silicon_refine", "silicon_refine", "silicon_refine", "silicon_refine", "silicon_refine"])
	var u := TestSim.put_def(sim, 0, def, TestSim.tile(sim, 1, 6))
	sim.state.players[0].unlock_counts[def.index] = 5
	_show(u)
	assert_eq(bar.skill_ids.size(), 4)


func test_sell_button_for_own_unit() -> void:
	var u := TestSim.give(sim, 0, "cpu")
	_show(u, true)
	assert_true(bar.sell_button.visible)
	assert_eq(bar.sell_button.text, tr("SELL").format({"n": u.def.sell_price}))
	assert_false(bar.partner_label.visible)
	watch_signals(bar)
	bar.sell_button.pressed.emit()
	assert_signal_emitted_with_parameters(bar, "sell_pressed", [0, 3])


func test_partner_unit_has_no_sell() -> void:
	_show(TestSim.give(sim, 1, "cpu"), false)
	assert_false(bar.sell_button.visible)
	assert_true(bar.partner_label.visible)
	assert_eq(bar.partner_label.text, tr("PARTNER_UNIT"))


func test_refresh_shows_new_damage() -> void:
	var u := TestSim.give(sim, 0, "cpu")
	_show(u)
	var before := bar.stat_labels[0].text
	u.buff_dmg_bp = SimConst.BP * 2
	bar.refresh(sim.state, sim.defs, vd)
	assert_ne(bar.stat_labels[0].text, before)
	assert_eq(bar.stat_labels[0].text, str(CombatSystem.unit_damage(sim.state, sim.defs, u)))


func test_hide_bar() -> void:
	_show(TestSim.give(sim, 0, "cpu"))
	bar.hide_bar()
	assert_false(bar.visible)
	assert_null(bar.unit)


## 최종 리뷰 I1: 매 프레임 refresh가 고정 부분(등급 틀·그림·이름)을 새로 만들지 않는다
func test_refresh_keeps_fixed_parts() -> void:
	var u := TestSim.give(sim, 0, "cpu")
	_show(u)
	var box := bar._box.get_theme_stylebox("panel")
	var tex := bar._portrait.texture
	bar.refresh(sim.state, sim.defs, vd)
	assert_same(bar._box.get_theme_stylebox("panel"), box, "등급 틀을 다시 만들지 않음")
	assert_same(bar._portrait.texture, tex)
	_show(TestSim.give(sim, 0, "silicon"))
	assert_ne(bar._box.get_theme_stylebox("panel"), box, "다른 유닛이면 새로 채움")


func _skilled() -> UnitState:
	var u := TestSim.give(sim, 0, "silicon")
	sim.state.players[0].unlock_counts[u.def.index] = 1
	_show(u)
	return u


## 155 §2: 등급·타입 칩은 이름 바로 오른쪽
func test_chips_sit_right_of_name() -> void:
	_show(TestSim.give(sim, 0, "gaming_pc"))
	var chip_x := bar.grade_chip.position.x
	assert_gt(chip_x, bar.name_label.position.x + 20)
	assert_lte(chip_x, bar.name_label.position.x + 330 + 14)
	assert_gt(bar.type_chip.position.x, chip_x + bar.grade_chip.size.x)


## 155 §2: 아이콘을 누르면 아래로 설명 (주인 영구 강화 반영)
func test_skill_icon_opens_detail() -> void:
	var u := _skilled()
	var b: Array = sim.state.players[0].meta_bonus[u.def.index]
	b[SimConst.MetaBonus.POWER] = 2000
	assert_false(bar.detail_panel.visible)
	bar.skill_buttons[0].pressed.emit()
	assert_true(bar.detail_panel.visible)
	assert_eq(bar.detail_index, 0)
	var s := u.def.all_skills[0]
	assert_eq(bar.detail_name.text, vd.name_of("skills", s.id))
	assert_eq(bar.detail_trigger.text, LobbyModel.skill_trigger_text(s, b[SimConst.MetaBonus.PROC]))
	assert_eq(bar.detail_desc.text, LobbyModel.skill_desc_text(s, 2000))
	assert_eq(bar.detail_panel.position, Vector2(0, UnitInfoBar.RECT.size.y), "띠 바로 아래")
	assert_false(bar.hint_label.visible, "설명이 열리면 안내 숨김")
	assert_true(bar.skill_frame.visible, "누른 아이콘 테두리")


func test_detail_closes() -> void:
	_skilled()
	bar.skill_buttons[0].pressed.emit()
	bar.skill_buttons[0].pressed.emit()
	assert_false(bar.detail_panel.visible, "같은 아이콘 다시 = 닫기")
	assert_false(bar.skill_frame.visible)
	bar.skill_buttons[0].pressed.emit()
	bar.detail_close.pressed.emit()
	assert_false(bar.detail_panel.visible, "설명 창을 누르면 닫기")
	bar.skill_buttons[0].pressed.emit()
	_show(TestSim.give(sim, 0, "cpu"))
	assert_false(bar.detail_panel.visible, "다른 유닛이면 닫기")
	_skilled()
	bar.skill_buttons[0].pressed.emit()
	bar.hide_bar()
	assert_false(bar.detail_panel.visible, "띠가 닫히면 닫기")


func test_detail_closes_when_skill_goes_away() -> void:
	var u := _skilled()
	bar.skill_buttons[0].pressed.emit()
	sim.state.players[0].unlock_counts[u.def.index] = 0
	bar.refresh(sim.state, sim.defs, vd)
	assert_false(bar.detail_panel.visible)


func test_other_icon_switches_detail() -> void:
	var def := TestSim.with_skills("silicon", ["silicon_refine", "cpu_burst"])
	var u := TestSim.put_def(sim, 0, def, TestSim.tile(sim, 1, 6))
	sim.state.players[0].unlock_counts[def.index] = 2
	_show(u)
	bar.skill_buttons[0].pressed.emit()
	bar.skill_buttons[1].pressed.emit()
	assert_true(bar.detail_panel.visible)
	assert_eq(bar.detail_index, 1)
	assert_eq(bar.detail_name.text, vd.name_of("skills", def.all_skills[1].id))


## 최종 리뷰 I1: 설명 수치는 판 안 등급 강화까지 넣은 실제 값 (피해 스탯과 같은 기준)
func test_detail_includes_grade_levels() -> void:
	var u := _skilled()
	var p := sim.state.players[0]
	p.grade_levels[u.def.grade] = 2
	bar.refresh(sim.state, sim.defs, vd)
	bar.skill_buttons[0].pressed.emit()
	var s := u.def.all_skills[0]
	var power := SkillSystem.power_bp(sim.state, sim.defs, u) - SimConst.BP
	var proc: int = p.grade_levels[u.def.grade] * sim.defs.rules.skill_proc_bp_per_level + CombatSystem.meta_bonus(sim.state, u)[SimConst.MetaBonus.PROC]
	assert_eq(bar.detail_desc.text, LobbyModel.skill_desc_text(s, power))
	assert_eq(bar.detail_trigger.text, LobbyModel.skill_trigger_text(s, proc))


## 최종 리뷰 I1: 설명이 열린 채 등급 강화를 하면 바로 새 값
func test_open_detail_follows_grade_up() -> void:
	var u := _skilled()
	bar.skill_buttons[0].pressed.emit()
	var before := bar.detail_desc.text
	sim.state.players[0].grade_levels[u.def.grade] = 3
	bar.refresh(sim.state, sim.defs, vd)
	assert_true(bar.detail_panel.visible)
	assert_ne(bar.detail_desc.text, before)
	assert_eq(bar.detail_desc.text, LobbyModel.skill_desc_text(u.def.all_skills[0], SkillSystem.power_bp(sim.state, sim.defs, u) - SimConst.BP))


## 159 §5: 젤리 등급 칩은 9-patch 위아래 합보다 높고, 글자는 아래 입술 위 윗면에
func test_grade_chip_fits_jelly_skin() -> void:
	_show(TestSim.give(sim, 0, "gaming_pc"))
	var sb := bar.grade_chip.get_theme_stylebox("panel") as StyleBoxTexture
	assert_not_null(sb)
	assert_gt(bar.grade_chip.size.y, sb.texture_margin_top + sb.texture_margin_bottom, "틀이 깨지지 않음")
	assert_lt(bar.grade_chip_label.size.y, bar.grade_chip.size.y, "글자가 입술 위")
	assert_lte(bar.grade_chip.position.y + bar.grade_chip.size.y, 76.0, "능력치 줄과 안 겹침")


## 159 §3: 스킬 버튼을 누르면 같은 색 눌린 젤리 (노란 켜짐 모양 아님)
func test_skill_button_press_same_color() -> void:
	_skilled()
	var b: Button = bar.skill_buttons[0]
	var n := UiTheme.kit_name(b.get_theme_stylebox("normal"))
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("pressed")), n + "_down")
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("hover_pressed")), n + "_down")
