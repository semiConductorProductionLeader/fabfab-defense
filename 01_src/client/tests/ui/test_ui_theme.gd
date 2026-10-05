extends GutTest
## 구현사항 33 §6, 39 §3: UI 테마 (픽셀 스킨)


func test_shared_is_single_instance() -> void:
	assert_eq(UiTheme.shared(), UiTheme.shared())
	assert_eq(UiTheme.shared().default_font_size, UiTheme.fs(36))  # 105 §2


## 63 §4-2: 버튼 종류마다 색별 PixelLab 스킨, 눌림·켜진 토글 = 노랑, 꺼짐 = 회색
func test_button_kits() -> void:
	var th := UiTheme.shared()
	assert_eq(UiTheme.BUTTON_KITS.size(), 6)
	for t: String in UiTheme.BUTTON_KITS:
		if t != "Button":
			assert_eq(th.get_type_variation_base(t), &"Button", t)
		var normal = th.get_stylebox("normal", t)
		var pressed = th.get_stylebox("pressed", t)
		assert_true(normal is StyleBoxTexture and pressed is StyleBoxTexture, t)
		if not (normal is StyleBoxTexture and pressed is StyleBoxTexture):
			continue
		assert_eq(UiTheme.kit_name(normal), UiTheme.BUTTON_KITS[t], t)
		assert_eq(UiTheme.kit_name(th.get_stylebox("hover", t)), UiTheme.BUTTON_KITS[t], t)
		# 159 §3: 켜진 토글(테마 눌림) = 노란 눌린 젤리, 꺼짐 = 납작한 회색 (btn_off)
		assert_eq(UiTheme.kit_name(pressed), "btn_yellow_down", t)
		assert_eq(UiTheme.kit_name(th.get_stylebox("hover_pressed", t)), "btn_yellow_down", t)
		var off = th.get_stylebox("disabled", t)
		assert_eq(UiTheme.kit_name(off), "btn_off", t)
		assert_eq(pressed.content_margin_top, normal.content_margin_top + UiTheme.PRESS_SHIFT, t)
		assert_eq(pressed.content_margin_bottom, normal.content_margin_bottom - UiTheme.PRESS_SHIFT, t)
		assert_eq(off.content_margin_top, normal.content_margin_top + UiTheme.PRESS_SHIFT, t)
		assert_eq(off.content_margin_bottom, normal.content_margin_bottom - UiTheme.PRESS_SHIFT, t)
	assert_eq(th.get_color("font_pressed_color", "Button"), UiTheme.TEXT)


## 159 §2: 버튼 색마다 눌린 그림(_down)이 있고, 면이 PRESS_SHIFT만큼 내려간 모양 (위 여백 +, 아래 여백 −, 크기 같음)
func test_jelly_down_kits() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UiTheme.KIT_DIR + "kit.json"))
	for k: String in UiTheme.BUTTON_KITS.values() + ["btn_yellow", "btn_grey"]:
		var d := k + "_down"
		assert_true(m.has(d), d)
		if not m.has(d):
			continue
		assert_eq(int(m[d]["top"]) - int(m[k]["top"]), UiTheme.PRESS_SHIFT, d)
		assert_eq(int(m[k]["bottom"]) - int(m[d]["bottom"]), UiTheme.PRESS_SHIFT, d)
		var a: Texture2D = load(UiTheme.KIT_DIR + k + ".png")
		var b: Texture2D = load(UiTheme.KIT_DIR + d + ".png")
		assert_eq(a.get_size(), b.get_size(), d)
		var normal := UiTheme.kit_box(k, Color.RED)
		var down := UiTheme.press_box(normal)
		assert_eq(UiTheme.kit_name(down), d)
		if down != null:
			assert_eq(down.content_margin_top, normal.content_margin_top + UiTheme.PRESS_SHIFT, d)
			assert_eq(down.content_margin_bottom, normal.content_margin_bottom - UiTheme.PRESS_SHIFT, d)
			assert_eq(down.content_margin_left, normal.content_margin_left, d)
	assert_null(UiTheme.press_box(UiTheme.kit_box("missing_kit", Color.RED)), "그림이 없으면 없음 (테마 눌림 그대로)")
	assert_null(UiTheme.press_box(UiTheme.kit_box("panel_cream", Color.RED)), "눌린 그림이 없는 스킨")


