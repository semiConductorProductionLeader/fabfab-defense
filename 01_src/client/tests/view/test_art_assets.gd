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
		var want := 48 if not d["is_boss"] or id == "boss_mini" else (80 if id == "boss_overlord" else 64)  # 230 §5 최종 보스 80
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


## 73 §3: 의인화 유닛 30종 — 정지 48×48, 공격 3열 2행 144×96, 정지 아래 여백 1px, 위·옆으로 잘리지 않음 (리뷰 I-2)
func test_every_unit_has_mascot_sheets() -> void:
	var vd := ViewData.new(DataFiles.load_raw())
	for d in DataFiles.load_raw()["units"]:
		var id: String = d["id"]
		var tex := vd.unit_texture(id)
		assert_eq(tex.get_size(), Vector2(48, 48), id + " 정지")
		var img := tex.get_image()
		var used := img.get_used_rect()
		assert_false(used.size == Vector2i.ZERO, id + " 내용")
		assert_gt(used.position.y, 0, id + " 위가 잘림")
		assert_gt(used.position.x, 0, id + " 왼쪽이 잘림")
		assert_lt(used.end.x, img.get_width(), id + " 오른쪽이 잘림")
		assert_eq(vd.unit_foot_margin(id), 1, id + " 발밑 여백")
		var atk: Texture2D = load("res://assets/sprites/units/%s/unit_%s_sheet_attack.png" % [ViewData.GRADE_DIRS[d["grade"]], id])
		assert_eq(atk.get_size(), Vector2(144, 96), id + " 공격")
		# 7x 리뷰 I-2: 공격 프레임도 위가 잘리지 않는다 (뛰는 프레임)
		var aimg := atk.get_image()
		for f in 5:
			var cell := aimg.get_region(Rect2i((f % 3) * 48, (f / 3) * 48, 48, 48)).get_used_rect()
			if cell.size != Vector2i.ZERO:
				assert_gt(cell.position.y, 0, "%s 공격 %d 위가 잘림" % [id, f])


## 7x (81 §4)·8y (135 §4): 좌우 색 대칭 회귀 방지 — 뒤집은 칸과 색이 비슷한 불투명 칸이 0.7 이상
## (옛 비스듬한 상자 0.22 → 새 정면 0.84). 정면인지를 일반적으로 재는 지표는 아니다: 비대칭 장식이 많은
## 정면 유닛(supercomp 0.19)도 낮게 나온다 (7x 리뷰 I-3). 정면으로 다시 만든 네 장(게이밍 PC·GPU·RAM·인공위성)에만 쓴다.
func test_front_facing_units() -> void:
	# 8y 구현사항 135: GPU·RAM도 정면으로 다시 만들었다 (옛 GPU 0.36, RAM 0.62)
	# 309 §3: 인공위성도 정면으로 다시 만들었다 (옛 비스듬한 금박 상자). 345 §5: 전기차는 처음부터 정면
	for path in ["legendary/unit_gaming_pc", "unique/unit_gpu", "unique/unit_ram", "legendary/unit_satellite", "legendary/unit_electric_car"]:
		assert_gte(_mirror_ratio("res://assets/sprites/units/%s_sheet.png" % path), 0.7, "좌우 색 대칭 " + path)


## 8y 최종 리뷰 I1: GPU 눈 반짝임이 투명으로 빠져 배경이 비쳤다 — 정지·공격 칸 모두 몸 안에 갇힌 투명 칸이 없다.
## (다른 유닛은 팔·날개 사이 틈이 정상이라 일반 검사로 쓰지 않는다)
func test_gpu_has_no_holes() -> void:
	var still := (load("res://assets/sprites/units/unique/unit_gpu_sheet.png") as Texture2D).get_image()
	assert_eq(_holes(still, Rect2i(0, 0, 48, 48)), 0, "정지")
	var atk := (load("res://assets/sprites/units/unique/unit_gpu_sheet_attack.png") as Texture2D).get_image()
	for f in 5:
		assert_eq(_holes(atk, Rect2i((f % 3) * 48, (f / 3) * 48, 48, 48)), 0, "공격 %d" % f)


## 8y 최종 리뷰 I2: RAM 공격 칸이 좌우 끝에 닿지 않는다 (떨어진 점 하나가 잘려 있었다)
func test_ram_attack_not_clipped_sideways() -> void:
	var atk := (load("res://assets/sprites/units/unique/unit_ram_sheet_attack.png") as Texture2D).get_image()
	for f in 5:
		var r := atk.get_region(Rect2i((f % 3) * 48, (f / 3) * 48, 48, 48)).get_used_rect()
		assert_gt(r.position.x, 0, "공격 %d 왼쪽" % f)
		assert_lt(r.end.x, 48, "공격 %d 오른쪽" % f)


