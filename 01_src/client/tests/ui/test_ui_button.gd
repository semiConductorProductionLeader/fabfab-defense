extends GutTest
## 구현사항 55 §2: UiButton — 아이콘+글자 가운데 묶음, 눌림 찌그러짐


func _host() -> Control:
	var host := Control.new()
	host.theme = UiTheme.shared()
	host.size = Vector2(1080, 1920)
	add_child_autofree(host)
	return host


func _btn(size: Vector2, text: String, layout: int = UiButton.ICON_LEFT, font_size: int = 34, icon_name: String = "slot") -> UiButton:
	var b := UiButton.new()
	b.size = size
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	if icon_name != "":
		b.icon_tex = UiKit.icon(icon_name)
	b.icon_layout = layout
	_host().add_child(b)
	return b


## 지금 그리기 상태 스타일의 내용 칸
func _content(b: Button, state: String = "normal") -> Rect2:
	var sb := b.get_theme_stylebox(state)
	var tl := Vector2(sb.content_margin_left, sb.content_margin_top)
	var br := b.size - Vector2(sb.content_margin_right, sb.content_margin_bottom)
	return Rect2(tl, br - tl)


func _text_w(b: Button, font_size: int) -> float:
	return b.get_theme_font("font").get_string_size(b.atr(b.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func test_hides_native_text_only_with_icon() -> void:
	var b := _btn(Vector2(270, 100), "슬롯 5")
	assert_null(b.icon, "Button.icon은 쓰지 않는다")
	assert_eq(b.get_theme_color("font_color").a, 0.0)
	assert_eq(b.get_theme_color("font_outline_color").a, 0.0)
	b.icon_tex = null
	assert_false(b.has_theme_color_override("font_color"), "아이콘을 빼면 덮어쓰기 지움")
	assert_eq(b.get_theme_color("font_color"), UiTheme.TEXT)
	var plain := _btn(Vector2(270, 100), "확인", UiButton.ICON_LEFT, 34, "")
	assert_false(plain.has_theme_color_override("font_color"), "base_font 없는 글자 버튼은 기본 글자 그대로")


## 159 §4: UiKit 글자 버튼은 기본 글자를 숨기고 직접 그린다 (외곽선 + 그림자). 글자는 내용 칸 가운데
func test_plain_text_drawn_by_button_with_shadow() -> void:
	var b := UiKit.button(_host(), Vector2.ZERO, Vector2(300, 120), "확인", 34) as UiButton
	assert_eq(b.get_theme_color("font_color").a, 0.0)
	assert_eq(b.get_theme_color("font_outline_color").a, 0.0)
	var p := b.layout_parts()
	assert_true(p["show_text"])
	var c := _content(b)
	var fs: int = p["font_size"]
	var f := b.get_theme_font("font")
	assert_almost_eq(p["text_pos"].x + _text_w(b, fs) / 2.0, c.get_center().x, 1.0, "가로 가운데")
	var mid: float = p["text_pos"].y - (f.get_ascent(fs) - f.get_descent(fs)) / 2.0
	assert_almost_eq(mid, c.get_center().y, 1.0, "세로 가운데")
	assert_gt(p["outline_size"], UiTheme.OUTLINE_SIZE, "굵은 외곽선")
	assert_gt(p["shadow_offset"].y, 0.0, "아래 그림자")
	assert_gt(p["shadow_color"].a, 0.5)
	b.text = ""
	assert_false(b.layout_parts()["show_text"])
	b.text = "확인"
	b.disabled = true
	assert_eq(b.layout_parts()["shadow_color"].a, 0.0, "꺼지면 그림자 없음 (납작하게)")
	assert_eq(b.layout_parts()["outline_color"], UiTheme.DISABLED_OUTLINE, "꺼지면 흐린 외곽선")


## 159 §4: MIN_FONT에서도 넘치는 글자는 옆으로 눌러 내용 칸 안에 (직접 그리므로 clip이 없다)
func test_overflowing_text_squeezed_into_content() -> void:
	var b := UiKit.button(_host(), Vector2.ZERO, Vector2(114, 90), "とても長いボタンの文字です", 30) as UiButton
	var p := b.layout_parts()
	var c := _content(b)
	var sx: float = p.get("text_scale_x", 1.0)
	assert_lt(sx, 1.0)
	var w := _text_w(b, p["font_size"]) * sx
	assert_true(p["text_pos"].x >= c.position.x - 1.0 and p["text_pos"].x + w <= c.end.x + 1.0, "칸 안")
	var ok := UiKit.button(_host(), Vector2.ZERO, Vector2(300, 90), "확인", 30) as UiButton
	assert_eq(ok.layout_parts().get("text_scale_x", 1.0), 1.0, "들어가면 그대로")


## 159 §3: 누르면(토글 아님) 같은 색 눌린 젤리 — 턱이 줄고 내용이 PRESS_SHIFT만큼 내려감
func test_momentary_press_uses_same_color_down_kit() -> void:
	var host := _host()
	var b := UiKit.button(host, Vector2.ZERO, Vector2(300, 120), "확인", 34, "", &"PrimaryButton")
	b.button_down.emit()
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("pressed")), "btn_green_down")
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("hover_pressed")), "btn_green_down")
	assert_eq(b.get_theme_stylebox("pressed").content_margin_top,
		b.get_theme_stylebox("normal").content_margin_top + UiTheme.PRESS_SHIFT)
	b.button_up.emit()
	# 등급 카드는 등급 색 눌림
	var g := UiKit.button(host, Vector2.ZERO, Vector2(240, 300), "", 34)
	UiKit.grade_card(g, 3)
	g.button_down.emit()
	assert_eq(UiTheme.kit_name(g.get_theme_stylebox("pressed")), "btn_purple_down")