## 159 §4: 버튼 글자 굵은 외곽선 + 아래 그림자. 버튼 속 라벨(ButtonLabel)도 같게
func test_button_text_outline_and_shadow() -> void:
	var th := UiTheme.shared()
	assert_gt(UiTheme.BTN_OUTLINE_SIZE, UiTheme.OUTLINE_SIZE)
	assert_eq(th.get_constant("outline_size", "Button"), UiTheme.BTN_OUTLINE_SIZE)
	assert_eq(th.get_type_variation_base(&"ButtonLabel"), &"Label")
	assert_eq(th.get_constant("outline_size", "ButtonLabel"), UiTheme.BTN_OUTLINE_SIZE)
	assert_gt(th.get_constant("shadow_offset_y", "ButtonLabel"), 0)
	assert_gt(th.get_color("font_shadow_color", "ButtonLabel").a, 0.5)
	var host := Control.new()
	host.theme = th
	add_child_autofree(host)
	var b := UiKit.button(host, Vector2.ZERO, Vector2(300, 120), "Hi")
	var l := UiKit.label(b, Vector2.ZERO, Vector2(100, 50))
	assert_eq(l.theme_type_variation, &"ButtonLabel")
	assert_eq(l.get_theme_constant("outline_size"), UiTheme.BTN_OUTLINE_SIZE)
	var out := UiKit.label(host, Vector2.ZERO, Vector2(100, 50))
	assert_eq(out.theme_type_variation, &"", "버튼 밖 라벨은 그대로")


## 63 §3-2: 텍스처 여백 = kit.json
func test_kit_box_margins_from_json() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UiTheme.KIT_DIR + "kit.json"))
	for n: String in m:
		var sb = UiTheme.kit_box(n, Color.RED)
		assert_true(sb is StyleBoxTexture, n)
		if sb is StyleBoxTexture:
			assert_eq(sb.texture_margin_left, float(m[n]["side"]), n)
			assert_eq(sb.texture_margin_right, float(m[n]["side"]), n)
			assert_eq(sb.texture_margin_top, float(m[n]["top"]), n)
			assert_eq(sb.texture_margin_bottom, float(m[n]["bottom"]), n)
			# 159 §2: 젤리 버튼은 내용 아래 여백(content_bottom)을 따로 둔다 (턱 위까지)
			assert_eq(sb.content_margin_bottom, float(m[n].get("content_bottom", m[n]["bottom"])), n)
			assert_eq(sb.modulate_color, Color.WHITE, n)
	var none := UiTheme.kit_box("missing_kit", Color.RED)
	assert_true(none is StyleBoxFlat, "그림이 없으면 대신 그림")
	if none is StyleBoxFlat:
		assert_eq(none.bg_color, Color.RED)
	assert_eq(UiTheme.kit_name(none), "")


## 63 §4-2 리뷰 포인트 3: 가장 낮은 버튼(60)에서도 노란 눌림 내용 칸이 음수가 아님
func test_pressed_content_fits_short_button() -> void:
	var sb = UiTheme.shared().get_stylebox("pressed", "Button")
	assert_gt(60.0 - sb.content_margin_top - sb.content_margin_bottom, 0.0)


func test_panel_uses_skin_and_color() -> void:
	var p := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), Color.RED)
	var sb = p.get_theme_stylebox("panel")
	assert_true(sb is StyleBoxTexture)
	if sb is StyleBoxTexture:
		assert_eq(sb.modulate_color, Color.RED)
		assert_eq(sb.texture.resource_path, UiTheme.SKIN_PATH)
	UiKit.set_panel_color(p, Color.BLUE)
	assert_eq(p.get_theme_stylebox("panel").modulate_color, Color.BLUE)
	p.free()