## 칸 안에서 가장자리와 이어지지 않은 투명 칸 수
func _holes(img: Image, cell: Rect2i) -> int:
	var seen := {}
	var stack: Array[Vector2i] = []
	for i in cell.size.x:
		stack.append(Vector2i(i, 0))
		stack.append(Vector2i(i, cell.size.y - 1))
	for i in cell.size.y:
		stack.append(Vector2i(0, i))
		stack.append(Vector2i(cell.size.x - 1, i))
	while not stack.is_empty():
		var v: Vector2i = stack.pop_back()
		if seen.has(v) or v.x < 0 or v.y < 0 or v.x >= cell.size.x or v.y >= cell.size.y:
			continue
		if img.get_pixelv(cell.position + v).a > 0.0:
			continue
		seen[v] = true
		stack.append_array([v + Vector2i.RIGHT, v + Vector2i.LEFT, v + Vector2i.DOWN, v + Vector2i.UP])
	var n := 0
	for y in cell.size.y:
		for x in cell.size.x:
			if img.get_pixel(cell.position.x + x, cell.position.y + y).a == 0.0 and not seen.has(Vector2i(x, y)):
				n += 1
	return n


func _mirror_ratio(path: String) -> float:
	var img := (load(path) as Texture2D).get_image()
	var w := img.get_width()
	var solid := 0
	var same := 0
	for y in img.get_height():
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a == 0.0:
				continue
			solid += 1
			var m := img.get_pixel(w - 1 - x, y)
			if m.a > 0.0 and absf(c.r - m.r) + absf(c.g - m.g) + absf(c.b - m.b) < 90.0 / 255.0:
				same += 1
	return float(same) / solid


## 73 §2: 유닛 캐릭터 기록(unit_characters.json)에 데이터의 유닛 id가 빠짐없이 있다
func test_unit_character_record_matches_units() -> void:
	var rec: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/unit_characters.json"))
	assert_true(rec is Dictionary)
	if not rec is Dictionary:
		return
	var ids := []
	for d in DataFiles.load_raw()["units"]:
		ids.append(d["id"])
	var keys: Array = rec.keys()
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


## 167 §5: 반짝 팹 간판·빛나는 칩 (투명 바탕)
func test_sparkle_fab_art() -> void:
	for pair in [["res://assets/sprites/ui/fab_sign.png", Vector2i(116, 32)], ["res://assets/sprites/map/fab_chip.png", Vector2i(32, 32)]]:
		assert_true(ResourceLoader.exists(pair[0]), pair[0])
		if not ResourceLoader.exists(pair[0]):
			continue
		var img: Image = (load(pair[0]) as Texture2D).get_image()
		assert_eq(img.get_size(), pair[1], pair[0])
		assert_eq(img.get_pixel(0, 0).a, 0.0, "모서리 투명 " + pair[0])


## 169 §6: 바닥판(회색조, 바깥 둘레 투명)·작은 칩·안쪽 벽
func test_sparkle_fab_map2_art() -> void:
	var paths := {"res://assets/sprites/map/floor_plate.png": Vector2i(32, 27), "res://assets/sprites/map/turn_chip.png": Vector2i(24, 24),
		"res://assets/sprites/bg/match_backdrop.png": Vector2i(270, 304)}
	for p: String in paths:
		assert_true(ResourceLoader.exists(p), p)
		if not ResourceLoader.exists(p):
			continue
		var img: Image = (load(p) as Texture2D).get_image()
		assert_eq(img.get_size(), paths[p], p)
		if p.ends_with("match_backdrop.png"):
			assert_eq(img.get_pixel(0, 0).a, 1.0, "벽은 불투명")
			assert_eq(img.get_pixel(269, 303).a, 1.0)
		else:
			assert_eq(img.get_pixel(0, 0).a, 0.0, "모서리 투명 " + p)
	var plate: Image = (load("res://assets/sprites/map/floor_plate.png") as Texture2D).get_image()
	for x in 32:
		assert_eq(plate.get_pixel(x, 0).a, 0.0, "위 둘레 투명")
		assert_eq(plate.get_pixel(x, 26).a, 0.0, "아래 둘레 투명")
	var mid := plate.get_pixel(16, 12)
	assert_eq(mid.a, 1.0)
	assert_almost_eq(mid.r, mid.g, 0.001, "회색조 (구역 색으로 곱함)")
	assert_gt(mid.r, 0.9, "밝게 — 구역 색이 그대로 보이게")


