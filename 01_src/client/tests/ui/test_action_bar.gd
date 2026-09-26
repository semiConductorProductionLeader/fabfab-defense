extends GutTest
## 구현사항 59 §3·67 §2: 아래 버튼 줄 — 코인 칩, 크고 네모난 색 행동 버튼 넷, 구역 버튼·구역별 코인 칩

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
	# 191 §3-1: 다른 행동 버튼처럼 그림 위·이름 아래
	assert_eq(e.icon_layout, UiButton.ICON_TOP)
	assert_eq(e.text, tr("EMOTE"))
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
		var cl := bar.coin_label
		assert_lte(cl.get_theme_font("font").get_string_size(cl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cl.get_theme_font_size("font_size")).x, cl.size.x, loc)
		assert_eq(cl.size.x, 128.0, "칸이 늘지 않음")
		for l in bar.zone_labels:
			assert_lte(l.get_minimum_size().x, l.size.x, "%s %s" % [loc, l.text])
			assert_lte(l.position.x + l.size.x, l.get_parent().size.x, loc)
	TranslationServer.set_locale(prev)


## 67 §2: 행동 버튼 넷 — 색 종류·아이콘 위·한 줄 252×184
func test_action_buttons_are_big_colored_squares() -> void:
	var want := {bar.slot_button: [&"OrangeButton", "slot"], bar.recipe_button: [&"RedButton", "combine"],
		bar.upgrade_button: [&"PrimaryButton", "upgrade"], bar.emote_button: [&"", "emote"]}
	var x := 18.0
	for b: Button in [bar.slot_button, bar.recipe_button, bar.upgrade_button, bar.emote_button]:
		var u := b as UiButton
		assert_eq(u.theme_type_variation, want[b][0], want[b][1])
		assert_eq(u.icon_tex, UiKit.icon(want[b][1]))
		assert_eq(u.icon_layout, UiButton.ICON_TOP, want[b][1])
		assert_eq(b.size, Vector2(252, 184), want[b][1])
		assert_eq(b.position, Vector2(x, 88), want[b][1])
		assert_eq(u.layout_parts()["icon"].size, Vector2(ActionBar.BTN_ICON, ActionBar.BTN_ICON), "아이콘 크기 같게: " + want[b][1])
		x += 264
	assert_eq(bar.position, Vector2(0, 1565))
	assert_eq(bar.coin_chip.position, Vector2(18, 0))
	assert_eq(bar.coin_chip.size, Vector2(200, 72), "101 §1: 칩 칩 자리로 좁힘")
	for c in [bar.zone_button] + bar.zone_chips:
		assert_eq(c.position.y, 0.0)
		assert_eq(c.size.y, 72.0)


## 67 §2·리뷰 포인트 1: 세 언어 슬롯 글자(가득 참·결과 고르기 포함)가 버튼 안, 글자 24 이상
func test_action_button_text_fits() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var texts := {bar.slot_button: [tr("SLOT").format({"cost": 999}), tr("SLOT_FULL"), tr("SLOT_PENDING")],
			bar.recipe_button: [tr("RECIPE")], bar.upgrade_button: [tr("UPGRADE")]}
		for b: UiButton in texts:
			for t: String in texts[b]:
				b.text = t
				var p := b.layout_parts()
				var fs: int = p["font_size"]
				var tw := b.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var sb := b.get_theme_stylebox("normal")
				assert_gte(fs, 24, "%s %s" % [loc, t])
				assert_gte(p["text_pos"].x, sb.content_margin_left - 0.01, "%s %s" % [loc, t])
				assert_lte(p["text_pos"].x + tw, b.size.x - sb.content_margin_right + 0.01, "%s %s" % [loc, t])
	TranslationServer.set_locale(prev)


## 101 §1: 강화 칩을 코인 칩 옆에
func test_chip_chip_next_to_coins() -> void:
	assert_eq(_kit(bar.chip_chip), "panel_cream")
	assert_eq(_icon_of(bar.chip_chip), "chip")
	assert_eq(bar.chip_chip.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	sim.state.players[0].chips = 7
	sim.state.players[1].chips = 3
	var zones: Array[int] = [0, 1]
	bar.refresh(sim.state, sim.defs, 0, zones)
	assert_eq(bar.chip_label.text, "7")
	bar.refresh(sim.state, sim.defs, 1, zones)
	assert_eq(bar.chip_label.text, "3", "지금 구역 칩")
	var coin := Rect2(bar.coin_chip.position, bar.coin_chip.size)
	var chip := Rect2(bar.chip_chip.position, bar.chip_chip.size)
	assert_eq(chip.position.y, coin.position.y)
	assert_gt(chip.position.x, coin.end.x, "코인 오른쪽")
	var row: Array[Rect2] = [coin, chip, Rect2(bar.zone_button.position, bar.zone_button.size)]
	for c in bar.zone_chips:
		row.append(Rect2(c.position, c.size))
	for i in row.size():
		assert_true(Rect2(0, 0, 1080, 200).encloses(row[i]), "화면 안 %d" % i)
		for j in range(i + 1, row.size()):
			assert_false(row[i].intersects(row[j]), "겹침 없음 %d %d" % [i, j])


## 191 §3-1: 이모트 이름이 세 언어 모두 버튼 안
func test_emote_label_fits_all_languages() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var b: ActionBar = autofree(ActionBar.new())
		var e := b.emote_button as UiButton
		assert_eq(e.text, tr("EMOTE"), loc)
		var p := e.layout_parts()
		var fs: int = p["font_size"]
		var tw := e.get_theme_font("font").get_string_size(tr("EMOTE"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		assert_true(p["show_text"], loc)
		assert_gte(p["text_pos"].x, 0.0, loc)
		assert_lte(p["text_pos"].x + tw, e.size.x, loc)
	TranslationServer.set_locale(prev)
