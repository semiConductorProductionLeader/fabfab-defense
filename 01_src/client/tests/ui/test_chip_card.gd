extends GutTest
## 구현사항 161 §3: 로비 유닛·설비 카드와 유닛 상세 그림 칸은 칩 패키지 모양 틀 (양옆 핀, 세로 타일)

const PATH := "user://test_chip_card_profile.json"

var app: App


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func test_card_box_per_grade() -> void:
	for g in UiTheme.GRADE_KITS.size():
		var sb := UiTheme.card_box(g)
		assert_true(sb is StyleBoxTexture, "등급 %d 스킨" % g)
		var t := sb as StyleBoxTexture
		assert_eq(t.texture.resource_path, UiTheme.KIT_DIR + "card_%s.png" % UiTheme.GRADE_KITS[g].trim_prefix("btn_"))
		assert_eq(t.axis_stretch_vertical, StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT, "핀은 세로로 반복")
		assert_eq(sb.resource_name, "card_%d" % g)


func test_chip_card_and_panel() -> void:
	var b: Button = autofree(Button.new())
	UiKit.chip_card(b, 4)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		assert_eq(b.get_theme_stylebox(st).resource_name, "card_4", st)
	var p: Panel = autofree(Panel.new())
	UiKit.chip_panel(p, 2)
	assert_eq(p.get_theme_stylebox("panel").resource_name, "card_2")


func _lobby() -> LobbyScreen:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return 1788224400, rng)
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app.show_lobby()


func test_lobby_cards_use_chip_frame() -> void:
	var l := _lobby()
	var t := l.units_tab
	var u: UnitDef = app.ctx.defs.unit_by_id["gaming_pc"]
	assert_eq(t.unit_buttons["gaming_pc"].get_theme_stylebox("normal").resource_name, "card_%d" % u.grade)
	for b: Button in t.facility_buttons.values():
		assert_true(b.get_theme_stylebox("normal").resource_name.begins_with("card_"), "설비 카드")
	l.unit_detail.show_unit("gaming_pc")
	assert_eq(l.unit_detail.icon_panel.get_theme_stylebox("panel").resource_name, "card_%d" % u.grade)