## 63 §4-3: 역할 색 → 스킨
func test_role_colors_use_kit() -> void:
	var cases := [[UiTheme.PANEL, "panel_mint", Color.WHITE, false], [UiTheme.SLOT, "panel_cream", Color.WHITE, true],
		[UiTheme.WINDOW, "panel_cream", Color.WHITE, true], [UiTheme.CARD, "panel_cream", Color(1, 1, 1, 0.92), true]]
	for c in cases:
		var p := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), c[0])
		var sb = p.get_theme_stylebox("panel")
		assert_eq(UiTheme.kit_name(sb), c[1], str(c[0]))
		assert_eq(sb.modulate_color, c[2], str(c[0]))
		assert_eq(p.theme == UiTheme.on_cream(), c[3], str(c[0]))
		p.free()


## 63 §4-3: 역할 ↔ 곱하기 바꿔 끼우기, 칩마다 따로
func test_set_panel_color_swaps_role_and_tint() -> void:
	var a := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), UiTheme.SLOT)
	var b := UiKit.panel(self, Vector2.ZERO, Vector2(100, 100), UiTheme.SLOT)
	UiKit.set_panel_color(a, Color.BLUE)
	assert_eq(a.get_theme_stylebox("panel").texture.resource_path, UiTheme.SKIN_PATH)
	assert_eq(a.get_theme_stylebox("panel").modulate_color, Color.BLUE)
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("panel")), "panel_cream", "다른 칩은 그대로")
	assert_eq(b.get_theme_stylebox("panel").modulate_color, Color.WHITE)
	UiKit.set_panel_color(a, UiTheme.SLOT)
	assert_eq(UiTheme.kit_name(a.get_theme_stylebox("panel")), "panel_cream")
	assert_eq(a.theme, UiTheme.on_cream())
	UiKit.set_panel_color(a, UiTheme.PANEL)
	assert_eq(UiTheme.kit_name(a.get_theme_stylebox("panel")), "panel_mint")
	assert_null(a.theme)
	a.free()
	b.free()


## 63 §4-3: 크림 패널 안 글자는 진한 남색·외곽선 없음, 버튼은 그대로 (리뷰 포인트 1)
func test_cream_panel_label_and_button() -> void:
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	var p := UiKit.panel(host, Vector2.ZERO, Vector2(400, 400), UiTheme.WINDOW)
	var l := UiKit.label(p, Vector2.ZERO, Vector2(100, 50))
	var b := UiKit.button(p, Vector2(0, 100), Vector2(200, 100), "Hi")
	assert_eq(l.get_theme_color("font_color"), UiTheme.INK)
	assert_eq(l.get_theme_constant("outline_size"), 0)
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("normal")), "btn_blue")
	# 159 §4: 버튼 글자는 UiButton이 직접 그린다 (흰 글자 그대로)
	assert_eq((b as UiButton).layout_parts()["text_color"], UiTheme.TEXT)
	var out := UiKit.label(host, Vector2.ZERO, Vector2(100, 50))
	assert_eq(out.get_theme_color("font_color"), UiTheme.TEXT, "크림 밖은 그대로")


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


func test_screens_use_shared_theme() -> void:
	var title := TitleScreen.new()
	assert_eq(title.theme, UiTheme.shared())
	title.free()
	var m: MatchScreen = autofree(MatchScreen.new())
	m.auto_process = false
	add_child(m)
	m.start()
	assert_eq(m.theme, UiTheme.shared())


## 63 §4-3: HUD 바탕 민트, 보관함 빈 칸 크림, 오버레이 창 크림
func test_panels_use_kit_roles() -> void:
	var hud: Hud = autofree(Hud.new())
	assert_eq(UiTheme.kit_name(hud.get_child(0).get_theme_stylebox("panel")), "panel_mint")
	var bench: BenchBar = autofree(BenchBar.new())
	bench.build(5)
	# 203 §6: 빈 보관함 칸은 크림 대신 짙은 강철 트레이 (곱하기 스킨)
	assert_eq(UiTheme.kit_name(bench.get_child(0).get_theme_stylebox("panel")), "")
	assert_eq(bench.slot_color(0), BenchBar.TRAY)
	var o: Overlay = autofree(UpgradeOverlay.new())
	assert_eq(UiTheme.kit_name(o.panel.get_theme_stylebox("panel")), "panel_cream")
	assert_eq(o.panel.theme, UiTheme.on_cream())




