extends GutTest
## 구현사항 165: 상자 열기 연출 — 상자 단계(흔들림·빛줄기) → 그림 카드가 하나씩, 좋은 것이 마지막
## 구현사항 171: 카드는 뒷면으로 깔리고 눌러 뒤집는다 (모두 열기), 뒷면에 등급 빛, 좋은 것은 뜸 들이고 크게

var ctx: MetaContext
var o: BoxResultOverlay


func before_each() -> void:
	ctx = MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	ctx.setup(LocalMetaStore.new("user://test_box_fx_profile.json"), func() -> int: return 1788224400, rng)
	var root := Control.new()
	root.size = Vector2(1080, 1920)
	add_child_autofree(root)
	o = BoxResultOverlay.new()
	o.setup(ctx)
	root.add_child(o)
	o.set_process(false)  # 시간은 advance로만


func after_each() -> void:
	for f in ["user://test_box_fx_profile.json", "user://test_box_fx_profile.json.tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _items() -> Array:
	return [
		{"kind": "cores", "amount": 1},
		{"kind": "gold", "amount": 300},
		{"kind": "cards", "unit_id": "silicon", "amount": 4},
		{"kind": "relic_shards", "facility_id": "chiller", "amount": 3},
	]


func _press(pos: Vector2) -> InputEventMouseButton:
	var e := _release(pos)
	e.pressed = true
	return e


func _release(pos: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = pos
	return e


func test_box_stage_then_cards_in_order() -> void:
	o.show_items(_items(), "BOX_RESULT", "normal")
	assert_true(o.visible)
	assert_true(o.playing)
	assert_true(o.box_art.visible, "상자 단계")
	assert_eq(o.box_art.texture.resource_path, ShopLayout.ART_DIR + "box_normal.png")
	assert_false(o.panel.visible, "상자 단계에는 결과 창을 숨긴다")
	assert_eq(o.tiles.size(), 4)
	for t in o.tiles:
		assert_false(t.visible)
	assert_false(o.ok_button.visible)
	o.advance(o.cards_start() + 0.01)
	assert_true(o.panel.visible)
	assert_false(o.box_art.visible)
	assert_true(o.tiles[0].visible, "첫 카드가 나오기 시작")
	assert_false(o.tiles[3].visible)
	o.advance(10.0)
	assert_true(o.playing, "뒷면으로 깔린 채 기다린다 (171 §1)")
	for i in o.tiles.size():
		var t := o.tiles[i]
		assert_true(t.visible)
		assert_almost_eq(t.scale.x, 1.0, 0.001)
		assert_false(o.revealed(i))
		assert_true(t.get_node("Back").visible)
		assert_false(t.get_node("Front").visible)
	assert_false(o.ok_button.visible)
	assert_true(o.open_all_button.visible)
	o.open_all_button.pressed.emit()
	o.advance(10.0)
	assert_false(o.playing)
	for i in o.tiles.size():
		assert_true(o.revealed(i))
		assert_true(o.tiles[i].get_node("Front").visible)
		assert_false(o.tiles[i].get_node("Back").visible)
		assert_almost_eq(o.tiles[i].scale.x, 1.0, 0.001)
	assert_true(o.ok_button.visible)
	assert_false(o.open_all_button.visible)
	# 흔한 것부터: 골드, 실리콘 카드, 칠러 부품, 코어
	assert_string_contains(o.rows[0].text, str(300))
	assert_string_contains(o.rows[3].text, tr("ITEM_CORES").format({"n": 1}))


func test_relic_draw_skips_box_stage() -> void:
	o.show_items([{"kind": "relic_shards", "facility_id": "chiller", "amount": 3}], "RELIC_RESULT")
	assert_false(o.box_art.visible)
	assert_true(o.panel.visible)
	assert_eq(o.cards_start(), 0.0)
	assert_eq(o.title_label.text, tr("RELIC_RESULT"))


## 171 §1-6: 연출 중 누름 = 깔기 끝 상태 (모두 뒷면). 뒤집기는 내가 한다
func test_tap_skips_intro_to_face_down() -> void:
	o.show_items(_items(), "BOX_RESULT", "rare")
	o.tap_catcher.gui_input.emit(_release(Vector2(10, 10)))
	assert_true(o.visible, "닫히지 않는다")
	assert_true(o.playing)
	assert_false(o.box_art.visible)
	assert_true(o.tiles[3].visible, "모두 깔림")
	assert_eq(o.tiles[3].scale, Vector2.ONE)
	for i in o.tiles.size():
		assert_false(o.revealed(i), "뒷면")
	assert_false(o.tap_catcher.visible, "이제 카드를 누를 수 있다")
	assert_true(o.open_all_button.visible)
	assert_false(o.ok_button.visible)
	o.open_all_button.pressed.emit()
	o.advance(10.0)
	assert_true(o.ok_button.visible)
	o.ok_button.pressed.emit()
	assert_false(o.visible)


## 바깥 누름: 연출 중 = 깔기 끝, 뒷면이 남았으면 = 모두 열기, 다 열렸으면 = 닫힘
func test_outside_tap_steps() -> void:
	o.show_items(_items(), "BOX_RESULT", "normal")
	o._gui_input(_release(Vector2(10, 10)))
	assert_true(o.visible)
	assert_false(o.revealed(0))
	o._gui_input(_release(Vector2(10, 10)))
	assert_true(o.visible, "모두 열기 (닫지 않음)")
	o.advance(10.0)
	for i in o.tiles.size():
		assert_true(o.revealed(i))
	assert_false(o.playing)
	o._gui_input(_release(Vector2(10, 10)))
	assert_false(o.visible, "끝난 뒤 바깥 누름 = 닫힘")


## 171 §1-3: 카드를 누르면 0.3초 동안 뒤집힌다 (반쯤에서 앞면). 앞면인 카드를 또 눌러도 아무 일 없다
func test_tap_card_flips_it() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip_intro()
	var t := o.tiles[0]
	t.gui_input.emit(_press(Vector2(50, 50)))
	t.gui_input.emit(_release(Vector2(50, 50)))
	o.advance(0.1)
	assert_false(o.revealed(0), "아직 뒷면이 좁아지는 중")
	assert_lt(t.scale.x, 1.0)
	assert_false(o.revealed(1), "다른 카드는 그대로")
	o.advance(0.25)
	assert_true(o.revealed(0))
	assert_true(t.get_node("Front").visible)
	o.advance(1.0)
	assert_almost_eq(t.scale.x, 1.0, 0.001)
	t.gui_input.emit(_press(Vector2(50, 50)))
	t.gui_input.emit(_release(Vector2(50, 50)))
	o.advance(0.05)
	assert_almost_eq(t.scale.x, 1.0, 0.001, "앞면 카드는 다시 뒤집히지 않는다")
	assert_true(o.playing, "나머지가 뒷면")
	assert_true(o.open_all_button.visible)


## 끌어서 스크롤한 뒤 떼기는 누름이 아니다
func test_drag_release_does_not_flip() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip_intro()
	o.tiles[0].gui_input.emit(_press(Vector2(50, 20)))
	o.tiles[0].gui_input.emit(_release(Vector2(50, 200)))
	o.advance(1.0)
	assert_false(o.revealed(0))


## 205 §6 (171 §1-4를 바꿈): 모두 열기는 남은 카드를 한꺼번에 — 좋은 것도 뜸 없이 같은 때
func test_open_all_at_once() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip_intro()
	o.flip(0)
	o.advance(0.05)
	var n := o.fx_layer.get_child_count()
	o.open_all_button.pressed.emit()
	o.advance(BoxResultOverlay.FLIP / 2.0 + 0.01)
	for i in o.tiles.size():
		assert_true(o.revealed(i), "모두 앞면 %d" % i)
	assert_eq(o.fx_layer.get_child_count(), n + o.tiles.size(), "반짝이가 카드마다 한꺼번에 (먼저 누른 카드 포함)")
	o.advance(BoxResultOverlay.FLIP / 2.0 + BoxResultOverlay.SETTLE)
	assert_false(o.playing, "뒤집기 + 튐이면 끝")
	assert_true(o.ok_button.visible)


## 205 §6: 한꺼번에 뒤집을 때는 스크롤을 따라가지 않는다 (10개 결과)
func test_open_all_keeps_scroll() -> void:
	var many: Array = []
	for i in 10:
		many.append({"kind": "gold", "amount": 100 + i})
	o.show_items(many, "BOX_RESULT")
	o.skip_intro()
	await get_tree().process_frame  # 스크롤 범위가 잡히게 (배치 한 번)
	await get_tree().process_frame
	# 먼저 이 환경에서 스크롤이 움직일 수 있음을 확인 (리뷰 2): 한 장씩 마지막 카드를 뒤집으면 따라간다
	o.flip(many.size() - 1)
	o.advance(0.1)
	assert_gt(o.scroll.scroll_vertical, 0, "한 장씩은 따라간다 (스크롤이 움직이는 환경)")
	o.show_items(many, "BOX_RESULT")
	o.skip_intro()
	await get_tree().process_frame
	await get_tree().process_frame
	o.scroll.scroll_vertical = 0
	o.open_all_button.pressed.emit()
	o.advance(0.1)
	assert_eq(o.scroll.scroll_vertical, 0, "모두 열기는 따라가지 않는다")


## 171 §3: 희귀도 3 이상은 0.35초 더 떨고 나서 뒤집힌다
func test_rare_flip_waits() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip_intro()
	var last := o.tiles.size() - 1  # 코어 (희귀도 4)
	o.flip(0)
	o.flip(last)
	o.advance(0.31)
	assert_true(o.revealed(0))
	assert_false(o.revealed(last), "뜸 들이는 중")
	o.advance(0.35)
	assert_true(o.revealed(last))


func test_tile_art_and_frame() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip()
	var by_kind := {}
	for i in o.tiles.size():
		by_kind[o.shown[i]["kind"]] = o.tiles[i]
	var unit_tile: Control = by_kind["cards"]
	var silicon: UnitDef = ctx.defs.unit_by_id["silicon"]
	assert_eq(UiTheme.kit_name(unit_tile.get_node("Front/Frame").get_theme_stylebox("panel")), "card_" + UiTheme.GRADE_KITS[silicon.grade].trim_prefix("btn_"))
	assert_eq((unit_tile.get_node("Front/Icon") as TextureRect).texture, ctx.vd.unit_texture("silicon"))
	assert_eq((by_kind["gold"].get_node("Front/Icon") as TextureRect).texture.resource_path, "res://assets/sprites/ui/cur_gold.png")
	assert_eq(UiTheme.kit_name(by_kind["gold"].get_node("Front/Frame").get_theme_stylebox("panel")), "card_yellow")
	assert_eq((by_kind["relic_shards"].get_node("Front/Icon") as TextureRect).texture.resource_path, "res://assets/sprites/ui/relic_chiller.png")
	assert_eq((by_kind["cores"].get_node("Front/Icon") as TextureRect).texture.resource_path, "res://assets/sprites/ui/cur_cores.png")
	# 171 §2: 뒷면은 검은 칩 + 금색 반짝 표시
	assert_eq(UiTheme.kit_name(unit_tile.get_node("Back/Frame").get_theme_stylebox("panel")), "card_black")
	assert_eq((unit_tile.get_node("Back/Mark") as TextureRect).texture.resource_path, "res://assets/sprites/ui/card_back_mark.png")


func test_only_rare_tiles_glow() -> void:
	o.show_items(_items(), "BOX_RESULT")
	for i in o.tiles.size():
		var r := LobbyModel.item_rarity(o.shown[i], ctx.defs)
		assert_eq(o.glows.has(i), r >= 3, str(o.shown[i]))
		assert_eq(o.auras.has(i), r >= 2, "171 §2: 희귀도 2 이상은 테두리 빛 " + str(o.shown[i]))


## 171 §2: 등급 빛은 뒷면일 때부터 보인다 (뒤집기 전 암시)
func test_hint_glow_visible_face_down() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip_intro()
	var last := o.tiles.size() - 1
	assert_false(o.revealed(last))
	assert_true((o.glows[last] as Control).visible)
	assert_true((o.auras[last] as Control).visible)
	assert_eq(o.auras[last].get_parent(), o.glow_layer, "카드들 밑 층")


## 171 §1-1: 상자 빛줄기 색 = 가장 좋은 항목의 등급 색 (흔한 것뿐이면 기본 연노랑)
func test_rays_color_hints_best() -> void:
	o.show_items(_items(), "BOX_RESULT", "normal")
	assert_eq(Color(o.rays.color, 1.0), ViewPalette.grade_color(4), "코어 = 전설 색")
	o.show_items([{"kind": "gold", "amount": 5}], "BOX_RESULT", "normal")
	assert_eq(o.rays.color, BoxRays.DEFAULT_COLOR)


## 171 §1-3: 뒤집히는 순간 반짝이가 터진다
func test_sparkle_on_reveal() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip_intro()
	var n := o.fx_layer.get_child_count()
	o.flip(0)
	o.advance(0.1)
	assert_eq(o.fx_layer.get_child_count(), n, "아직")
	o.advance(0.1)
	assert_eq(o.fx_layer.get_child_count(), n + 1)
	assert_true(o.fx_layer.get_child(n) is CPUParticles2D)


## 빛은 모든 카드 밑 한 층에 있어 옆 카드를 덮지 않고, 카드가 보일 때만 보인다
func test_glow_under_tiles_and_follows_tile() -> void:
	o.show_items(_items(), "BOX_RESULT")
	var last := o.tiles.size() - 1
	assert_true(o.glows.has(last), "코어가 마지막, 빛남")
	var g: Control = o.glows[last]
	assert_eq(g.get_parent(), o.glow_layer)
	assert_lt(o.glow_layer.get_index(), o.tiles[0].get_index(), "빛 층이 카드들 밑")
	assert_false(g.visible)
	o.skip()
	assert_true(g.visible)
	assert_eq(g.position, o.tiles[last].position + o.tiles[last].size / 2.0)


func test_reopen_resets() -> void:
	o.show_items(_items(), "BOX_RESULT", "normal")
	o.skip()
	o.show_items([{"kind": "gold", "amount": 5}], "BOX_RESULT", "normal")
	assert_eq(o.tiles.size(), 1)
	assert_eq(o.rows.size(), 1)
	assert_true(o.playing)
	assert_true(o.box_art.visible)


## 카드가 적으면 창 가운데에 모인다: 마지막 줄이 덜 차면 그 줄을 가로 가운데로, 전체는 세로 가운데로
func test_tiles_centered() -> void:
	o.show_items([{"kind": "gold", "amount": 5}], "BOX_RESULT")
	o.skip()
	var t := o.tiles[0]
	var mid_x := o.list.custom_minimum_size.x / 2.0
	var mid_y := o.scroll.size.y / 2.0
	assert_almost_eq(t.position.x + t.size.x / 2.0, mid_x, 1.0, "한 장은 가로 가운데")
	assert_almost_eq(t.position.y + t.size.y / 2.0, mid_y, 1.0, "한 줄은 세로 가운데")
	o.show_items(_items(), "BOX_RESULT")
	o.skip()
	var a := o.tiles[3]
	assert_almost_eq(a.position.x + a.size.x / 2.0, mid_x, 1.0, "4번째 카드 혼자인 둘째 줄도 가운데")
	var top := o.tiles[0].position.y
	var bottom := a.position.y + a.size.y
	assert_almost_eq((top + bottom) / 2.0, mid_y, 1.0, "두 줄 묶음도 세로 가운데")


## 카드 글자는 띄어쓰기에서만 줄을 바꾼다 ("도핑재료 카/드 1"처럼 낱말 가운데서 끊지 않음)
func test_label_breaks_only_at_spaces() -> void:
	o.show_items([{"kind": "cards", "unit_id": "silicon_wafer", "count": 4}, {"kind": "cards", "unit_id": "doping", "count": 1}], "BOX_RESULT")
	for l in o.rows:
		var src := LobbyModel.item_text(o.shown[o.rows.find(l)], ctx.vd)
		assert_eq(l.autowrap_mode, TextServer.AUTOWRAP_OFF)
		assert_eq(l.text.replace("\n", " "), src, "줄바꿈은 띄어쓰기 자리에만")
		assert_lte(l.text.count("\n"), 1, "두 줄까지")
		var font := l.get_theme_font(&"font")
		var fs := l.get_theme_font_size(&"font_size")
		for line in l.text.split("\n"):
			assert_lte(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, l.size.x, line)


## 리뷰 I-1: 다 열린 뒤에도 테두리 빛은 숨 쉰다 (_t가 멈춰도)
func test_aura_keeps_breathing_after_end() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip()
	var last := o.tiles.size() - 1
	var aura: Control = o.auras[last]
	var a0 := aura.modulate.a
	o._process(0.4)
	assert_ne(aura.modulate.a, a0)


func test_face_up_shows_all_front_without_flipping() -> void:
	o.show_items(_items(), "MAIL_REWARD", "", true)
	assert_false(o.box_art.visible, "상자 단계 없음")
	for i in o.tiles.size():
		assert_true(o.revealed(i), "앞면으로 바로 (171 §1-7)")
	assert_false(o.playing)
	assert_true(o.ok_button.visible)
	assert_false(o.open_all_button.visible)
