extends GutTest
## 구현사항 203 §2: 공통 남색 금속판 알약 (10f 로비 알약 199 §2-2와 같은 모양)

var host: Control


func before_each() -> void:
	host = Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)


func test_pill_style_matches_lobby() -> void:
	var p := MetalPill.make(host, Vector2(10, 20), Vector2(200, 72))
	assert_eq(p.get_parent(), host)
	assert_eq(p.position, Vector2(10, 20))
	assert_eq(p.size, Vector2(200, 72))
	assert_eq(p.mouse_filter, Control.MOUSE_FILTER_IGNORE, "누름 무시")
	assert_eq(p.pivot_offset, Vector2(100, 36))
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(sb)
	assert_eq(sb.bg_color, Color("1c2541", 0.88))
	assert_eq(sb.bg_color, MetalPill.BG)
	assert_eq(sb.border_color, Color("0b0e1c"))
	assert_eq(sb.border_width_left, 4)
	assert_eq(sb.corner_radius_top_left, 36, "완전히 둥긂")
	assert_eq(sb.shadow_color, Color(0, 0, 0, 0.35))
	assert_eq(sb.shadow_offset, Vector2(0, 6))
	assert_eq(MetalPill.bg_of(p), MetalPill.BG)


func test_gloss_line() -> void:
	var p := MetalPill.make(host, Vector2.ZERO, Vector2(200, 72), MetalPill.BG, 50.0)
	var g := p.get_child(0) as Panel
	assert_not_null(g)
	assert_eq(g.position, Vector2(50, 7))
	assert_eq(g.size, Vector2(200 - 50 - 18, 12))
	assert_eq((g.get_theme_stylebox("panel") as StyleBoxFlat).bg_color, Color(1, 1, 1, 0.14))
	assert_eq(g.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_icon_overhangs_left() -> void:
	var p := MetalPill.make(host, Vector2(100, 0), Vector2(200, 72))
	var t := MetalPill.icon(p, "coin", 88, 30)
	assert_eq(t.get_parent(), p, "알약의 자식")
	assert_eq(t.texture, UiKit.icon("coin"))
	assert_eq(t.size, Vector2(88, 88))
	assert_eq(t.position, Vector2(-30, -8), "왼쪽 30, 위아래 8 튀어나옴")
	assert_eq(t.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(t.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_label_is_white_bold() -> void:
	var p := MetalPill.make(host, Vector2.ZERO, Vector2(200, 72))
	var l := MetalPill.label(p, Vector2(50, 0), Vector2(130, 72), 44)
	assert_eq(l.get_parent(), p)
	assert_eq(l.theme_type_variation, &"ButtonLabel")
	assert_eq(l.get_theme_color("font_color"), UiTheme.TEXT, "흰 글자 (크림 위 글자 아님)")
	assert_eq(l.get_theme_constant("outline_size"), UiTheme.BTN_OUTLINE_SIZE)
	assert_eq(l.get_theme_font_size("font_size"), UiTheme.fs(44))
	assert_eq(l.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT)


func test_set_bg() -> void:
	var p := MetalPill.make(host, Vector2.ZERO, Vector2(200, 72))
	MetalPill.set_bg(p, Color.RED)
	assert_eq(MetalPill.bg_of(p), Color.RED)
	MetalPill.set_bg(p, MetalPill.BG)
	assert_eq(MetalPill.bg_of(p), MetalPill.BG)