## 리뷰 I-3: kit.json이 없으면 크림 역할은 밝은 크림 상자 (INK 글자가 읽힘), 매번 새로 만들지 않음
func test_role_fallback_without_kit() -> void:
	var saved = UiTheme._kit_margins
	UiTheme._kit_margins = {}
	var root := Control.new()
	add_child_autofree(root)
	var p := UiKit.panel(root, Vector2.ZERO, Vector2(100, 100), UiTheme.SLOT)
	var sb := p.get_theme_stylebox("panel")
	assert_true(sb is StyleBoxFlat)
	if sb is StyleBoxFlat:
		assert_eq(sb.bg_color, UiTheme.WINDOW)
	UiKit.set_panel_color(p, UiTheme.SLOT)
	assert_same(p.get_theme_stylebox("panel"), sb, "같은 역할이면 스타일 그대로")
	UiKit.set_panel_color(p, Color.RED)
	assert_null(p.theme)
	UiKit.set_panel_color(p, UiTheme.SLOT)
	assert_eq(p.theme, UiTheme.on_cream())
	UiTheme._kit_margins = saved


## 69 §4: 크림 위 버튼 속 라벨은 흰 글자 + 외곽선
func test_label_inside_button_uses_shared_theme() -> void:
	var p := UiKit.panel(self, Vector2.ZERO, Vector2(400, 400), UiTheme.WINDOW)
	autofree(p)
	var b := UiKit.button(p, Vector2(10, 10), Vector2(200, 200))
	var in_btn := UiKit.label(b, Vector2.ZERO, Vector2(200, 60))
	var on_panel := UiKit.label(p, Vector2(0, 300), Vector2(200, 60))
	assert_eq(in_btn.theme, UiTheme.shared())
	assert_eq(in_btn.get_theme_color("font_color"), UiTheme.TEXT)
	assert_eq(on_panel.get_theme_color("font_color"), UiTheme.INK)
	assert_null(on_panel.theme)


## 69 §4: 등급 글자 = 등급 색 + 외곽선 (크림 테마의 외곽선 0을 덮는다)
func test_grade_text_outline() -> void:
	var p := UiKit.panel(self, Vector2.ZERO, Vector2(400, 400), UiTheme.WINDOW)
	autofree(p)
	var l := UiKit.label(p, Vector2.ZERO, Vector2(200, 60))
	UiKit.grade_text(l, 3)
	assert_eq(l.get_theme_color("font_color"), ViewPalette.grade_color(3))
	assert_eq(l.get_theme_constant("outline_size"), UiTheme.OUTLINE_SIZE)
	assert_eq(l.get_theme_color("font_outline_color"), UiTheme.OUTLINE)


## 105 §2: 모든 글자 1.1배
func test_text_scale() -> void:
	assert_eq(UiTheme.TEXT_SCALE, 1.3)
	assert_eq(UiTheme.fs(40), 52)
	assert_eq(UiTheme.fs(36), 47)
	assert_eq(UiTheme.shared().default_font_size, UiTheme.fs(36))
	var root := Control.new()
	add_child_autofree(root)
	var l := UiKit.label(root, Vector2.ZERO, Vector2(400, 60), 40)
	assert_eq(l.get_theme_font_size("font_size"), UiTheme.fs(40))
	var b := UiKit.button(root, Vector2.ZERO, Vector2(400, 100), "x", 36)
	assert_eq(b.get_theme_font_size("font_size"), UiTheme.fs(36))
	var t := Toast.new()
	root.add_child(t)
	assert_eq(t.text_label.get_theme_font_size("font_size"), UiTheme.fs(38))