## 159 §3: 켜진 토글(선택된 탭)은 노란 눌린 젤리 그대로
func test_toggle_keeps_yellow_down() -> void:
	var b := UiKit.button(_host(), Vector2.ZERO, Vector2(260, 180), "탭", 34)
	b.toggle_mode = true
	b.set_pressed_no_signal(true)
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("pressed")), "btn_yellow_down")
	b.button_down.emit()
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("pressed")), "btn_yellow_down", "토글은 누를 때도 노랑")


func test_left_group_is_centered() -> void:
	var b := _btn(Vector2(270, 100), "슬롯 5")
	var p := b.layout_parts()
	var c := _content(b)
	var ic: Rect2 = p["icon"]
	assert_eq(ic.size, Vector2(64, 64), "100 높이 → 64")
	assert_eq(ic.position, ic.position.floor(), "정수 px")
	assert_true(p["show_text"])
	var right: float = p["text_pos"].x + _text_w(b, p["font_size"])
	assert_almost_eq((ic.position.x + right) / 2.0, c.get_center().x, 1.0, "묶음 가운데")
	assert_almost_eq(ic.get_center().y, c.get_center().y, 1.0, "아이콘 세로 가운데")
	assert_almost_eq(p["text_pos"].x - ic.end.x, float(UiButton.GAP), 0.01)


func test_small_button_gets_small_icon() -> void:
	var b := _btn(Vector2(240, 60), "구역", UiButton.ICON_LEFT, 30)
	assert_eq(b.layout_parts()["icon"].size, Vector2(32, 32))


func test_long_text_shrinks_icon_then_font() -> void:
	# 영어 "Upgrade" 190px: 아이콘을 먼저 32로 (번역 키가 아닌 글자 — 키면 atr이 바꾼다)
	var b := _btn(Vector2(190, 100), "Upgrade")
	var p := b.layout_parts()
	var c := _content(b)
	assert_eq(p["icon"].size, Vector2(32, 32))
	assert_true(p["icon"].position.x >= c.position.x - 0.01)
	assert_true(p["text_pos"].x + _text_w(b, p["font_size"]) <= c.end.x + 0.01, "묶음이 내용 칸 안")
	# 더 길면 글자를 줄인다
	b.text = "Upgrade all"
	p = b.layout_parts()
	assert_lt(p["font_size"], 34)
	assert_true(p["text_pos"].x + _text_w(b, p["font_size"]) <= c.end.x + 0.01)
	# 아무리 길어도 MIN_FONT 아래로는 안 간다
	b.text = "A VERY VERY VERY LONG LABEL"
	assert_eq(b.layout_parts()["font_size"], UiButton.MIN_FONT)