func test_factory_backgrounds() -> void:
	# 7e 공장 배경 (43 §2)
	var sizes := {"title_bg": Vector2(360, 640), "lobby_bg": Vector2(360, 640), "match_wall": Vector2(360, 40),
		"match_belt": Vector2(38, 34), "match_pcb": Vector2(360, 384), "battle_hero": Vector2(192, 160)}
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


## 57 §2·59 §2: HUD·아래 버튼 줄 새 아이콘 — 32×32, 네 모서리 투명
func test_hud_icons() -> void:
	for n in Hud.NEW_ICONS + ActionBar.NEW_ICONS + LobbyScreen.NEW_ICONS + MatchScreen.NEW_ICONS + Overlay.NEW_ICONS + PassTab.NEW_ICONS + VolumeRow.NEW_ICONS:
		var path: String = UiKit.ICON_DIR + n + ".png"
		assert_true(ResourceLoader.exists(path), n)
		if not ResourceLoader.exists(path):
			continue
		var img: Image = load(path).get_image()
		assert_eq(img.get_size(), Vector2i(32, 32), n)
		for p in [Vector2i(0, 0), Vector2i(31, 0), Vector2i(0, 31), Vector2i(31, 31)]:
			assert_eq(img.get_pixelv(p).a, 0.0, "%s %s" % [n, p])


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


const WALL_ROOT := "res://assets/sprites/bg/"


func _wall_faces() -> Dictionary:
	var path := WALL_ROOT + "wall_faces.json"
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func test_wall_loop_strip() -> void:
	# 7w 벽 한 바퀴 (79 §2): 289×40. 끝 열 → 첫 열 차이(이음매)가 그림 안 이웃 열 차이 수준이다
	var path := WALL_ROOT + "match_wall_loop.png"
	assert_true(ResourceLoader.exists(path), path)
	if not ResourceLoader.exists(path):
		return
	var img := (load(path) as Texture2D).get_image()
	assert_eq(img.get_size(), Vector2i(289, 40))
	var worst := 0.0
	for x in img.get_width() - 1:
		worst = maxf(worst, _col_diff(img, x, x + 1))
	var seam := _col_diff(img, img.get_width() - 1, 0)
	assert_lt(seam, 0.3, "이음매")
	assert_lt(seam, worst, "이음매 ≤ 그림 안 이웃 열")


func _col_diff(img: Image, a: int, b: int) -> float:
	var sum := 0.0
	for y in img.get_height():
		var p := img.get_pixel(a, y)
		var q := img.get_pixel(b, y)
		sum += (absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)) / 3.0
	return sum / img.get_height()


func test_wall_faces_sheet() -> void:
	# 7w 얼굴 시트 (79 §2): 12대 × 4표정, 칸 10×7, 얼굴 칸이 벽 안
	var meta := _wall_faces()
	assert_false(meta.is_empty(), "wall_faces.json")
	if meta.is_empty():
		return
	var cell := Vector2i(int(meta["cell"][0]), int(meta["cell"][1]))
	assert_eq(cell, Vector2i(10, 7))
	var faces: Array = meta["faces"]
	assert_eq(faces.size(), 12)
	for f: Dictionary in faces:
		assert_between(int(f["x"]), 0, 289 - cell.x, "x")
		assert_between(int(f["y"]), 0, 40 - cell.y, "y")
	var tex := load(WALL_ROOT + "wall_faces.png") as Texture2D
	assert_not_null(tex)
	if tex:
		assert_eq(Vector2i(tex.get_size()), Vector2i(cell.x * 12, cell.y * WallFaces.EXPRS))


## 7w 리뷰 I-1: 얼굴 json이 휴대폰 빌드에 들어간다 (json은 리소스가 아니라 따로 넣어야 한다, 49 §1)
func test_wall_faces_json_is_exported() -> void:
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	var n := 0
	for line in cfg.split("\n"):
		if line.begins_with("include_filter="):
			n += 1
			assert_true(line.contains("assets/sprites/bg/wall_faces.json"), line)
	assert_gt(n, 0)