## 105 §2: UiKit.fit — fs(base)에서 시작, 칸에 안 맞으면 줄이되 MIN_FONT 밑으로는 안 간다, 칸은 늘지 않는다
func test_fit_shrinks_to_floor() -> void:
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	var l := UiKit.label(host, Vector2.ZERO, Vector2(200, 60), 30)
	l.text = "12"
	UiKit.fit(l, 30)
	assert_eq(l.get_theme_font_size("font_size"), UiTheme.fs(30))
	l.text = "아주 아주 긴 글자가 칸을 넘친다"
	UiKit.fit(l, 30)
	assert_eq(l.get_theme_font_size("font_size"), UiButton.MIN_FONT)
	assert_eq(l.size.x, 200.0)
	l.text = "12"
	UiKit.fit(l, 30)
	assert_eq(l.get_theme_font_size("font_size"), UiTheme.fs(30), "짧아지면 다시 커진다")


## 107 §2: 등급 글자 색 = 유닛 칸 바탕 (등급마다 버튼 스킨 하나)
func test_grade_colors_match_grade_kits() -> void:
	var want := ["btn_grey", "btn_green", "btn_blue", "btn_purple", "btn_orange"]
	var cols := [Color("9fb5c0"), Color("8fd91d"), Color("56a4e6"), Color("b564da"), Color("ef9b37")]
	assert_eq(UiTheme.GRADE_KITS, want)
	for g in 5:
		assert_eq(UiTheme.kit_name(UiTheme.grade_box(g)), want[g])
		assert_eq(ViewPalette.grade_color(g), cols[g])
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	var b := UiKit.button(host, Vector2.ZERO, Vector2(200, 200))
	UiKit.grade_card(b, 3)
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("normal")), "btn_purple")
	assert_eq(UiTheme.kit_name(b.get_theme_stylebox("hover")), "btn_purple")
	var p := UiKit.panel(host, Vector2.ZERO, Vector2(100, 100), UiTheme.PANEL)
	UiKit.grade_panel(p, 1)
	assert_eq(UiTheme.kit_name(p.get_theme_stylebox("panel")), "btn_green")


## 107 §1: 첫 fit 전에 긴 글자를 넣어 라벨이 커져도, fit은 만들 때의 칸 폭에 맞춘다
func test_fit_uses_box_width_even_after_grow() -> void:
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	var l := UiKit.label(host, Vector2.ZERO, Vector2(120, 60), 40)
	l.text = "아주 긴 글자가 칸을 넘친다"
	UiKit.fit(l, 40)
	assert_eq(l.size.x, 120.0)
	assert_lt(l.get_theme_font_size("font_size"), UiTheme.fs(40))


## 109 §3: 막대 스킨 위·아래 여백 합이 막대 높이보다 작다
func test_bar_skins_fit_bar_height() -> void:
	for n in ["bar_track", "bar_green", "bar_blue"]:
		var sb := UiTheme.kit_box(n, Color.RED)
		assert_eq(UiTheme.kit_name(sb), n)
		var tb := sb as StyleBoxTexture
		assert_lt(tb.texture_margin_top + tb.texture_margin_bottom, UnitsTab.BAR.y, n)


## 긴 토스트 글은 줄을 바꿔 칸 안에 들어간다 (업데이트 안내가 한 줄로 잘리던 것)
func test_toast_long_text_wraps_and_grows() -> void:
	var t := Toast.new()
	add_child_autofree(t)
	var mid := t.position.y + t.size.y / 2.0
	t.show_text("짧은 글")
	assert_eq(t.size.y, 100.0, "짧은 글은 그대로")
	t.show_text(TranslationServer.translate("UPDATE_REQUIRED") + " " + TranslationServer.translate("UPDATE_REQUIRED"))
	assert_eq(t.text_label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	assert_gt(t.size.y, 100.0, "긴 글은 칸이 커진다")
	assert_true(t.text_label.get_line_count() >= 2, "여러 줄")
	assert_almost_eq(t.position.y + t.size.y / 2.0, mid, 0.5, "가운데 자리는 그대로")
	assert_eq(t.text_label.size, t.size)
