extends GutTest
## 구현사항 163 §3: 유닛 탭 뒤 판은 초록 PCB 회로판 (가운데 무늬를 가로·세로로 반복), 다른 탭은 크림 판

const PATH := "user://test_pcb_board_profile.json"

var app: App


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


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


func test_pcb_box_tiles_both_axes() -> void:
	var sb := UiTheme.pcb_box()
	assert_true(sb is StyleBoxTexture)
	var t := sb as StyleBoxTexture
	assert_eq(t.texture.resource_path, UiTheme.KIT_DIR + "pcb_board.png")
	assert_eq(t.axis_stretch_horizontal, StyleBoxTexture.AXIS_STRETCH_MODE_TILE)
	assert_eq(t.axis_stretch_vertical, StyleBoxTexture.AXIS_STRETCH_MODE_TILE)
	assert_eq(sb.resource_name, "pcb_board")


## 가운데 타일의 맨 왼쪽·오른쪽 열, 맨 위·아래 줄이 같다 → 반복해도 배선이 끊기지 않는다
func test_pcb_tile_edges_match() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UiTheme.KIT_DIR + "kit.json"))["pcb_board"]
	var img := (load(UiTheme.KIT_DIR + "pcb_board.png") as Texture2D).get_image()
	var l: int = m["side"]
	var r: int = img.get_width() - m["side"] - 1
	var t: int = m["top"]
	var b: int = img.get_height() - m["bottom"] - 1
	assert_gt(r, l)
	assert_gt(b, t)
	var bad := 0
	for y in range(t, b + 1):
		if img.get_pixel(l, y) != img.get_pixel(r, y):
			bad += 1
	for x in range(l, r + 1):
		if img.get_pixel(x, t) != img.get_pixel(x, b):
			bad += 1
	assert_eq(bad, 0)


func test_units_tab_uses_pcb_board() -> void:
	var l := _lobby()
	l.select_tab(LobbyScreen.TAB_UNITS)
	assert_eq(l.tab_card.get_theme_stylebox("panel").resource_name, "pcb_board")
	assert_eq(l.units_tab.theme, UiTheme.shared(), "어두운 판 위: 흰 글자 + 외곽선")
	l.select_tab(LobbyScreen.TAB_SHOP)
	assert_eq(l.tab_card.get_theme_stylebox("panel").resource_name, "panel_cream")
	l.select_tab(LobbyScreen.TAB_UNITS)
	assert_eq(l.tab_card.get_theme_stylebox("panel").resource_name, "pcb_board")