func test_pressed_moves_content_down() -> void:
	var b := _btn(Vector2(270, 100), "슬롯 5")
	b.toggle_mode = true
	var up := b.layout_parts()
	b.button_pressed = true
	var down := b.layout_parts()
	var shift := _content(b, "pressed").get_center().y - _content(b).get_center().y
	assert_eq(shift, float(UiTheme.PRESS_SHIFT))
	assert_almost_eq(down["icon"].position.y - up["icon"].position.y, shift, 1.0)
	assert_almost_eq(down["text_pos"].y - up["text_pos"].y, shift, 1.0)


func test_icon_only_is_centered_and_big() -> void:
	var b := _btn(Vector2(100, 100), "무시", UiButton.ICON_ONLY)
	var p := b.layout_parts()
	assert_eq(p["icon"].size, Vector2(64, 64))
	assert_false(p["show_text"])
	assert_almost_eq(p["icon"].get_center().x, _content(b).get_center().x, 1.0)
	assert_almost_eq(p["icon"].get_center().y, _content(b).get_center().y, 1.0)


func test_top_layout_stacks_icon_over_text() -> void:
	var b := _btn(Vector2(200, 140), "상점", UiButton.ICON_TOP, 28)
	var p := b.layout_parts()
	var c := _content(b)
	var f := b.get_theme_font("font")
	var ic: Rect2 = p["icon"]
	var text_top: float = p["text_pos"].y - f.get_ascent(p["font_size"])
	var text_bottom: float = p["text_pos"].y + f.get_descent(p["font_size"])
	assert_true(ic.end.y <= text_top + 0.01, "아이콘이 글자 위")
	assert_almost_eq((ic.position.y + text_bottom) / 2.0, c.get_center().y, 1.0, "묶음 세로 가운데")
	assert_almost_eq(ic.get_center().x, c.get_center().x, 1.0)
	var tx: float = p["text_pos"].x + _text_w(b, p["font_size"]) / 2.0
	assert_almost_eq(tx, c.get_center().x, 1.0)


func test_empty_text_centers_icon() -> void:
	var b := _btn(Vector2(310, 100), "")
	var p := b.layout_parts()
	assert_false(p["show_text"])
	assert_almost_eq(p["icon"].get_center().x, _content(b).get_center().x, 1.0)


func test_disabled_colors() -> void:
	var b := _btn(Vector2(270, 100), "슬롯 5")
	assert_eq(b.layout_parts()["icon_color"], Color.WHITE)
	assert_eq(b.layout_parts()["text_color"], UiTheme.TEXT)
	b.disabled = true
	assert_eq(b.layout_parts()["icon_color"], UiTheme.DISABLED_ICON)
	assert_eq(b.layout_parts()["text_color"], UiTheme.DISABLED_TEXT, "159 §3")


func test_text_change_redraws() -> void:
	# 55 리뷰 포인트 4: 글자를 나중에 넣어도 자리가 바뀐다
	var b := _btn(Vector2(310, 100), "")
	var before: Rect2 = b.layout_parts()["icon"]
	b.text = "판매 12"
	assert_ne(b.layout_parts()["icon"].position.x, before.position.x)


func test_press_squish_and_release() -> void:
	# 55 §2-4: 누르면 가운데 기준으로 줄고, 떼면 돌아온다
	var b := _btn(Vector2(200, 100), "확인", UiButton.ICON_LEFT, 34, "")
	assert_eq(b.pivot_offset_ratio, Vector2(0.5, 0.5))
	b.button_down.emit()
	await wait_seconds(UiButton.PRESS_IN + 0.1)
	assert_almost_eq(b.scale.x, UiButton.PRESS_SCALE, 0.001)
	assert_almost_eq(b.scale.y, UiButton.PRESS_SCALE, 0.001)
	b.button_up.emit()
	await wait_seconds(UiButton.PRESS_OUT + 0.1)
	assert_almost_eq(b.scale.x, 1.0, 0.001)


