extends GutTest
## 구현사항 57: 인게임 위 HUD — 아이콘 칩, 위험도 막대, 배속·메뉴 아이콘 버튼

var sim: Simulation
var hud: Hud


func before_each() -> void:
	sim = TestSim.make(7, true)
	WaveSystem.start_wave(sim.state, sim.defs, 1)
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	hud = Hud.new()
	host.add_child(hud)


func _chip_color(p: Panel) -> Color:
	var sb := p.get_theme_stylebox("panel")
	return sb.modulate_color if sb is StyleBoxTexture else sb.bg_color


## 칩 안 첫 아이콘 그림 이름
func _chip_icon(p: Panel) -> String:
	for c in p.get_children():
		if c is TextureRect and c.texture != null:
			return c.texture.resource_path.get_file().get_basename()
	return ""


func test_chips_have_icons() -> void:
	var chips := {hud.wave_chip: "wave", hud.time_chip: "clock", hud.fast_chip: "speed", hud.counter_chip: "enemy"}
	for chip in chips:
		assert_eq(UiTheme.kit_name(chip.get_theme_stylebox("panel")), "panel_cream")
		assert_eq(_chip_icon(chip), chips[chip])
		assert_eq(chip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "맵 누름을 막지 않는다")
	assert_eq(hud.wave_label.get_parent(), hud.wave_chip)
	assert_eq(hud.time_label.get_parent(), hud.time_chip)
	assert_eq(hud.fast_label.get_parent(), hud.fast_chip)
	assert_eq(hud.counter_label.get_parent(), hud.counter_chip)


func test_speed_and_menu_are_icon_buttons() -> void:
	assert_true(hud.speed_button is UiButton)
	var sp := hud.speed_button as UiButton
	assert_eq(sp.icon_tex, UiKit.icon("fast"))
	assert_eq(sp.icon_layout, UiButton.ICON_LEFT)
	var mn := hud.menu_button as UiButton
	assert_not_null(mn)
	assert_eq(mn.icon_tex, UiKit.icon("menu"))
	assert_eq(mn.icon_layout, UiButton.ICON_ONLY)
	assert_eq(mn.text, "")
	assert_eq(mn.tooltip_text, tr("MENU"))


func test_layout_fits_without_overlap() -> void:
	var items: Array[Control] = [hud.wave_chip, hud.time_chip, hud.fast_chip, hud.counter_chip, hud.speed_button, hud.menu_button]
	for i in items.size():
		var r := Rect2(items[i].position, items[i].size)
		assert_true(Rect2(Vector2.ZERO, hud.size).encloses(r), "HUD 안: %d" % i)
		assert_lt(r.end.y, hud.status_label.position.y, "재접속 줄 위: %d" % i)
		for j in range(i + 1, items.size()):
			assert_false(r.intersects(Rect2(items[j].position, items[j].size)), "%d·%d 겹침" % [i, j])


func test_refresh_values_and_gauge() -> void:
	sim.state.counter_limit = 100
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.wave_label.text, "1/%d" % sim.defs.rules.wave_count)
	assert_eq(hud.counter_fill.size.x, 0.0)
	for i in 40:
		TestSim.add_enemy(sim, "basic", 0, 0)
	hud.refresh(sim.state, sim.defs)
	var full := hud.counter_gauge.size.x
	assert_eq(hud.counter_fill.size.x, floorf(full * 0.4))
	assert_eq(hud.counter_fill.color, Hud.GAUGE_COLORS[0])
	for i in 45:
		TestSim.add_enemy(sim, "basic", 0, 0)
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_fill.color, Hud.GAUGE_COLORS[1], "80% 이상 주의")
	for i in 30:
		TestSim.add_enemy(sim, "basic", 0, 0)
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_fill.color, Hud.GAUGE_COLORS[2], "90% 이상 위험")
	assert_eq(hud.counter_fill.size.x, full, "한도를 넘어도 막대 밖으로 안 나감")


func test_zero_limit_gauge_is_empty() -> void:
	sim.state.counter_limit = 0
	TestSim.add_enemy(sim, "basic", 0, 0)
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_fill.size.x, 0.0)


func test_boss_wave_chip_colors() -> void:
	hud.refresh(sim.state, sim.defs)
	assert_eq(UiTheme.kit_name(hud.time_chip.get_theme_stylebox("panel")), "panel_cream")
	assert_false(hud.fast_chip.visible)
	WaveSystem.start_wave(sim.state, sim.defs, 10)
	sim.state.wave.elapsed = 20
	hud.refresh(sim.state, sim.defs)
	assert_eq(_chip_color(hud.time_chip), Hud.BOSS_CHIP)
	assert_eq(hud.time_label.modulate, Color.WHITE, "빨간 칩 위 글자는 흰색")
	assert_true(hud.fast_chip.visible)
	assert_eq(hud.fast_label.text, tr("TIME_SEC").format({"n": 59}))
	# 보통 웨이브로 돌아오면 원래대로
	WaveSystem.start_wave(sim.state, sim.defs, 11)
	hud.refresh(sim.state, sim.defs)
	assert_eq(UiTheme.kit_name(hud.time_chip.get_theme_stylebox("panel")), "panel_cream")
	assert_false(hud.fast_chip.visible)


## 크림 칩 위 카운터 글자: 보통 INK, 주의·위험은 진한 주황·빨강 (63 §4-4)
func test_counter_ink_on_cream() -> void:
	sim.state.counter_limit = 10
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_label.get_theme_color("font_color"), UiTheme.INK)
	assert_eq(hud.counter_label.modulate, Color.WHITE)
	for i in 8:
		TestSim.add_enemy(sim, "basic", 0, 0)
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_label.get_theme_color("font_color"), UiTheme.WARN_INK)
	TestSim.add_enemy(sim, "basic", 0, 0)
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_label.get_theme_color("font_color"), UiTheme.DANGER_INK)
	sim.state.enemies.clear()
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.counter_label.get_theme_color("font_color"), UiTheme.INK, "되돌림")


## 보스 빨간 칩 위 시간 글자는 흰색 (크림 테마를 뗀다)
func test_boss_chip_text_white() -> void:
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.time_label.get_theme_color("font_color"), UiTheme.INK)
	WaveSystem.start_wave(sim.state, sim.defs, 10)
	hud.refresh(sim.state, sim.defs)
	assert_eq(hud.time_label.get_theme_color("font_color"), UiTheme.TEXT)


## 105 §2: 글자가 커져도 보스 첫 "120초"·두 자리 웨이브가 칩 칸을 넘지 않는다
func test_time_and_wave_labels_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	WaveSystem.start_wave(sim.state, sim.defs, sim.defs.rules.wave_count)
	sim.state.wave.is_boss = true
	sim.state.wave.elapsed = 0
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		hud.refresh(sim.state, sim.defs)
		for pair in [[hud.time_label, 100.0], [hud.wave_label, 114.0]]:
			var l: Label = pair[0]
			var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			assert_eq(l.size.x, pair[1], "%s: 칸이 늘지 않음" % loc)
			assert_lte(w, l.size.x, "%s: %s" % [loc, l.text])
	TranslationServer.set_locale(prev)
