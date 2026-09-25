extends GutTest
## 구현사항 33 §6, 39 §3: UI 테마 (픽셀 스킨)


func test_shared_is_single_instance() -> void:
	assert_eq(UiTheme.shared(), UiTheme.shared())
	assert_eq(UiTheme.shared().default_font_size, 36)


func test_button_styles_use_pixel_skin() -> void:
	# 39 §3-3: 모든 버튼 상태가 PixelLab 9분할 스킨
	var th := UiTheme.shared()
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb = th.get_stylebox(st, "Button")
		assert_true(sb is StyleBoxTexture, st)
		if sb is StyleBoxTexture:
			assert_eq(sb.texture.resource_path, UiTheme.SKIN_PATH, st)
			assert_eq(sb.texture_margin_left, float(UiTheme.SKIN_MARGIN_SIDE), st)
			assert_eq(sb.texture_margin_right, float(UiTheme.SKIN_MARGIN_SIDE), st)
			assert_eq(sb.texture_margin_top, float(UiTheme.SKIN_MARGIN_TOP), st)
			assert_eq(sb.texture_margin_bottom, float(UiTheme.SKIN_MARGIN_BOTTOM), st)


func test_button_colors_and_press() -> void:
	var th := UiTheme.shared()
	var normal = th.get_stylebox("normal", "Button")
	var pressed = th.get_stylebox("pressed", "Button")
	assert_true(normal is StyleBoxTexture and pressed is StyleBoxTexture)
	if not (normal is StyleBoxTexture and pressed is StyleBoxTexture):
		return
	assert_eq(normal.modulate_color, UiTheme.BUTTON)
	# 눌림 = 글자가 내려가고, 색이 강조색(노랑) 쪽으로
	assert_gt(pressed.content_margin_top, normal.content_margin_top)
	assert_lt(pressed.content_margin_bottom, normal.content_margin_bottom)
	assert_lt(_dist(pressed.modulate_color, UiTheme.ACCENT), _dist(normal.modulate_color, UiTheme.ACCENT))
	# 노란 버튼 위 노란 글자는 안 보인다 → 눌림 글자는 흰색
	assert_eq(th.get_color("font_pressed_color", "Button"), UiTheme.TEXT)


func test_primary_variation() -> void:
	var th := UiTheme.shared()
	assert_eq(th.get_type_variation_base("PrimaryButton"), &"Button")
	var sb = th.get_stylebox("normal", "PrimaryButton")
	assert_true(sb is StyleBoxTexture)
	if sb is StyleBoxTexture:
		assert_eq(sb.modulate_color, UiTheme.PRIMARY)


func test_panel_uses_skin_and_color() -> void:
	var p := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), Color.RED)
	var sb = p.get_theme_stylebox("panel")
	assert_true(sb is StyleBoxTexture)
	if sb is StyleBoxTexture:
		assert_eq(sb.modulate_color, Color.RED)
	UiKit.set_panel_color(p, Color.BLUE)
	assert_eq(p.get_theme_stylebox("panel").modulate_color, Color.BLUE)
	p.free()


func test_panels_do_not_share_style() -> void:
	# 한 패널 색을 바꿔도 다른 패널은 그대로 (보관함 칸·레시피 칸)
	var a := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), Color.RED)
	var b := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), Color.RED)
	UiKit.set_panel_color(a, Color.BLUE)
	assert_eq(b.get_theme_stylebox("panel").modulate_color, Color.RED)
	a.free()
	b.free()


func test_skin_box_falls_back_without_texture() -> void:
	# 39 §1: 텍스처가 없으면 StyleBoxFlat
	var sb := UiTheme.skin_box(Color.RED, "res://assets/sprites/ui/skin/missing.png")
	assert_true(sb is StyleBoxFlat)
	if sb is StyleBoxFlat:
		assert_eq(sb.bg_color, Color.RED)


func _dist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func test_background_is_gradient() -> void:
	var bg := UiTheme.background(Vector2(1080, 1920))
	assert_true(bg.texture is GradientTexture2D)
	assert_eq(bg.size, Vector2(1080, 1920))
	bg.free()


func test_art_background() -> void:
	var bg: TextureRect = autofree(UiTheme.art_background(UiTheme.TITLE_BG, Vector2(1080, 1920)))
	assert_eq(bg.texture.resource_path, UiTheme.TITLE_BG)
	assert_eq(bg.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	assert_eq(bg.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(bg.size, Vector2(1080, 1920))
	assert_eq(bg.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var none: TextureRect = autofree(UiTheme.art_background("res://nope.png", Vector2(1080, 1920)))
	assert_true(none.texture is GradientTexture2D, "없으면 그라데이션")


func test_card_color_is_translucent_panel() -> void:
	assert_lt(UiTheme.CARD.a, 1.0)
	assert_eq(Color(UiTheme.CARD, 1.0), UiTheme.PANEL)


func test_screens_use_shared_theme() -> void:
	var title := TitleScreen.new()
	assert_eq(title.theme, UiTheme.shared())
	title.free()
	var m: MatchScreen = autofree(MatchScreen.new())
	m.auto_process = false
	add_child(m)
	m.start()
	assert_eq(m.theme, UiTheme.shared())


## 39 §3-4: 코드에 박혀 있던 어두운 패널 색 대신 테마 색
func test_panels_use_theme_colors() -> void:
	var hud: Hud = autofree(Hud.new())
	assert_eq(hud.get_child(0).get_theme_stylebox("panel").modulate_color, UiTheme.PANEL)
	var bench: BenchBar = autofree(BenchBar.new())
	bench.build(5)
	assert_eq(bench.get_child(0).get_theme_stylebox("panel").modulate_color, UiTheme.SLOT)


func test_disabled_button_is_desaturated() -> void:
	# 55 §3: 꺼진 버튼은 색이 빠져 켜진 버튼과 확실히 다르다
	var th := UiTheme.shared()
	for t in ["Button", "PrimaryButton"]:
		var normal = th.get_stylebox("normal", t)
		var off = th.get_stylebox("disabled", t)
		assert_true(normal is StyleBoxTexture and off is StyleBoxTexture, t)
		if normal is StyleBoxTexture and off is StyleBoxTexture:
			assert_lt(off.modulate_color.s, normal.modulate_color.s * 0.5, t)
			assert_lt(off.modulate_color.v, normal.modulate_color.v, t)
