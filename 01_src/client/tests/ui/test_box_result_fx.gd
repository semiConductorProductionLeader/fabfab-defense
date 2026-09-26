extends GutTest
## 구현사항 165: 상자 열기 연출 — 상자 단계(흔들림·빛줄기) → 그림 카드가 하나씩, 좋은 것이 마지막, 누르면 건너뜀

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
	assert_false(o.playing)
	for t in o.tiles:
		assert_true(t.visible)
		assert_almost_eq(t.scale.x, 1.0, 0.001)
	assert_true(o.ok_button.visible)
	# 흔한 것부터: 골드, 실리콘 카드, 칠러 부품, 코어
	assert_string_contains(o.rows[0].text, str(300))
	assert_string_contains(o.rows[3].text, tr("ITEM_CORES").format({"n": 1}))


func test_relic_draw_skips_box_stage() -> void:
	o.show_items([{"kind": "relic_shards", "facility_id": "chiller", "amount": 3}], "RELIC_RESULT")
	assert_false(o.box_art.visible)
	assert_true(o.panel.visible)
	assert_eq(o.cards_start(), 0.0)
	assert_eq(o.title_label.text, tr("RELIC_RESULT"))


func test_tap_skips_then_closes() -> void:
	o.show_items(_items(), "BOX_RESULT", "rare")
	o.tap_catcher.gui_input.emit(_release(Vector2(10, 10)))
	assert_false(o.playing, "연출 중 누름 = 건너뛰기")
	assert_true(o.visible, "닫히지 않는다")
	assert_true(o.tiles[3].visible)
	assert_false(o.tap_catcher.visible)
	assert_true(o.ok_button.visible)
	o.ok_button.pressed.emit()
	assert_false(o.visible)


func test_outside_tap_while_playing_does_not_close() -> void:
	o.show_items(_items(), "BOX_RESULT", "normal")
	o._gui_input(_release(Vector2(10, 10)))
	assert_true(o.visible)
	assert_false(o.playing)
	o._gui_input(_release(Vector2(10, 10)))
	assert_false(o.visible, "끝난 뒤 바깥 누름 = 닫힘")


func test_tile_art_and_frame() -> void:
	o.show_items(_items(), "BOX_RESULT")
	o.skip()
	var by_kind := {}
	for i in o.tiles.size():
		by_kind[o.shown[i]["kind"]] = o.tiles[i]
	var unit_tile: Control = by_kind["cards"]
	var silicon: UnitDef = ctx.defs.unit_by_id["silicon"]
	assert_eq(UiTheme.kit_name(unit_tile.get_node("Frame").get_theme_stylebox("panel")), "card_" + UiTheme.GRADE_KITS[silicon.grade].trim_prefix("btn_"))
	assert_eq((unit_tile.get_node("Icon") as TextureRect).texture, ctx.vd.unit_texture("silicon"))
	assert_eq((by_kind["gold"].get_node("Icon") as TextureRect).texture.resource_path, "res://assets/sprites/ui/cur_gold.png")
	assert_eq(UiTheme.kit_name(by_kind["gold"].get_node("Frame").get_theme_stylebox("panel")), "card_yellow")
	assert_eq((by_kind["relic_shards"].get_node("Icon") as TextureRect).texture.resource_path, "res://assets/sprites/ui/relic_chiller.png")
	assert_eq((by_kind["cores"].get_node("Icon") as TextureRect).texture.resource_path, "res://assets/sprites/ui/cur_cores.png")


func test_only_rare_tiles_glow() -> void:
	o.show_items(_items(), "BOX_RESULT")
	for i in o.tiles.size():
		var rare := LobbyModel.item_rarity(o.shown[i], ctx.defs) >= 3
		assert_eq(o.tiles[i].has_node("Glow"), rare, str(o.shown[i]))


func test_reopen_resets() -> void:
	o.show_items(_items(), "BOX_RESULT", "normal")
	o.skip()
	o.show_items([{"kind": "gold", "amount": 5}], "BOX_RESULT", "normal")
	assert_eq(o.tiles.size(), 1)
	assert_eq(o.rows.size(), 1)
	assert_true(o.playing)
	assert_true(o.box_art.visible)
