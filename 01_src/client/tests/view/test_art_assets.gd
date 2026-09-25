extends GutTest
## 구현사항 31 §3·§4·§5·§6, 33 §4·§6-4: PixelLab 에셋이 모두 있고 형식이 맞다


func test_every_enemy_has_walk_sheet() -> void:
	for d in DataFiles.load_raw()["enemies"]:
		var id: String = d["id"]
		assert_true(ResourceLoader.exists(EnemyArt.sheet_path(id)), id)
		var tex := EnemyArt.load_sheet(id)
		if tex == null:
			continue
		assert_eq(tex.get_height() % EnemyArt.DIRS, 0, id + " 높이")
		var fs := EnemyArt.frame_size(tex)
		var want := 64 if d["is_boss"] and id != "boss_mini" else 48
		assert_eq(fs, want, id + " 프레임 크기")
		assert_eq(tex.get_width() % fs, 0, id + " 폭")
		assert_gte(EnemyArt.frame_count(tex), 2, id + " 프레임 수")


## 35 §2: 캐릭터 기록(characters.json)에 데이터의 적 id가 빠짐없이 있다
func test_character_record_matches_enemies() -> void:
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/characters.json"))
	var ids := []
	for d in DataFiles.load_raw()["enemies"]:
		ids.append(d["id"])
	var keys := rec.keys()
	ids.sort()
	keys.sort()
	assert_eq(keys, ids)


func test_map_tiles_exist() -> void:
	assert_eq(MapArt.TILES, ["spawn_gate"])
	var tex := MapArt.texture("spawn_gate")
	assert_not_null(tex)
	if tex:
		assert_eq(tex.get_size(), Vector2(32, 32))
	# 코드로 그리는 밝은 맵 (33 §4-7): 옛 타일 그림은 지웠다
	for old in ["tile_path", "tile_shared", "tile_floor", "q_path", "q_shared", "q_zone_mine", "q_zone_partner", "q_slab_side", "bg_floor"]:
		assert_false(FileAccess.file_exists(MapArt.ROOT + old + ".png"), old)


func test_factory_backgrounds() -> void:
	# 7e 공장 배경 (43 §2)
	var sizes := {"title_bg": Vector2(360, 640), "lobby_bg": Vector2(360, 640), "match_wall": Vector2(360, 40),
		"match_belt": Vector2(38, 34), "battle_hero": Vector2(192, 160)}
	for n: String in sizes:
		var path := "res://assets/sprites/bg/%s.png" % n
		assert_true(ResourceLoader.exists(path), n)
		if ResourceLoader.exists(path):
			assert_eq((load(path) as Texture2D).get_size(), sizes[n], n)
	# 옛 타이틀 그림·소품은 지웠다 (43 §1·§4)
	assert_false(FileAccess.file_exists("res://assets/sprites/ui/title_art.png"))
	for old in ["prop_machine", "prop_tanks", "prop_rack", "prop_crates", "prop_arm", "prop_pipes"]:
		assert_false(FileAccess.file_exists("res://assets/sprites/props/%s.png" % old), old)


func test_ambient_bits() -> void:
	# 7f 움직이는 배경·조작판 조각 (45 §2)
	var sizes := {"cloud_a": Vector2(64, 32), "cloud_b": Vector2(48, 32), "drone": Vector2(192, 48),
		"puff": Vector2(12, 12), "sparkle": Vector2(7, 7), "lamp": Vector2(10, 10), "hazard": Vector2(12, 6)}
	for n: String in sizes:
		var tex := FactoryDeco.texture(n)
		assert_not_null(tex, n)
		if tex:
			assert_eq(tex.get_size(), sizes[n], n)


func test_fx_sheets_exist() -> void:
	for n in [["hit_spark", 32], ["explode", 48]]:
		var tex := EffectLayer.fx_texture(n[0])
		assert_not_null(tex, n[0])
		if tex:
			assert_eq(tex.get_height(), n[1], n[0])
			assert_eq(tex.get_width() % tex.get_height(), 0, n[0])
			assert_gte(tex.get_width() / tex.get_height(), 4, n[0])


func test_currency_icons_exist() -> void:
	for k in LobbyModel.CURRENCIES:
		assert_true(ResourceLoader.exists(LobbyModel.currency_icon(k)), k)


