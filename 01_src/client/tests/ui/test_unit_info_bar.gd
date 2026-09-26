extends GutTest
## 구현사항 153 §2: 상단 유닛 정보 띠 (모달 아님, 운빨존많겜처럼 고르면 바로 보임)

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
	assert_eq(bar.grade_label.text, "%s · %s" % [tr("GRADE_%d" % u.def.grade), tr("ATK_%d" % u.def.attack_type)])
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
	assert_eq(bar.skill_names, [], "Lv1 커먼은 스킬 없음")
	sim.state.players[0].unlock_counts[u.def.index] = 1
	bar.refresh(sim.state, sim.defs, vd)
	assert_eq(bar.skill_names, [vd.name_of("skills", "silicon_refine")])


func test_at_most_three_skills() -> void:
	var def := TestSim.with_skills("silicon", ["silicon_refine", "silicon_refine", "silicon_refine", "silicon_refine"])
	var u := TestSim.put_def(sim, 0, def, TestSim.tile(sim, 1, 6))
	sim.state.players[0].unlock_counts[def.index] = 4
	_show(u)
	assert_eq(bar.skill_names.size(), 3)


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
