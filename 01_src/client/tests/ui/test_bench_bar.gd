extends GutTest
## 구현사항 59 §4: 보관함 — 빈 칸 번호, 등급 막대, 둥근 선택 테두리

var sim: Simulation
var bench: BenchBar
var vd: ViewData


func before_each() -> void:
	sim = TestSim.make(7, true)
	vd = ViewData.new(DataFiles.load_raw())
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	bench = BenchBar.new()
	bench.build(5)
	host.add_child(bench)


func test_empty_slots_show_numbers() -> void:
	bench.refresh(sim.state.players[0], vd)
	for i in 5:
		assert_true(bench.number_label(i).visible, str(i))
		assert_eq(bench.number_label(i).text, str(i + 1))
		assert_eq(bench.number_label(i).mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_false(bench.grade_bar(i).visible)


func test_unit_slot_shows_grade_bar() -> void:
	var u := TestSim.give(sim, 0, "silicon", 2)
	bench.refresh(sim.state.players[0], vd)
	assert_false(bench.number_label(2).visible)
	assert_true(bench.grade_bar(2).visible)
	assert_eq(bench.grade_bar(2).color, ViewPalette.grade_color(u.def.grade))
	assert_eq(bench.grade_bar(2).mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(bench.number_label(0).visible, "다른 빈 칸은 그대로")
	sim.state.players[0].bench[2] = null
	bench.refresh(sim.state.players[0], vd)
	assert_true(bench.number_label(2).visible, "비우면 번호가 돌아옴")
	assert_false(bench.grade_bar(2).visible)


func test_grade_bar_inside_slot_face() -> void:
	var b := bench.grade_bar(0)
	var slot := Rect2(bench.slot_center(0) - bench.position - Vector2(BenchBar.SLOT, BenchBar.SLOT) / 2, Vector2(BenchBar.SLOT, BenchBar.SLOT))
	assert_true(slot.encloses(Rect2(b.position, b.size)))
	assert_lte(b.position.y + b.size.y, slot.end.y - UiTheme.SKIN_MARGIN_BOTTOM, "칸 아래 두께 위")


func test_selection_frame_is_rounded() -> void:
	bench.set_selected(1)
	var sb := bench.selection_frame().get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(sb)
	assert_eq(sb.corner_radius_top_left, BenchBar.SELECT_RADIUS)
	assert_eq(sb.corner_radius_bottom_right, BenchBar.SELECT_RADIUS)
	assert_false(sb.draw_center)


func test_hit_testing_unchanged() -> void:
	assert_eq(bench.slot_at(bench.slot_center(3)), 3)
	assert_eq(bench.slot_center(0), bench.position + Vector2(BenchBar.MARGIN + BenchBar.SLOT / 2, BenchBar.TOP + BenchBar.SLOT / 2))


func test_other_bench_size() -> void:
	var b := BenchBar.new()
	b.build(3)
	add_child_autofree(b)
	b.refresh(sim.state.players[0], vd)
	assert_eq(b.number_label(2).text, "3")