func test_squished_button_keeps_full_hit_area() -> void:
	# 55 §2-4: 줄어 있어도 원래 크기만큼 누를 수 있다 (가장자리를 누르고 떼도 취소되지 않음)
	var b := _btn(Vector2(200, 100), "확인", UiButton.ICON_LEFT, 34, "")
	b.scale = Vector2(0.9, 0.9)
	# 원래 모서리 (1,1)은 줄어든 좌표에서 (0,0) 밖이지만 누름 영역 안
	var c := b.size / 2.0
	var corner_local := c + (Vector2(1, 1) - c) / 0.9
	assert_true(b._has_point(corner_local))
	var outside_local := c + (Vector2(-3, 50) - c) / 0.9
	assert_false(b._has_point(outside_local))
	b.scale = Vector2.ONE
	assert_true(b._has_point(Vector2(199, 99)))
	assert_false(b._has_point(Vector2(201, 50)))


func test_leaving_tree_resets_scale() -> void:
	var b := _btn(Vector2(200, 100), "확인", UiButton.ICON_LEFT, 34, "")
	b.button_down.emit()
	await wait_seconds(UiButton.PRESS_IN + 0.1)
	var parent := b.get_parent()
	parent.remove_child(b)
	assert_eq(b.scale, Vector2.ONE)
	parent.add_child(b)
	await wait_seconds(0.2)
	assert_eq(b.scale, Vector2.ONE, "트윈이 다시 줄이지 않는다")



func test_uikit_button_is_ui_button() -> void:
	var host := _host()
	var b := UiKit.button(host, Vector2(10, 20), Vector2(270, 100), "슬롯", 34, "slot", &"PrimaryButton")
	assert_true(b is UiButton)
	assert_null(b.icon)
	assert_eq((b as UiButton).icon_tex, UiKit.icon("slot"))
	assert_eq((b as UiButton).icon_layout, UiButton.ICON_LEFT)
	assert_eq(b.theme_type_variation, &"PrimaryButton")
	assert_eq(b.focus_mode, Control.FOCUS_NONE)
	assert_false(b.has_theme_constant_override("icon_max_width"))
	var top := UiKit.button(host, Vector2.ZERO, Vector2(200, 140), "상점", 28, "coin", &"", UiButton.ICON_TOP)
	assert_eq((top as UiButton).icon_layout, UiButton.ICON_TOP)
	var plain := UiKit.button(host, Vector2.ZERO, Vector2(200, 100), "확인")
	assert_true(plain is UiButton)
	assert_null((plain as UiButton).icon_tex)


func test_uikit_icon_button() -> void:
	var b := UiKit.icon_button(_host(), Vector2(5, 5), Vector2(100, 100), "coin")
	assert_true(b is UiButton)
	assert_eq((b as UiButton).icon_layout, UiButton.ICON_ONLY)
	assert_eq(b.text, "")
	assert_eq(b.position, Vector2(5, 5))
	assert_eq(b.size, Vector2(100, 100))
	assert_eq(b.focus_mode, Control.FOCUS_NONE)


func test_long_text_does_not_grow_button() -> void:
	# 최종 리뷰 I-1: 숨긴 기본 글자가 최소 크기를 키워 버튼이 넓어지면 안 된다 (글자를 줄여 맞춤)
	var b := _btn(Vector2(190, 100), "A VERY VERY VERY LONG LABEL")
	await wait_process_frames(2)
	assert_eq(b.size, Vector2(190, 100))
	assert_eq(b.layout_parts()["font_size"], UiButton.MIN_FONT)


func test_hidden_while_held_resets_scale() -> void:
	# 최종 리뷰 I-2: 누른 채 숨겨지면 button_up이 오지 않는다 → 다시 보일 때 줄어 있으면 안 된다
	var b := _btn(Vector2(200, 100), "확인", UiButton.ICON_LEFT, 34, "")
	b.button_down.emit()
	await wait_seconds(UiButton.PRESS_IN + 0.1)
	b.visible = false
	b.visible = true
	await wait_seconds(0.2)
	assert_eq(b.scale, Vector2.ONE)