## 39 §2-2: 9분할 UI 스킨 — 163×163, 모서리 투명, 가운데 불투명
func test_ui_skin_texture() -> void:
	assert_true(ResourceLoader.exists(UiTheme.SKIN_PATH))
	var tex: Texture2D = load(UiTheme.SKIN_PATH)
	if tex == null:
		return
	assert_eq(tex.get_size(), Vector2(163, 163))
	var img := tex.get_image()
	for p in [Vector2i(0, 0), Vector2i(162, 0), Vector2i(0, 162), Vector2i(162, 162)]:
		assert_eq(img.get_pixelv(p).a, 0.0, str(p))
	assert_eq(img.get_pixel(81, 81).a, 1.0)


## 39 §2-2 (최종 리뷰): 9분할에서 늘어나는 가운데 열·행은 모두 같아야 한다 (다르면 넓은 패널에 줄무늬·홈이 생긴다)
func test_ui_skin_stretch_zone_is_uniform() -> void:
	var tex: Texture2D = load(UiTheme.SKIN_PATH)
	if tex == null:
		return
	var img := tex.get_image()
	var w := img.get_width()
	var h := img.get_height()
	var mid_x := w / 2
	for x in range(UiTheme.SKIN_MARGIN_SIDE, w - UiTheme.SKIN_MARGIN_SIDE):
		for y in h:
			if img.get_pixel(x, y) != img.get_pixel(mid_x, y):
				fail_test("열 %d 행 %d가 가운데 열과 다르다" % [x, y])
				return
	var mid_y := (UiTheme.SKIN_MARGIN_TOP + h - UiTheme.SKIN_MARGIN_BOTTOM) / 2
	for y in range(UiTheme.SKIN_MARGIN_TOP, h - UiTheme.SKIN_MARGIN_BOTTOM):
		for x in w:
			if img.get_pixel(x, y) != img.get_pixel(x, mid_y):
				fail_test("행 %d 열 %d가 가운데 행과 다르다" % [y, x])
				return
	pass_test("가운데가 고르다")


## 41 §2·§5: 스플래시 로고 (회사 → 엔진), 엔진 로고 출처, 흰 부트 화면
func test_splash_assets() -> void:
	for d in SplashScreen.LOGOS:
		assert_true(ResourceLoader.exists(d["path"]), d["path"])
		assert_not_null(load(d["path"]) as Texture2D, d["path"])
	assert_true(FileAccess.file_exists("res://assets/sprites/splash/GODOT_LOGO_LICENSE.txt"))
	# 개발자가 처음 넣은 자리에서 splash 폴더로 옮겼다
	assert_false(FileAccess.file_exists("res://assets/factoryJam.png"))
	assert_false(ProjectSettings.get_setting("application/boot_splash/show_image", true))
	assert_eq(ProjectSettings.get_setting("application/boot_splash/bg_color"), Color(1, 1, 1, 1))


func test_title_layers() -> void:
	# 7g 타이틀 층 (47 §2): 하늘·마을 360×640, 구름·깜빡임 조각 크기가 json과 같고 코드 상수와도 같다
	for p in [UiTheme.TITLE_SKY, UiTheme.TITLE_TOWN]:
		assert_true(ResourceLoader.exists(p), p)
		if ResourceLoader.exists(p):
			assert_eq((load(p) as Texture2D).get_size(), Vector2(360, 640), p)
	var root := "res://assets/sprites/bg/title/"
	var clouds: Array = JSON.parse_string(FileAccess.get_file_as_string(root + "clouds.json"))["clouds"]
	var sway: Array = AmbientLayer.TITLE_BACK["sway"]
	assert_eq(sway.size(), clouds.size())
	for i in mini(sway.size(), clouds.size()):
		var c: Dictionary = clouds[i]
		var tex := load(root + c["name"] + ".png") as Texture2D
		assert_eq(tex.get_size(), Vector2(c["w"], c["h"]), c["name"])
		assert_eq(sway[i]["tex"], root + c["name"] + ".png")
		assert_eq(Vector3(sway[i]["x"], sway[i]["y"], sway[i]["edge"]), Vector3(c["x"], c["y"], c["edge"]), c["name"])
	var blinks: Array = JSON.parse_string(FileAccess.get_file_as_string(root + "blinks.json"))["blinks"]
	var bl: Array = AmbientLayer.TITLE["blinks"]
	assert_eq(bl.size(), blinks.size())
	for i in mini(bl.size(), blinks.size()):
		var b: Dictionary = blinks[i]
		assert_eq((load(root + b["name"] + ".png") as Texture2D).get_size(), Vector2(b["w"], b["h"]), b["name"])
		assert_eq(bl[i]["tex"], root + b["name"] + ".png")
		assert_eq(Vector2(bl[i]["x"], bl[i]["y"]), Vector2(b["x"], b["y"]), b["name"])


