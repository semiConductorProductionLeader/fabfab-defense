extends GutTest
## 구현사항 59 §3: 아래 버튼 줄 — 코인 칩, 이모트·구역 아이콘 버튼, 구역별 코인 칩

var sim: Simulation
var bar: ActionBar


func before_each() -> void:
	sim = TestSim.make(7, true)
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	bar = ActionBar.new()
	host.add_child(bar)


func _kit(p: Panel) -> String:
	return UiTheme.kit_name(p.get_theme_stylebox("panel"))


func _color(p: Panel) -> Color:
	var sb := p.get_theme_stylebox("panel")
	return sb.modulate_color if sb is StyleBoxTexture else sb.bg_color


func _icon_of(p: Control) -> String:
	for c in p.get_children():
		if c is TextureRect and c.texture != null:
			return c.texture.resource_path.get_file().get_basename()
	return ""


func test_coin_chip() -> void:
	assert_eq(_kit(bar.coin_chip), "panel_cream")
	assert_eq(_icon_of(bar.coin_chip), "coin")
	assert_eq(bar.coin_label.get_parent(), bar.coin_chip)
	assert_eq(bar.coin_chip.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_emote_and_zone_buttons_use_icons() -> void:
	var e := bar.emote_button as UiButton
	assert_not_null(e)
	assert_eq(e.icon_tex, UiKit.icon("emote"))
	assert_eq(e.icon_layout, UiButton.ICON_ONLY)
	assert_eq(e.text, "")
	var z := bar.zone_button as UiButton
	assert_eq(z.icon_tex, UiKit.icon("zone"))
	assert_eq(z.icon_layout, UiButton.ICON_LEFT)


func test_zone_chips_follow_active_zone() -> void:
	sim.state.players[0].coins = 25
	sim.state.players[1].coins = 130
	var zones: Array[int] = [0, 1]
	bar.refresh(sim.state, sim.defs, 0, zones)
	assert_true(bar.zone_button.visible)
	assert_eq(bar.zone_chips.size(), 2)
	for k in 2:
		assert_true(bar.zone_chips[k].visible, str(k))
		assert_eq(bar.zone_chips[k].mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(_icon_of(bar.zone_chips[k]), "coin")
	assert_string_contains(bar.zone_labels[0].text, "25")
	assert_string_contains(bar.zone_labels[0].text, tr("ZONE").format({"n": 1}))
	assert_string_contains(bar.zone_labels[1].text, "130")
	assert_eq(_color(bar.zone_chips[0]), ActionBar.ZONE_ACTIVE)
	assert_eq(_kit(bar.zone_chips[1]), "panel_cream")
	bar.refresh(sim.state, sim.defs, 1, zones)
	assert_eq(_kit(bar.zone_chips[0]), "panel_cream")
	assert_eq(_color(bar.zone_chips[1]), ActionBar.ZONE_ACTIVE, "강조가 지금 구역으로 옮김")


func test_zone_active_color_matches_theme() -> void:
	var want := UiTheme.PRIMARY.darkened(0.25)
	assert_almost_eq(ActionBar.ZONE_ACTIVE.r, want.r, 0.001)
	assert_almost_eq(ActionBar.ZONE_ACTIVE.g, want.g, 0.001)
	assert_almost_eq(ActionBar.ZONE_ACTIVE.b, want.b, 0.001)


func test_single_zone_hides_zone_row() -> void:
	var zones: Array[int] = [0]
	bar.refresh(sim.state, sim.defs, 0, zones)
	assert_false(bar.zone_button.visible)
	for c in bar.zone_chips:
		assert_false(c.visible)


func test_layout_fits_without_overlap() -> void:
	var items: Array[Control] = [bar.coin_chip, bar.slot_button, bar.recipe_button, bar.upgrade_button,
		bar.emote_button, bar.zone_button]
	items.append_array(bar.zone_chips)
	for i in items.size():
		var r := Rect2(items[i].position, items[i].size)
		assert_true(Rect2(Vector2.ZERO, bar.size).encloses(r), "안: %d" % i)
		for j in range(i + 1, items.size()):
			assert_false(r.intersects(Rect2(items[j].position, items[j].size)), "%d·%d 겹침" % [i, j])


func test_big_numbers_fit_chips() -> void:
	# 59 리뷰 포인트 2
	var prev := TranslationServer.get_locale()
	sim.state.players[0].coins = 9999
	sim.state.players[1].coins = 9999
	var zones: Array[int] = [0, 1]
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		bar.refresh(sim.state, sim.defs, 0, zones)
		assert_lte(bar.coin_label.get_minimum_size().x, bar.coin_label.size.x, loc)
		for l in bar.zone_labels:
			assert_lte(l.get_minimum_size().x, l.size.x, "%s %s" % [loc, l.text])
			assert_lte(l.position.x + l.size.x, l.get_parent().size.x, loc)
	TranslationServer.set_locale(prev)