func test_wall_face_expressions_differ() -> void:
	# 기계마다 네 표정 칸이 서로 다르다
	var meta := _wall_faces()
	if meta.is_empty() or not ResourceLoader.exists(WALL_ROOT + "wall_faces.png"):
		fail_test("wall_faces 없음")
		return
	var img := (load(WALL_ROOT + "wall_faces.png") as Texture2D).get_image()
	var cw := int(meta["cell"][0])
	var ch := int(meta["cell"][1])
	for i in 12:
		var cells := []
		for e in WallFaces.EXPRS:
			cells.append(img.get_region(Rect2i(i * cw, e * ch, cw, ch)).get_data())
		for a in cells.size():
			for b in range(a + 1, cells.size()):
				assert_true(cells[a] != cells[b], "기계 %d 표정 %d·%d 같음" % [i, a, b])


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
			if fl["axis"] == "frames":
				assert_eq(tex.get_size(), Vector2(17 * int(fl["w"]), int(fl["h"])), fl["tex"] + " 17장")
			elif fl["axis"] == "x":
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


## 53 §2: 위쪽 벨트 곡선은 새로 그린 17장 (흐른 거리 d mod 17)
func _upper_curve() -> Dictionary:
	var root := "res://assets/sprites/bg/title/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + "belts.json"))
	var upper: Dictionary = data["lanes"].filter(func(l: Dictionary) -> bool: return l["name"] == "upper")[0]
	var fr: Array = upper["floors"].filter(func(fl: Dictionary) -> bool: return fl["axis"] == "frames")
	assert_eq(fr.size(), 1, "곡선 frames 바닥 하나")
	if fr.is_empty():
		return {}
	var img := (load(root + fr[0]["tex"] + ".png") as Texture2D).get_image()
	img.convert(Image.FORMAT_RGBA8)
	return {"lane": upper, "fl": fr[0], "img": img}


## 곡선 장 f의 그림 좌표 (x, y) 색 (상자 밖이면 투명)
func _curve_px(c: Dictionary, f: int, x: int, y: int) -> Color:
	var fl: Dictionary = c["fl"]
	var q := Vector2i(x - int(fl["x"]), y - int(fl["y"]))
	if q.x < 0 or q.y < 0 or q.x >= int(fl["w"]) or q.y >= int(fl["h"]):
		return Color(0, 0, 0, 0)
	var col := (c["img"] as Image).get_pixel(f * int(fl["w"]) + q.x, q.y)
	return col if col.a > 0.5 else Color(0, 0, 0, 0)  # 투명 칸의 색 값은 가져오기가 바꿀 수 있어 하나로


func _chipish(c: Color) -> bool:
	var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
	return c.a > 0.5 and sat > 0.45 and c.r > c.g


func test_title_upper_curve_has_no_chip() -> void:
	var c := _upper_curve()
	if c.is_empty():
		return
	var fl: Dictionary = c["fl"]
	# 장마다 칩 색 없음
	for f in 17:
		var n := 0
		for y in int(fl["h"]):
			for x in int(fl["w"]):
				if _chipish(_curve_px(c, f, int(fl["x"]) + x, int(fl["y"]) + y)):
					n += 1
		assert_eq(n, 0, "장 %d 칩 색" % f)
	# 원본 위에 아래 덮개 + 곡선 0장: 곡선에 박혀 있던 칩(124~160, 476~508)과 그 왼쪽 칩(u2, 78~128, 480~494) 자리에 칩 색 없음
	var base := (load("res://assets/sprites/bg/title_bg.png") as Texture2D).get_image()
	base.convert(Image.FORMAT_RGBA8)
	var root := "res://assets/sprites/bg/title/"
	for o: Dictionary in c["lane"]["under"]:
		var u := (load(root + o["tex"] + ".png") as Texture2D).get_image()
		u.convert(Image.FORMAT_RGBA8)
		base.blend_rect(u, Rect2i(Vector2i.ZERO, u.get_size()), Vector2i(o["x"], o["y"]))
	var one := (c["img"] as Image).get_region(Rect2i(0, 0, int(fl["w"]), int(fl["h"])))
	base.blend_rect(one, Rect2i(Vector2i.ZERO, one.get_size()), Vector2i(fl["x"], fl["y"]))
	for r: Rect2i in [Rect2i(124, 476, 36, 32), Rect2i(78, 480, 50, 14)]:
		var n := 0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if _chipish(base.get_pixel(x, y)):
					n += 1
		assert_eq(n, 0, "%s 칩 색" % r)


