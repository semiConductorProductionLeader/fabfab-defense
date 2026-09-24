extends GutTest
## 구현사항 33 §6: UI 테마


func test_shared_is_single_instance() -> void:
	assert_eq(UiTheme.shared(), UiTheme.shared())
	assert_eq(UiTheme.shared().default_font_size, 36)


func test_button_styles_are_chunky() -> void:
	var th := UiTheme.shared()
	for st in ["normal", "hover", "pressed", "disabled"]:
		assert_true(th.get_stylebox(st, "Button") is StyleBoxFlat, st)
	var normal: StyleBoxFlat = th.get_stylebox("normal", "Button")
	var pressed: StyleBoxFlat = th.get_stylebox("pressed", "Button")
	assert_lt(pressed.border_width_bottom, normal.border_width_bottom)
	assert_eq(normal.bg_color, UiTheme.BUTTON)


func test_primary_variation() -> void:
	var th := UiTheme.shared()
	assert_eq(th.get_type_variation_base("PrimaryButton"), &"Button")
	var sb: StyleBoxFlat = th.get_stylebox("normal", "PrimaryButton")
	assert_eq(sb.bg_color, UiTheme.PRIMARY)


func test_panel_box_has_border() -> void:
	var p := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), Color.RED)
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel")
	assert_eq(sb.border_width_top, 3)
	assert_eq(sb.corner_radius_top_left, 18)
	assert_eq(sb.bg_color, Color.RED)
	p.free()


func test_background_is_gradient() -> void:
	var bg := UiTheme.background(Vector2(1080, 1920))
	assert_true(bg.texture is GradientTexture2D)
	assert_eq(bg.size, Vector2(1080, 1920))
	bg.free()


func test_screens_use_shared_theme() -> void:
	var title := TitleScreen.new()
	assert_eq(title.theme, UiTheme.shared())
	title.free()
	var m: MatchScreen = autofree(MatchScreen.new())
	m.auto_process = false
	add_child(m)
	m.start()
	assert_eq(m.theme, UiTheme.shared())