func test_title_belts() -> void:
	# 7h 타이틀 컨베이어 (49 §2·§3): 길 여섯, json의 텍스처가 모두 있고 크기가 맞다
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	var names: Array = data["lanes"].map(func(l: Dictionary) -> String: return l["name"])
	# drop이 bottom보다 먼저 (내려온 칩이 아래 벨트 칩 뒤로 — 49 최종 리뷰 I-3)
	assert_eq(names, ["drop", "bottom", "right", "upper", "stair", "ramp"])
	for c: Dictionary in data["chips"]:
		assert_eq((load(root + c["name"] + ".png") as Texture2D).get_size(), Vector2(c["w"], c["h"]), c["name"])
	for l: Dictionary in data["lanes"]:
		for fl: Dictionary in l["floors"]:
			var tex := load(root + fl["tex"] + ".png") as Texture2D
			assert_not_null(tex, fl["tex"])
			if tex == null:
				continue
			if fl["axis"] == "x":
				assert_eq(tex.get_height(), int(fl["h"]), fl["tex"] + " 높이 = 바닥 높이")
			else:
				assert_eq(tex.get_width(), int(fl["w"]), fl["tex"] + " 폭 = 바닥 폭")
		for key: String in ["under", "over"]:
			for o: Dictionary in l[key]:
				assert_not_null(load(root + o["tex"] + ".png"), o["tex"])


func test_title_belt_floors_have_no_outline() -> void:
	# 49 최종 리뷰 I-2: 바닥 조각에 칩 윤곽(아주 어두운 세로 줄)이 없다 — 있으면 조각마다 검은 줄이 흐른다
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	for l: Dictionary in data["lanes"]:
		for fl: Dictionary in l["floors"]:
			if fl["axis"] != "x":
				continue
			var img := (load(root + fl["tex"] + ".png") as Texture2D).get_image()
			for x in img.get_width():
				var run := 0
				var longest := 0
				for y in img.get_height():
					run = run + 1 if img.get_pixel(x, y).get_luminance() < 0.2 else 0
					longest = maxi(longest, run)
				assert_lt(longest, 5, "%s 열 %d" % [fl["tex"], x])


func test_title_belt_unders_have_no_chip_colors() -> void:
	# 49 최종 리뷰 I-1(2차): 지운 자리 덮개에 칩·파이프 주황이 옮겨 붙지 않는다
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	for l: Dictionary in data["lanes"]:
		for o: Dictionary in l["under"]:
			var img := (load(root + o["tex"] + ".png") as Texture2D).get_image()
			var warm := 0
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					if c.a > 0.5 and c.r > c.g + 0.1 and c.r > 0.55:
						warm += 1
			assert_eq(warm, 0, o["tex"])


func test_title_belt_glow_rings_are_gone() -> void:
	# 51 §1: 합류점·경사의 빛 고리는 지운다 — 덮개에 빛 색이 없고, 경사 빛 판 자리에 고리 테(크림색)가 안 남음
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	var base := (load("res://assets/sprites/bg/title_bg.png") as Texture2D).get_image()
	base.convert(Image.FORMAT_RGBA8)
	for l: Dictionary in data["lanes"]:
		for key: String in ["under", "over"]:
			for o: Dictionary in l[key]:
				var img := (load(root + o["tex"] + ".png") as Texture2D).get_image()
				img.convert(Image.FORMAT_RGBA8)
				var glow := 0
				for y in img.get_height():
					for x in img.get_width():
						var c := img.get_pixel(x, y)
						if c.a > 0.5 and c.b > 0.67 and c.b >= c.r + 0.12 and c.get_luminance() > 0.59:
							glow += 1
				assert_eq(glow, 0, o["tex"] + " 빛 색")
				if key == "under":
					base.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(o["x"], o["y"]))
		if l["name"] == "ramp":
			assert_eq(l["floors"].size(), 0, "경사는 폭이 달라 바닥을 흘리지 않음")
	var ring := 0
	for y in range(450, 489):
		for x in range(238, 293):
			var c := base.get_pixel(x, y)
			if c.get_luminance() > 0.88 and c.r >= c.b:
				ring += 1
	assert_eq(ring, 0, "경사 빛 판 테")