func test_title_upper_curve_flows_on_surface_only() -> void:
	var c := _upper_curve()
	if c.is_empty():
		return
	var fl: Dictionary = c["fl"]
	var floor1 := (load("res://assets/sprites/bg/title/belt_upper_floor1.png") as Texture2D).get_image()
	floor1.convert(Image.FORMAT_RGBA8)
	var pal := {}
	for y in floor1.get_height():
		for x in floor1.get_width():
			pal[floor1.get_pixel(x, y).to_html()] = true
	var moving := 0
	for y in int(fl["h"]):
		for x in int(fl["w"]):
			var gx := int(fl["x"]) + x
			var gy := int(fl["y"]) + y
			var first := _curve_px(c, 0, gx, gy)
			for f in range(1, 17):
				var cf := _curve_px(c, f, gx, gy)
				if cf != first:
					moving += 1
					assert_true(pal.has(cf.to_html()) and pal.has(first.to_html()),
						"(%d, %d) 바뀌는 칸은 바닥 무늬 색뿐 (테두리·레일은 고정)" % [gx, gy])
					break
	assert_gt(moving, 100, "곡선 바닥이 흐름")


func test_title_upper_curve_joins_floors() -> void:
	var c := _upper_curve()
	if c.is_empty():
		return
	var fl: Dictionary = c["fl"]
	assert_eq(int(fl["x"]) + int(fl["w"]), 166, "오른쪽 끝 = 위 바닥 시작")
	assert_eq(int(fl["x"]), 128, "왼쪽 끝 = 가운데 바닥 끝")
	var base := (load("res://assets/sprites/bg/title_bg.png") as Texture2D).get_image()
	base.convert(Image.FORMAT_RGBA8)
	var floor1 := (load("res://assets/sprites/bg/title/belt_upper_floor1.png") as Texture2D).get_image()
	floor1.convert(Image.FORMAT_RGBA8)
	var mid: Dictionary = c["lane"]["floors"].filter(func(f: Dictionary) -> bool: return f["tex"] == "belt_upper_floor1")[0]
	assert_eq([int(mid["x"]), int(mid["y"]), int(mid["w"]), int(mid["h"])], [78, 494, 50, 14], "가운데 바닥은 위 테두리·레일을 덮지 않음")
	for d in 17:
		# 테두리·레일 행은 옆 벨트의 깨끗한 열과 같은 색
		for y: int in [462, 463, 464, 465, 479, 480]:
			assert_eq(_curve_px(c, d, 165, y), base.get_pixel(170, y), "d %d 오른쪽 이음 행 %d" % [d, y])
		for y: int in [491, 492, 493, 508, 509, 510, 511, 512]:
			assert_eq(_curve_px(c, d, 128, y), base.get_pixel(120, y), "d %d 왼쪽 이음 행 %d" % [d, y])
		# 바닥 무늬: 가운데 바닥 x 127은 조각 (49 + d) 열 → 곡선 x 128은 (50 + d) 열, x 165는 (15 + d) 열
		assert_eq(_curve_px(c, d, 128, 500), floor1.get_pixel((50 + d) % 17, 500 - 494), "d %d 왼쪽 무늬" % d)
		assert_eq(_curve_px(c, d, 165, 471), floor1.get_pixel((15 + d) % 17, 471 - 465), "d %d 오른쪽 무늬" % d)


func test_title_upper_curve_keeps_building_outline() -> void:
	# 53 최종 리뷰 I-1: 옛 흔적 채우기가 초록 건물 윤곽선(x 163~165)을 넘어 건물 면 청록을 밖으로 끌어오지 않는다
	var c := _upper_curve()
	if c.is_empty():
		return
	var base := (load("res://assets/sprites/bg/title_bg.png") as Texture2D).get_image()
	base.convert(Image.FORMAT_RGBA8)
	var face := [Color.html("7cbfa6"), Color.html("6bc7a6")]
	var leaked := []
	for y in range(455, 520):
		for x in range(128, 165):
			var n := _curve_px(c, 0, x, y)
			if n.a > 0.5 and n in face and not base.get_pixel(x, y) in face:
				leaked.append(Vector2i(x, y))
	assert_eq(leaked, [], "건물 면 색이 윤곽선 밖에 새로 생김")


func test_title_upper_chips_ride_on_curve() -> void:
	var c := _upper_curve()
	if c.is_empty():
		return
	var path: Array = c["lane"]["path"]
	var pts := PackedVector2Array()
	for p: Array in path:
		pts.append(Vector2(p[0], p[1]))
	var total := AmbientLayer.path_length(pts)
	var on := 0
	for s in range(0, int(total)):
		var p := AmbientLayer.path_point(pts, s)
		if p.x < 129 or p.x >= 165:
			continue
		# 칩 가운데 아래 3px이 곡선 벨트 위 (칩은 가운데선보다 조금 위에 실림)
		assert_gt(_curve_px(c, 0, floori(p.x), floori(p.y) + 3).a, 0.5, "칩 길 %s" % p)
		on += 1
	assert_gt(on, 20)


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



