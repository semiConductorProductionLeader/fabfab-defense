extends GutTest
## 구현사항 69 §2: 모든 팝업의 빨간 리본 제목, 오른쪽 위 X 닫기.


func _overlay(w: float = 900.0, title: String = "제목") -> Overlay:
	var o := Overlay.new()
	o.build_panel(Vector2(90, 560), Vector2(w, 700), title)
	add_child_autofree(o)
	return o


func _inside(inner: Rect2, outer: Rect2) -> bool:
	return outer.encloses(inner)


func test_ribbon_is_red_kit_centered_over_panel_top() -> void:
	var o := _overlay()
	var r := o.ribbon
	assert_not_null(r)
	assert_true(r.visible)
	assert_eq(UiTheme.kit_name(r.get_theme_stylebox("panel")), "btn_red")
	assert_eq(r.size, Vector2(640, 100))
	assert_eq(r.position, Vector2((900 - 640) / 2.0, -34))
	assert_eq(r.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(r.theme, UiTheme.shared(), "흰 글자 + 외곽선")


func test_ribbon_width_shrinks_on_narrow_panel() -> void:
	var o := _overlay(700)
	assert_eq(o.ribbon.size.x, 460.0)
	assert_eq(o.ribbon.position.x, 120.0)


func test_title_inside_ribbon() -> void:
	var o := _overlay()
	assert_eq(o.title_label.get_parent(), o.ribbon)
	assert_eq(o.title_label.text, "제목")
	assert_eq(o.title_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_true(_inside(o.title_label.get_rect(), Rect2(Vector2.ZERO, o.ribbon.size)))
	assert_eq(o.title_label.get_theme_font_size("font_size"), UiTheme.fs(44))


func test_empty_title_hides_ribbon() -> void:
	var o := _overlay(900, "")
	assert_false(o.ribbon.visible)
	o.set_title("유닛")
	assert_true(o.ribbon.visible)
	assert_eq(o.title_label.text, "유닛")
	o.set_title("")
	assert_false(o.ribbon.visible)


func test_long_title_shrinks_to_fit() -> void:
	var o := _overlay()
	o.set_title("Transistor Amplifier Supreme Deluxe")
	var fs := o.title_label.get_theme_font_size("font_size")
	assert_lt(fs, UiTheme.fs(44))
	assert_gte(fs, Overlay.TITLE_MIN_FONT)
	assert_lte(o.title_label.get_minimum_size().x, o.title_label.size.x)
	o.set_title("짧음")
	assert_eq(o.title_label.get_theme_font_size("font_size"), UiTheme.fs(44), "짧은 제목은 다시 원래 크기")


func test_close_button_is_red_x() -> void:
	var o := _overlay()
	var b := o.close_button
	assert_eq(b.theme_type_variation, &"RedButton")
	assert_eq((b as UiButton).icon_tex, UiKit.icon("close"))
	assert_eq((b as UiButton).icon_layout, UiButton.ICON_ONLY)
	assert_eq(b.text, "")
	assert_eq(b.tooltip_text, tr("CLOSE"))
	assert_eq(b.position, Vector2(900 - 84, -28))
	assert_eq(b.size, Vector2(100, 100))


func test_close_button_closes_once() -> void:
	var o := _overlay()
	o.open()
	watch_signals(o)
	o.close_button.pressed.emit()
	assert_false(o.visible)
	assert_signal_emit_count(o, "closed", 1)


func _tap(o: Overlay, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = pos
	o._gui_input(ev)


## 리뷰 I-1: 패널 위로 걸친 리본·X 부분을 눌러도 "바깥 누름"으로 닫히지 않는다
func test_tap_on_overhang_does_not_close() -> void:
	var o := _overlay()
	o.open()
	var p := o.panel.position
	_tap(o, p + Vector2(450, -20))
	assert_true(o.visible, "리본 윗부분")
	_tap(o, p + Vector2(900 + 8, -20))
	assert_true(o.visible, "X의 패널 밖 부분")
	_tap(o, p + Vector2(450, -60))
	assert_false(o.visible, "진짜 바깥은 닫힘")


func test_tap_above_panel_closes_when_ribbon_hidden() -> void:
	var o := _overlay(900, "")
	o.close_button.visible = false
	o.open()
	_tap(o, o.panel.position + Vector2(450, -20))
	assert_false(o.visible)