func test_title_belt_covers_inside_clip() -> void:
	# 51 최종 리뷰: 덮개가 길 상자 밖으로 나가면 잘려서 지운 것이 다시 보인다 (합류점 하늘색 1px)
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	for l: Dictionary in data["lanes"]:
		var clip := Rect2i(l["clip"][0], l["clip"][1], l["clip"][2], l["clip"][3])
		for key: String in ["under", "over"]:
			for o: Dictionary in l[key]:
				var sz := (load(root + o["tex"] + ".png") as Texture2D).get_size()
				var r := Rect2i(o["x"], o["y"], int(sz.x), int(sz.y))
				assert_true(clip.encloses(r), "%s %s ⊂ %s" % [o["tex"], r, clip])


func test_title_ramp_rails_keep_width() -> void:
	# 51 최종 리뷰 I-1·I-2: 경사 빛 판 자리의 행마다 밝은 레일 칸이 좌우 3칸씩만 (레일 두 겹·판 흔적 없음)
	var img := (load("res://assets/sprites/bg/title_bg.png") as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	for l: Dictionary in data["lanes"]:
		if l["name"] == "ramp":
			for o: Dictionary in l["under"]:
				var c := (load(root + o["tex"] + ".png") as Texture2D).get_image()
				c.convert(Image.FORMAT_RGBA8)
				img.blend_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i(o["x"], o["y"]))
	for y in range(456, 486):
		var light := 0
		for x in range(238, 293):
			if img.get_pixel(x, y).get_luminance() > 0.72:
				light += 1
		assert_eq(light, 6, "행 %d 밝은 레일 칸 (3+3)" % y)


func test_title_big_chip_is_erased() -> void:
	# 49 §1: 아래 벨트 가운데 큰 칩(처리 장치)과 빛 고리는 지운다 — 가운데 (106, 530)을 덮개가 벨트 색으로 덮는다
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	var bottom: Dictionary = data["lanes"].filter(func(l: Dictionary) -> bool: return l["name"] == "bottom")[0]
	assert_eq(bottom["over"].size(), 0, "큰 칩 위 덮개 없음")
	var covered := false
	for o: Dictionary in bottom["under"]:
		var img := (load(root + o["tex"] + ".png") as Texture2D).get_image()
		var q := Vector2i(106 - int(o["x"]), 530 - int(o["y"]))
		if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
			continue
		var c := img.get_pixel(q.x, q.y)
		if c.a > 0.5:
			covered = true
			assert_false(c.r > c.g + 0.1 and c.r > 0.55, "주황 칩 색이 아님: %s" % c)
	assert_true(covered, "큰 칩 자리를 덮음")


func test_title_belt_chips_have_clean_edges() -> void:
	# 49 최종 리뷰 I-1: 칩 가장자리(투명에 닿은 칸)에 빛 고리·벨트 바닥 색이 없다
	var root := "res://assets/sprites/bg/title/"
	for i in 4:
		var img := (load(root + "chip_%d.png" % i) as Texture2D).get_image()
		var bad := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a < 0.5 or not _touches_clear(img, x, y):
					continue
				# 빛: 파랑이 강하고 밝음 / 바닥: 채도 낮은 중간 밝기 회보라
				var glow := c.b > 0.67 and c.b >= c.r + 0.12 and c.get_luminance() > 0.59
				var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
				var floor_col := sat < 0.2 and c.get_luminance() > 0.35 and c.get_luminance() < 0.8
				if glow or floor_col:
					bad += 1
		assert_eq(bad, 0, "chip_%d 가장자리" % i)


func _touches_clear(img: Image, x: int, y: int) -> bool:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q := Vector2i(x, y) + d
		if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
			return true
		if img.get_pixel(q.x, q.y).a < 0.5:
			return true
	return false