## 63 §3: UI 부품 한 벌 — kit.json의 스킨 13장 (109: 카드 막대 셋 더함), 모서리 투명·가운데 불투명, 여백 합 < 크기, 늘어나는 칸이 한결같다
func test_ui_kit_skins() -> void:
	var path := UiTheme.KIT_DIR + "kit.json"
	assert_true(FileAccess.file_exists(path))
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	# 159 §2: 젤리 버튼 8색 + 눌린 그림 8 + 꺼짐 btn_off → 22, 161 §3: 칩 카드 5장 → 27, 163 §3: PCB 판 → 28, 165 §2: 노란 카드 → 29, 171 §2: 검은 뒷면 카드 → 30,
	# 15 §5 바뀜 1: 소리 크기 슬라이더 홈 + 채움 2색 → 33
	assert_eq(m.size(), 33)
	for n in ["slider_track", "slider_fill_green", "slider_fill_orange"]:
		assert_true(m.has(n), n)
	assert_true(m.has("card_yellow"))
	assert_true(m.has("card_black"))
	assert_true(m.has("pcb_board"))
	for g in UiTheme.GRADE_KITS:
		assert_true(m.has("card_" + g.trim_prefix("btn_")), g)
	for n in UiTheme.BUTTON_KITS.values() + ["btn_yellow", "btn_grey", "panel_cream", "panel_mint", "bar_track", "bar_green", "bar_blue", "btn_off"]:
		assert_true(m.has(n), n)
	for n: String in m:
		var tex: Texture2D = load(UiTheme.KIT_DIR + n + ".png")
		assert_not_null(tex, n)
		if tex == null:
			continue
		var img := tex.get_image()
		var w := img.get_width()
		var h := img.get_height()
		var s := int(m[n]["side"])
		var t := int(m[n]["top"])
		var b := int(m[n]["bottom"])
		assert_lt(2 * s, w, n)
		assert_lt(t + b, h, n)
		for p in [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1)]:
			assert_eq(img.get_pixelv(p).a, 0.0, "%s %s" % [n, p])
		assert_eq(img.get_pixel(w / 2, h / 2).a, 1.0, n)
		var bad := false
		for x in (range(s, w - s) if n != "pcb_board" else []):
			for y in h:
				if not _same_px(img.get_pixel(x, y), img.get_pixel(w / 2, y)):
					bad = true
		var my := (t + h - b) / 2
		# 젤리 버튼(159 §2)은 세로 가운데 칸에 광택 띠가 있어 버튼 높이에 비례해 늘어난다 → 가로 열만 본다
		# 칩 카드는 양옆 핀을 뺐다 (9n 뒤 PCB 판 위에서 거슬림) → 세로도 한결같다
		# PCB 판은 가운데가 반복 무늬 (163 §3)
		for y in (range(t, h - b) if not (n.begins_with("btn_") or n == "pcb_board") else []):
			for x in w:
				if not _same_px(img.get_pixel(x, y), img.get_pixel(x, my)):
					bad = true
		assert_false(bad, "%s 늘어나는 칸이 한결같다" % n)


## 159 §2: 젤리 버튼 — 면 색(가운데) = 등급 색, 가운데 칸 위쪽이 광택(면보다 밝음), 아래 턱(면보다 어두움),
## 가로로 늘어나는 열은 한결같다 (세로 가운데 칸은 광택 띠가 비례해 늘도록 두 색)
func test_jelly_button_shape() -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UiTheme.KIT_DIR + "kit.json"))
	for g in UiTheme.GRADE_KITS.size():
		var img: Image = (load(UiTheme.KIT_DIR + UiTheme.GRADE_KITS[g] + ".png") as Texture2D).get_image()
		assert_eq(img.get_pixel(img.get_width() / 2, img.get_height() / 2), ViewPalette.grade_color(g), UiTheme.GRADE_KITS[g])
	for k: String in UiTheme.BUTTON_KITS.values() + ["btn_yellow", "btn_grey"]:
		var img: Image = (load(UiTheme.KIT_DIR + k + ".png") as Texture2D).get_image()
		var x := img.get_width() / 2
		var t := int(m[k]["top"])
		var b := int(m[k]["bottom"])
		var face := img.get_pixel(x, img.get_height() / 2)
		var gloss := img.get_pixel(x, t + 1)
		var lip := img.get_pixel(x, img.get_height() - b + (b / 2))
		assert_gt(gloss.get_luminance(), face.get_luminance() + 0.05, "%s 광택" % k)
		assert_lt(lip.get_luminance(), face.get_luminance() - 0.08, "%s 턱" % k)
	var off: Image = (load(UiTheme.KIT_DIR + "btn_off.png") as Texture2D).get_image()
	assert_lt(off.get_pixel(off.get_width() / 2, off.get_height() / 2).s, 0.15, "꺼짐은 색이 빠진 회색")


