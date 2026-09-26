extends GutTest
## 구현사항 167 §2: 전투 탭 무대 아래 "반짝 팹" 간판


func _tab(h: float = 1580.0) -> BattleTab:
	var b := BattleTab.new()
	b.theme = UiTheme.shared()
	add_child_autofree(b)
	b.setup(null)
	b.size = Vector2(1080, h)
	return b


func test_sign_under_hero() -> void:
	for h in [1580.0, 2060.0]:
		var b := _tab(h)
		var s := b.fab_sign
		assert_not_null(s)
		assert_eq(s.size, Vector2(464, 128))
		assert_eq(s.position.x, 308.0, "가운데")
		assert_eq(s.position.y, b.hero.position.y + b.hero.size.y - FabSign.OVERLAP, "받침판 아래 꼭짓점을 조금 덮음 (H %s)" % h)
		assert_lte(s.position.y + s.size.y, b.random_button.position.y, "시작 버튼 위")
		assert_true(Rect2(0, 0, 1080, h).encloses(Rect2(s.position, s.size)))
		assert_eq(s.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		for c: Control in [s.label, s.badge, s.badge_glow]:
			assert_eq(c.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_sign_texture_and_text() -> void:
	var s := _tab().fab_sign
	assert_eq(s.board.texture.resource_path, FabSign.TEX_PATH)
	assert_eq(s.board.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(s.label.text, tr("FAB_NAME"))
	assert_eq(s.badge.texture.resource_path, FabSign.CHIP_PATH)


func test_sign_text_fits_three_languages() -> void:
	var prev := TranslationServer.get_locale()
	var seen := {}
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var s := _tab().fab_sign
		var l := s.label
		seen[l.text] = true
		var fs: int = l.get_theme_font_size(&"font_size")
		var w := l.get_theme_font(&"font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		assert_gte(fs, UiButton.MIN_FONT, loc)
		assert_lte(w, FabSign.TEXT_RECT.size.x + 0.01, "%s 글자 폭" % loc)
		assert_true(Rect2(Vector2.ZERO, s.size).encloses(Rect2(l.position, l.size)), loc)
	TranslationServer.set_locale(prev)
	assert_eq(seen.size(), 3, "세 언어를 정말 본다")


func test_badge_glow_pulses() -> void:
	var b := _tab()
	var s := b.fab_sign
	var seen: Array[float] = []
	for i in 9:
		b.advance(0.25)
		var a := s.badge_glow.modulate.a
		assert_between(a, 0.15 - 0.001, 0.6 + 0.001)
		seen.append(a)
	assert_gt(seen.max() - seen.min(), 0.3, "숨 쉬듯 바뀐다")
	assert_almost_eq(FabSign.glow_alpha(0.5), 0.6, 0.001, "주기 2초의 1/4에서 가장 밝음")
	assert_almost_eq(FabSign.glow_alpha(1.5), 0.15, 0.001)
	assert_eq((s.badge_glow.material as CanvasItemMaterial).blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)


func test_lobby_tall_screen_keeps_sign_under_hero() -> void:
	var b := _tab()
	b.size = Vector2(1080, 2060)
	assert_eq(b.fab_sign.position.y, b.hero.position.y + b.hero.size.y - FabSign.OVERLAP)