func _mouse(at: Vector2, down: int) -> void:
	# down: 1 누름, 0 뗌, -1 움직임
	var ev: InputEvent
	if down < 0:
		ev = InputEventMouseMotion.new()
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	else:
		ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down == 1
	ev.position = at
	ev.global_position = at
	get_tree().root.push_input(ev)


func test_edge_press_is_not_cancelled_by_squish() -> void:
	# 55 리뷰 포인트 1 / 최종 리뷰 I-3: 가장자리를 누르고 (줄어든 뒤) 조금 움직여 떼도 눌림
	# 헤드리스 루트 창은 64×64라 입력이 버튼에 닿지 않는다 → 크기를 키운다
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1080, 1920)
	var b := _btn(Vector2(200, 100), "확인", UiButton.ICON_LEFT, 34, "")
	b.position = Vector2(100, 100)
	watch_signals(b)
	_mouse(Vector2(102, 102), 1)
	await wait_seconds(UiButton.PRESS_IN + 0.1)
	assert_lt(b.scale.x, 0.95, "눌러서 줄었다")
	_mouse(Vector2(103, 103), -1)
	_mouse(Vector2(103, 103), 0)
	await wait_process_frames(2)
	get_tree().root.size = old
	assert_signal_emit_count(b, "pressed", 1)


## 107 §1: 글자만 있는 버튼도 긴 글자에 커지지 않고 글자를 줄인다 (UiKit.button이 정한 크기에서 시작)
func test_plain_text_button_shrinks_font_not_button() -> void:
	var b := UiKit.button(_host(), Vector2.ZERO, Vector2(300, 100), "프리미엄 구매 ₩9,900", 34) as UiButton
	await wait_process_frames(2)
	assert_eq(b.size, Vector2(300, 100))
	var fs: int = b.layout_parts()["font_size"]
	assert_lt(fs, UiTheme.fs(34))
	assert_gte(fs, UiButton.MIN_FONT)
	assert_lte(_text_w(b, fs), _content(b).size.x)
	assert_eq(b.get_theme_font_size("font_size"), fs, "그리는 크기도 같다")
	b.text = "짧게"
	await wait_process_frames(2)
	assert_eq(b.layout_parts()["font_size"], UiTheme.fs(34), "짧아지면 원래 크기")
	assert_eq(b.get_theme_font_size("font_size"), UiTheme.fs(34))


## 107 §1: 만든 뒤 글자를 바꿔도(패스 탭 refresh) 그리는 크기가 칸에 맞는다
func test_plain_text_button_fits_text_set_later() -> void:
	var b := UiKit.button(_host(), Vector2.ZERO, Vector2(400, 110), "", 34) as UiButton
	await wait_process_frames(2)
	b.text = "프리미엄 구매 ₩9,900"
	await wait_process_frames(3)
	assert_eq(b.size, Vector2(400, 110))
	var fs := b.get_theme_font_size("font_size")
	assert_lte(_text_w(b, fs), _content(b).size.x, "그리는 크기 %d" % fs)
	# 버튼이 실제로 그리는 글자(모양 잡힌 글자)도 줄어든 크기여야 한다: clip을 잠깐 끄고 최소 폭으로 잰다
	b.clip_text = false
	var shaped := b.get_minimum_size().x
	b.clip_text = true
	assert_lte(shaped, b.size.x, "모양 잡힌 글자 폭")


## 232 §3-2: text_tint — 꺼진 버튼도 글자 색 = tint, 외곽선 = 켜진 색. 투명이면 테마 그대로
func test_text_tint_overrides_disabled_text() -> void:
	var b := _btn(Vector2(244, 100), "20", UiButton.ICON_LEFT, 40, "chip")
	b.disabled = true
	assert_eq(b.layout_parts()["text_color"], UiTheme.DISABLED_TEXT)
	assert_eq(b.layout_parts()["outline_color"], UiTheme.DISABLED_OUTLINE)
	b.text_tint = Color("ff5a4f")
	assert_eq(b.layout_parts()["text_color"], Color("ff5a4f"))
	assert_eq(b.layout_parts()["outline_color"], UiTheme.OUTLINE)
	b.text_tint = Color.TRANSPARENT
	b.disabled = false
	assert_eq(b.layout_parts()["text_color"], UiTheme.TEXT)