## 완전 투명끼리는 같다 (가져오기의 fix_alpha_border가 투명 픽셀 RGB를 이웃 색으로 채움)
func _same_px(a: Color, b: Color) -> bool:
	return a == b or (a.a == 0.0 and b.a == 0.0)


## 83 §2: 상점 그림 10장 — 64×64, 내용 있음, 네 모서리 투명
func test_shop_art() -> void:
	for k in ["box_normal", "box_rare", "box_legendary", "dia_s", "dia_m", "dia_l", "dia_xl", "dia_xxl", "gold_pile", "ad_free", "pass", "starter_pack"]:
		var tex := ShopLayout.art(k)
		assert_not_null(tex, k)
		if tex == null:
			continue
		var img := tex.get_image()
		assert_eq(img.get_size(), Vector2i(64, 64), k)
		var used := img.get_used_rect()
		assert_gt(used.size.x * used.size.y, 900, "%s 내용" % k)
		for c in [Vector2i(0, 0), Vector2i(63, 0), Vector2i(0, 63), Vector2i(63, 63)]:
			assert_lt(img.get_pixelv(c).a, 0.1, "%s 모서리 투명" % k)


## 다이아 보석 색의 평균 색상 (파랑~청록, 채도·밝기 있는 칸만)
func _gem_hue(tex: Texture2D) -> float:
	var img := tex.get_image()
	var sum := 0.0
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.8 and c.h > 0.4 and c.h < 0.72 and c.s > 0.3 and c.v > 0.35:
				sum += c.h
				n += 1
	return sum / maxf(1.0, n)


## 87 §3: 큰 묶음 다이아도 기존 묶음과 같은 청록 계열 (개발자 지적: 새 그림만 파랑)
func test_diamond_art_same_gem_color() -> void:
	var base := 0.0
	for k in ["dia_s", "dia_m", "dia_l"]:
		base += _gem_hue(ShopLayout.art(k)) / 3.0
	for k in ["dia_xl", "dia_xxl"]:
		assert_almost_eq(_gem_hue(ShopLayout.art(k)), base, 0.03, "%s 보석 색" % k)


## 8r (121 §3): 스킬 효과 시트 9장, 가로 7프레임
func test_skill_fx_sheets() -> void:
	for n in ["skill_burst", "skill_crit", "skill_aoe", "skill_haste", "skill_buff", "skill_slow", "skill_stun", "skill_zap", "skill_execute"]:
		var t := EffectLayer.fx_texture(n)
		assert_not_null(t, n)
		if t != null:
			assert_eq(t.get_width(), t.get_height() * 7, n)


## 139 §2: 초록 기계 얼굴 조각 — 상자 크기·불투명, 볼은 원본 그대로, 테두리에서 바뀐 칸은 바깥 이웃이 화면 바탕 (요소가 잘리지 않음)
func test_lobby_face_pieces() -> void:
	var bg := (load("res://assets/sprites/bg/lobby_bg.png") as Texture2D).get_image()
	var cheek := Color8(0xd4, 0x6c, 0x5f)
	var screen := [Color8(0x54, 0x76, 0x91), Color8(0x41, 0x52, 0x6d)]
	for n in ["face_open", "face_talk", "face_wink", "face_wow"]:
		var path := "res://assets/sprites/bg/lobby/%s.png" % n
		assert_true(ResourceLoader.exists(path), n)
		if not ResourceLoader.exists(path):
			continue
		var img := (load(path) as Texture2D).get_image()
		assert_eq(img.get_size(), Vector2i(40, 27), n)
		var bad_alpha := 0
		var cut := 0
		var cheek_diff := 0
		for y in 27:
			for x in 40:
				var c := img.get_pixel(x, y)
				var o := bg.get_pixel(292 + x, 121 + y)
				if c.a < 1.0:
					bad_alpha += 1
				if not c.is_equal_approx(o):
					for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
						var q := Vector2i(x, y) + d
						if q.x < 0 or q.y < 0 or q.x >= 40 or q.y >= 27:
							var out := bg.get_pixelv(Vector2i(292, 121) + q)
							if not (out.is_equal_approx(screen[0]) or out.is_equal_approx(screen[1])):
								cut += 1
				var in_mouth := x + 292 >= 300 and x + 292 < 323
				if o.is_equal_approx(cheek) and not in_mouth and not c.is_equal_approx(o):
					cheek_diff += 1
		assert_eq(bad_alpha, 0, "%s 불투명" % n)
		assert_eq(cut, 0, "%s 테두리에서 요소가 잘림" % n)
		assert_eq(cheek_diff, 0, "%s 볼" % n)


## 140 최종 리뷰 I-1: 긴 화면(1080×2424)은 그림 x 322.6까지만 보인다 → 윙크는 보이는 쪽(왼쪽)에서 뜬 눈과 달라야 한다
func test_lobby_wink_visible_on_tall_screen() -> void:
	var o := (load("res://assets/sprites/bg/lobby/face_open.png") as Texture2D).get_image()
	var w := (load("res://assets/sprites/bg/lobby/face_wink.png") as Texture2D).get_image()
	var diff := 0
	for y in 27:
		for x in 322 - 292:
			if not o.get_pixel(x, y).is_equal_approx(w.get_pixel(x, y)):
				diff += 1
	assert_gt(diff, 10, "보이는 쪽에서 다른 칸 %d" % diff)


## 171 §2: 상자 결과 카드 뒷면 가운데 금색 반짝 표시 (코드로 그린 픽셀 그림, 1 그림 픽셀 = 6px)
func test_card_back_mark() -> void:
	var tex: Texture2D = load("res://assets/sprites/ui/card_back_mark.png")
	assert_not_null(tex)
	if tex == null:
		return
	assert_eq(tex.get_size(), Vector2(96, 96))
	var img := tex.get_image()
	assert_lt(img.get_pixel(0, 0).a, 0.5, "모서리 투명")
	assert_gt(img.get_pixel(48, 48).a, 0.5, "가운데 불투명")


## 15 §5 바뀜 1: 슬라이더 손잡이 — 68×68 동그라미, 네 모서리 투명, 가운데 불투명
func test_volume_knob() -> void:
	var path := UiTheme.KIT_DIR + "slider_knob.png"
	assert_true(ResourceLoader.exists(path))
	var img: Image = load(path).get_image()
	assert_eq(img.get_size(), Vector2i(VolumeSlider.KNOB, VolumeSlider.KNOB))
	for q in [Vector2i(0, 0), Vector2i(67, 0), Vector2i(0, 67), Vector2i(67, 67)]:
		assert_eq(img.get_pixelv(q).a, 0.0, str(q))
	assert_eq(img.get_pixel(34, 34).a, 1.0)
	var t: Image = load(UiTheme.KIT_DIR + "slider_track.png").get_image()
	assert_eq(t.get_height(), VolumeSlider.TRACK_H, "홈 높이 = 그리는 높이 (세로로 늘리지 않음)")
	var f: Image = load(UiTheme.KIT_DIR + "slider_fill_green.png").get_image()
	assert_eq(f.get_height(), VolumeSlider.FILL_H)
	assert_eq(VolumeSlider.TRACK_H - 2 * VolumeSlider.TRACK_OL, VolumeSlider.FILL_H, "채움 = 홈 안쪽")


## 183 §4: 패스 단계 동그라미 — 44×44, 네 모서리 투명, 가운데 불투명, 켜진 것이 더 밝다
func test_pass_nodes() -> void:
	var lum := []
	for n in ["pass_node_on", "pass_node_off"]:
		var path: String = UiKit.ICON_DIR + n + ".png"
		assert_true(ResourceLoader.exists(path), n)
		if not ResourceLoader.exists(path):
			return
		var img: Image = load(path).get_image()
		assert_eq(img.get_size(), Vector2i(44, 44), n)
		for q in [Vector2i(0, 0), Vector2i(43, 0), Vector2i(0, 43), Vector2i(43, 43)]:
			assert_eq(img.get_pixelv(q).a, 0.0, "%s %s" % [n, q])
		var c := img.get_pixel(22, 24)
		assert_eq(c.a, 1.0, n)
		lum.append(c.get_luminance())
	assert_gt(lum[0], lum[1], "켜진 동그라미가 더 밝다")
