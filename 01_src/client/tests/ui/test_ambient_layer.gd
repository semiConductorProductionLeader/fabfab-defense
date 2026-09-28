extends GutTest
## 구현사항 45 §3: 움직이는 배경 층

const CFG := {
	"clouds": [{"tex": "cloud_a", "x": 20.0, "y": 40.0, "speed": 5.0}],
	"puffs": [Vector2(100, 200), Vector2(200, 300)],
	"sparkles": [Vector2(50, 500)],
	"drone_y": 70.0,
}


func _layer(cfg: Dictionary = CFG, size := Vector2(1080, 1920)) -> AmbientLayer:
	var l := AmbientLayer.new(cfg, size)
	add_child_autofree(l)
	return l


func _center(r: TextureRect) -> Vector2:
	return r.position + r.size * r.scale / 2.0


func test_ignores_input() -> void:
	assert_eq(_layer().mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_to_screen_matches_cover_background() -> void:
	var l := _layer()
	assert_almost_eq(l.pixel_scale, 3.0, 0.001)
	assert_eq(l.to_screen(Vector2(10, 20)), Vector2(30, 60))
	# 긴 화면: 세로에 맞춰 늘고 좌우는 가운데 맞춤 (배경 KEEP_ASPECT_COVERED와 같음)
	l.fit(Vector2(1080, 2400))
	assert_almost_eq(l.pixel_scale, 2400.0 / 640.0, 0.001)
	var p := l.to_screen(Vector2(180, 320))
	assert_almost_eq(p.x, 540.0, 0.01)
	assert_almost_eq(p.y, 1200.0, 0.01)


func test_builds_pieces() -> void:
	var l := _layer()
	assert_eq(l.clouds.size(), 1)
	assert_eq(l.puffs.size(), 4, "곳마다 2덩이")
	assert_eq(l.sparkles.size(), 1)
	assert_not_null(l.drone)
	for r in l.clouds + l.puffs + l.sparkles + [l.drone]:
		assert_eq(r.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(r.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_cloud_drifts_right_and_wraps() -> void:
	assert_almost_eq(AmbientLayer.cloud_x(20.0, 5.0, 2.0, 64.0), 30.0, 0.001)
	# 오른쪽 끝(360)을 넘으면 왼쪽 밖(-64)에서 다시
	assert_almost_eq(AmbientLayer.cloud_x(350.0, 10.0, 2.0, 64.0), -54.0, 0.001)
	var l := _layer()
	var x0 := l.clouds[0].position.x
	l.advance(2.0)
	assert_almost_eq(l.clouds[0].position.x - x0, 30.0, 0.01, "5 그림px/초 × 2초 × 배율 3")
	assert_almost_eq(l.clouds[0].position.y, 120.0, 0.01)


func test_puff_rises_grows_and_fades() -> void:
	assert_almost_eq(AmbientLayer.puff_alpha(0.0), 0.0, 0.001)
	assert_almost_eq(AmbientLayer.puff_alpha(0.5), 0.5, 0.001)
	assert_almost_eq(AmbientLayer.puff_alpha(0.99), 0.01, 0.001)
	var l := _layer()
	l.advance(0.3)  # 곳 0 첫 덩이 p = 0.1
	var a := l.puffs[0]
	var c1 := _center(a)
	var s1 := a.scale.x
	l.advance(0.9)  # p = 0.4
	var c2 := _center(a)
	assert_lt(c2.y, c1.y, "위로 올라감")
	assert_gt(c2.x, c1.x, "오른쪽으로 흐름")
	assert_gt(a.scale.x, s1, "커짐")
	# 가운데 = 굴뚝 입구 + (4p, -28p) 그림px
	assert_almost_eq(c2.x, (100.0 + 4.0 * 0.4) * 3.0, 0.1)
	assert_almost_eq(c2.y, (200.0 - 28.0 * 0.4) * 3.0, 0.1)


func test_puffs_are_offset() -> void:
	var l := _layer()
	l.advance(0.3)
	# 같은 곳 두 덩이는 반 주기 차이, 곳마다 0.37 어긋남 → 모두 다른 자리
	assert_ne(_center(l.puffs[0]).y, _center(l.puffs[1]).y)
	assert_ne(l.puffs[0].modulate.a, l.puffs[2].modulate.a)


func test_sparkle_twinkles() -> void:
	assert_almost_eq(AmbientLayer.sparkle_alpha(0.25), 1.0, 0.001)
	assert_almost_eq(AmbientLayer.sparkle_alpha(0.75), 0.0, 0.001)
	var l := _layer()
	l.advance(0.6)  # p = 0.25
	assert_almost_eq(l.sparkles[0].modulate.a, 1.0, 0.01)
	l.advance(1.2)  # p = 0.75
	assert_almost_eq(l.sparkles[0].modulate.a, 0.0, 0.01)
	assert_almost_eq(_center(l.sparkles[0]).x, 150.0, 0.1)


func test_drone_waits_then_crosses_then_hides() -> void:
	var l := _layer()
	l.advance(0.0)
	assert_false(l.drone.visible, "처음 3초는 숨음")
	l.advance(3.0 + 4.5)  # 건너는 중간
	assert_true(l.drone.visible)
	var cx := _center(l.drone).x / 3.0
	assert_almost_eq(cx, -48.0 + 408.0 * 0.5 + 24.0, 0.5, "왼쪽 밖에서 오른쪽 밖으로 곧게")
	var x1 := l.drone.position.x
	l.advance(1.0)
	assert_gt(l.drone.position.x, x1)
	l.advance(4.0)  # 드론 시간 9.5 > 9
	assert_false(l.drone.visible)
	l.advance(16.0 - 9.5)  # 다음 주기 시작
	assert_true(l.drone.visible)


func test_drone_frames_cycle() -> void:
	var l := _layer()
	l.advance(3.0)
	var atlas := l.drone.texture as AtlasTexture
	assert_not_null(atlas)
	var r0 := atlas.region.position.x
	l.advance(0.125)
	assert_ne(atlas.region.position.x, r0)
	assert_eq(atlas.region.size, Vector2(48, 48))


func test_missing_textures_skip_pieces() -> void:
	var cfg := {
		"clouds": [{"tex": "no_such_cloud", "x": 0.0, "y": 0.0, "speed": 1.0}],
		"puffs": [Vector2(1, 1)], "sparkles": [Vector2(2, 2)], "drone_y": 10.0,
		"puff_tex": "no_such", "sparkle_tex": "no_such", "drone_tex": "no_such",
	}
	var l := _layer(cfg)
	assert_eq(l.clouds.size(), 0)
	assert_eq(l.puffs.size(), 0)
	assert_eq(l.sparkles.size(), 0)
	assert_null(l.drone)
	l.advance(5.0)  # 조각이 없어도 멀쩡히 돈다
	assert_eq(l.get_child_count(), 0)


func test_no_drone_without_drone_y() -> void:
	var l := _layer({"puffs": [Vector2(1, 1)]})
	assert_null(l.drone)
	assert_eq(l.clouds.size(), 0)


func test_fit_keeps_time_and_repositions() -> void:
	var l := _layer()
	l.advance(1.0)
	l.fit(Vector2(1080, 2400))
	assert_almost_eq(l.time, 1.0, 0.001)
	assert_eq(l.size, Vector2(1080, 2400))
	var s := 2400.0 / 640.0
	var off_x := (1080.0 - 360.0 * s) / 2.0
	assert_almost_eq(l.clouds[0].position.y, 40.0 * s, 0.1)
	assert_almost_eq(l.clouds[0].position.x, off_x + 25.0 * s, 0.1)
	assert_almost_eq(l.clouds[0].scale.x, s, 0.001)


func test_title_and_lobby_configs() -> void:
	# 45 §3-3: 타이틀 구름 3(47 §4부터 뒤층)·김 5·반짝이 2(49 §1)·드론, 로비 김 2·반짝이 4
	assert_eq(AmbientLayer.TITLE_BACK["clouds"].size(), 3)
	assert_eq(AmbientLayer.TITLE["puffs"].size(), 5)
	assert_eq(AmbientLayer.TITLE["sparkles"].size(), 2)
	# 49 §1: 움직이는 칩으로 바뀌어 지운 칩 자리에는 반짝이가 없다
	for gone: Vector2 in [Vector2(105, 485), Vector2(262, 462), Vector2(142, 490), Vector2(103, 540)]:
		assert_false(AmbientLayer.TITLE["sparkles"].has(gone), str(gone))
	assert_true(AmbientLayer.TITLE.has("drone_y"))
	for c: Dictionary in AmbientLayer.TITLE_BACK["clouds"]:
		assert_lt(float(c["y"]), 190.0, "하늘 띠에서 출발")
	assert_false(AmbientLayer.LOBBY.has("clouds"))
	assert_false(AmbientLayer.LOBBY.has("drone_y"))
	assert_eq(AmbientLayer.LOBBY["puffs"].size(), 2)
	assert_eq(AmbientLayer.LOBBY["sparkles"].size(), 3)
	assert_false(AmbientLayer.LOBBY["sparkles"].has(Vector2(44, 510)), "71 §2-4: 움직이는 경사 동전 자리")


func test_config_points_visible_on_tall_screen() -> void:
	# 최종 리뷰 I-1: 긴 화면(1080×2424, 17 §5a)은 그림 좌우를 약 37px씩 잘라낸다 → 조각은 그림 x 40~320 안
	for cfg: Dictionary in [AmbientLayer.TITLE, AmbientLayer.LOBBY]:
		for p: Vector2 in cfg.get("puffs", []) + cfg.get("sparkles", []):
			assert_between(p.x, AmbientLayer.SAFE_X.x, AmbientLayer.SAFE_X.y, str(p))
	var l := _layer(AmbientLayer.LOBBY, Vector2(1080, 2424))
	for r in l.puffs + l.sparkles:
		var c := _center(r)
		assert_between(c.x, 0.0, 1080.0, "화면 안")


# ---- 7g 오가는 구름·깜빡임 (구현사항 47 §3) ----

const TITLE_ROOT := "res://assets/sprites/bg/title/"


func test_sway_offset() -> void:
	# edge 0: A sin(2πt/P + φ), i = 0 → P 18, φ 0
	assert_almost_eq(AmbientLayer.sway_dx(0, 0, 4.5), 12.0, 0.001)
	assert_almost_eq(AmbientLayer.sway_dx(0, 0, 13.5), -12.0, 0.001)
	# i = 1 → P 20.5, φ 1.1
	assert_almost_eq(AmbientLayer.sway_dx(1, 0, 2.0), 12.0 * sin(TAU * 2.0 / 20.5 + 1.1), 0.001)
	# 가장자리 구름은 바깥쪽으로만 (0 ~ A)
	for t in [0.0, 3.0, 9.0, 11.0, 17.0]:
		assert_between(AmbientLayer.sway_dx(0, -1, t), -12.0, 0.0)
		assert_between(AmbientLayer.sway_dx(0, 1, t), 0.0, 12.0)
	assert_almost_eq(AmbientLayer.sway_dx(0, 1, 9.0), 12.0, 0.001)


func test_sway_clouds_placed() -> void:
	var cfg := {"sway": [{"tex": TITLE_ROOT + "cloud_0.png", "x": 138.0, "y": 4.0, "edge": 0}]}
	var l := _layer(cfg)
	assert_eq(l.sways.size(), 1)
	var r := l.sways[0]
	assert_eq(r.position, Vector2(138 * 3, 12))
	assert_eq(r.scale, Vector2(3, 3))
	l.advance(4.5)
	assert_almost_eq(r.position.x, (138.0 + 12.0) * 3.0, 0.01)
	assert_eq(r.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)


func test_blinks_show_briefly() -> void:
	var cfg := {"blinks": [
		{"tex": TITLE_ROOT + "blink_0.png", "x": 244.0, "y": 368.0},
		{"tex": TITLE_ROOT + "blink_1.png", "x": 314.0, "y": 500.0},
	]}
	var l := _layer(cfg)
	assert_eq(l.blinks.size(), 2)
	assert_eq(l.blinks[0].position, Vector2(244 * 3, 368 * 3))
	assert_eq(l.blinks[0].scale, Vector2(3, 3))
	assert_true(l.blinks[0].visible, "t 0: 첫 얼굴 감음")
	assert_false(l.blinks[1].visible, "둘째는 1.37초 어긋남")
	l.advance(0.2)
	assert_false(l.blinks[0].visible)
	l.advance(4.0 - 1.37 - 0.2 + 0.05)  # 둘째 t + 1.37 = 4.05 → 0.05
	assert_true(l.blinks[1].visible)
	assert_false(l.blinks[0].visible)


func test_res_paths_and_missing() -> void:
	assert_not_null(FactoryDeco.texture(TITLE_ROOT + "cloud_0.png"))
	assert_null(FactoryDeco.texture("res://no/such.png"))
	var l := _layer({"sway": [{"tex": "res://no/such.png", "x": 0.0, "y": 0.0, "edge": 0}],
		"blinks": [{"tex": "res://no/such.png", "x": 0.0, "y": 0.0}]})
	assert_eq(l.sways.size(), 0)
	assert_eq(l.blinks.size(), 0)
	l.advance(1.0)
	assert_eq(l.get_child_count(), 0)


func test_title_front_back_configs() -> void:
	# 47 §4: 귀여운 구름은 뒤층으로, 앞층은 김·반짝이·드론·깜빡임
	assert_eq(AmbientLayer.TITLE_BACK["clouds"].size(), 3)
	assert_false(AmbientLayer.TITLE.has("clouds"))
	assert_eq(AmbientLayer.TITLE["blinks"].size(), 3)
	assert_true(AmbientLayer.TITLE.has("drone_y"))


func test_a_back_cloud_passes_behind_chimneys() -> void:
	# 최종 리뷰 I-2 (47 §4): 뒤층 구름 중 하나는 마을(굴뚝 꼭대기, 그림 y 205~)에 걸려 건물 뒤로 지나간다
	var town := (load(UiTheme.TITLE_TOWN) as Texture2D).get_image()
	var behind := false
	for c: Dictionary in AmbientLayer.TITLE_BACK["clouds"]:
		var tex := FactoryDeco.texture(c["tex"])
		var y0 := int(c["y"])
		for y in range(y0, mini(640, y0 + int(tex.get_height()))):
			for x in 360:
				if town.get_pixel(x, y).a > 0.5:
					behind = true
	assert_true(behind)


# ---- 7h 타이틀 컨베이어 (구현사항 49 §3) ----

## 실제 에셋 텍스처로 만든 작은 설정 (json 대신 사전을 바로 넘긴다)
const BELT_DATA := {
	"speed": 8.0, "gap": 42,
	"chips": [{"name": "chip_0", "w": 29, "h": 19}, {"name": "chip_1", "w": 29, "h": 18}],
	"lanes": [
		{"name": "a", "clip": [0, 540, 100, 19],
			"floors": [{"tex": "belt_bottom_floor0", "x": 0, "y": 540, "w": 100, "h": 19, "axis": "x", "dir": 1}],
			"path": [[-20, 549], [120, 549]], "fade": [0, 0],
			"under": [{"tex": "belt_bottom_under0", "x": 80, "y": 520}],
			"over": [{"tex": "belt_right_over0", "x": 88, "y": 514}]},
		{"name": "b", "clip": [40, 470, 40, 70],
			"floors": [{"tex": "belt_stair_floor0", "x": 41, "y": 478, "w": 32, "h": 62, "axis": "y", "dir": -1}],
			"path": [[60, 470], [60, 500], [100, 500]], "fade": [10, 20],
			"under": [], "over": []},
	],
}


func _belt_layer(data: Dictionary = BELT_DATA) -> AmbientLayer:
	return _layer({"belts": data})


func test_belt_lanes_are_clipped_boxes() -> void:
	var l := _belt_layer()
	assert_eq(l.belt_boxes.size(), 2)
	var b := l.belt_boxes[0]
	assert_true(b.clip_contents)
	assert_eq(b.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(b.position, Vector2(0, 540 * 3))
	assert_eq(b.size, Vector2(100 * 3, 19 * 3))
	assert_eq(l.belt_boxes[1].position, Vector2(40 * 3, 470 * 3))
	# 긴 화면: 배경과 같은 덮기 식
	l.fit(Vector2(1080, 2424))
	var s := 2424.0 / 640.0
	assert_almost_eq(b.position.x, (1080.0 - 360.0 * s) / 2.0, 0.01)
	assert_almost_eq(b.size.x, 100.0 * s, 0.01)


func test_belt_floor_scrolls_forward_on_x() -> void:
	var l := _belt_layer()
	var fl: TextureRect = l.belt_floors[0][0]
	var fbox := fl.get_parent() as Control
	assert_true(fbox.clip_contents, "바닥마다 잘라 보임")
	assert_eq(fbox.position, Vector2.ZERO)
	assert_eq(fbox.size, Vector2(100 * 3, 19 * 3))
	assert_eq(fl.stretch_mode, TextureRect.STRETCH_TILE)
	assert_eq(fl.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(fl.scale, Vector2(3, 3))
	var tw := fl.texture.get_width()
	assert_eq(fl.position, Vector2(-tw * 3, 0), "d 0 → -tw")
	l.advance(0.5)  # d = 4
	assert_eq(fl.position, Vector2((4 - tw) * 3, 0))
	assert_gte(fl.size.x, 100.0 + tw, "바닥을 늘 덮는다")


func test_belt_floor_scrolls_backward_on_y() -> void:
	var l := _belt_layer()
	var fl: TextureRect = l.belt_floors[1][0]
	assert_eq(fl.get_parent().position, Vector2((41 - 40) * 3, (478 - 470) * 3))
	var th := fl.texture.get_height()
	assert_eq(fl.position, Vector2.ZERO, "dir −1, d 0 → 0")
	l.advance(0.5)  # d = 4
	assert_eq(fl.position, Vector2(0, -4 * 3))
	l.advance(float(th) / 8.0)  # d = 4 + th
	assert_eq(fl.position, Vector2(0, -4 * 3))
	assert_gte(fl.size.y, 62.0 + th)


## 53 §2: "frames" 바닥 — 가로로 붙인 장 중 d mod 장 수번째를 상자(w×h)에 보인다
func _frames_data(w: int) -> Dictionary:
	var data := BELT_DATA.duplicate(true)
	data["lanes"][0]["floors"] = [{"tex": "belt_bottom_floor0", "x": 10, "y": 540, "w": w, "h": 19, "axis": "frames"}]
	return data


func test_belt_frames_floor_picks_frame_by_distance() -> void:
	var l := _belt_layer(_frames_data(3))
	var fl: TextureRect = l.belt_floors[0][0]
	var tw := fl.texture.get_width()
	var n := tw / 3
	assert_gt(n, 1, "시험 그림이 여러 장")
	var fbox := fl.get_parent() as Control
	assert_true(fbox.clip_contents)
	assert_eq(fbox.position, Vector2(10 * 3, 0))
	assert_eq(fbox.size, Vector2(3 * 3, 19 * 3), "상자는 한 장 크기")
	assert_ne(fl.stretch_mode, TextureRect.STRETCH_TILE, "이어 붙이지 않음")
	assert_eq(fl.size, Vector2(tw, 19))
	assert_eq(fl.position, Vector2.ZERO, "d 0 → 0번째 장")
	l.advance(0.25)  # d = 2
	assert_eq(fl.position, Vector2(-(2 % n) * 3 * 3, 0))
	l.advance(float(n) / 8.0)  # d = 2 + n → 되감김
	assert_eq(fl.position, Vector2(-(2 % n) * 3 * 3, 0))


func test_belt_frames_floor_bad_width() -> void:
	# 폭이 그림보다 넓으면 한 장, 0이면 그 바닥만 빠짐 (멈추지 않음)
	var l := _belt_layer(_frames_data(1000))
	l.advance(1.0)
	assert_eq(l.belt_floors[0][0].position, Vector2.ZERO)
	var l0 := _belt_layer(_frames_data(0))
	l0.advance(1.0)
	assert_eq(l0.belt_floors[0].size(), 0)


func test_belt_chips_follow_path() -> void:
	var l := _belt_layer()
	var chips: Array = l.belt_chips[0]
	# 길이 140 → 칩 ceil(140/42) = 4, 한 바퀴 168
	assert_eq(chips.size(), 4)
	var c0: TextureRect = chips[0]
	# 가운데 = 꺾은선 위 s (그림 px 내림), 왼쪽 위 = 가운데 − 크기 반 (정수 나눗셈), 상자 기준
	assert_eq(c0.position, Vector2((-20 - 29 / 2 - 0) * 3, (549 - 19 / 2 - 540) * 3))
	assert_true(c0.visible)
	assert_ne(chips[0].texture, chips[1].texture)
	l.advance(1.06)  # d = floor(8.48) = 8
	assert_eq(c0.position.x, (-12 - 29 / 2) * 3.0)
	# 칩 3: s = 126 > 140? 아님 → 보임. 한 바퀴 168에서 s 140 넘는 칩은 숨김
	l.advance((150.0 - 8.0) / 8.0)  # d = 150 → 칩 0 s 150 > 140
	assert_false(c0.visible, "길을 지나면 숨김")
	# 둘째 길은 칩 순서가 하나 밀린다 (길 i의 칩 k = chips[(i + k) mod 2])
	assert_eq(l.belt_chips[1][0].texture, chips[1].texture)


func test_belt_chip_turns_corner_and_fades() -> void:
	var l := _belt_layer()
	var c: TextureRect = l.belt_chips[1][0]  # 칩 1 (29×18), 길 (60,470)→(60,500)→(100,500), 길이 70
	assert_almost_eq(c.modulate.a, 0.0, 0.001, "들어올 때 흐려짐 s 0")
	l.advance(0.625)  # d = 5 → s 5, 절반
	assert_almost_eq(c.modulate.a, 0.5, 0.001)
	l.advance(3.125)  # d = 30 → 모퉁이 (60, 500)
	assert_eq(c.position, Vector2((60 - 14 - 40) * 3, (500 - 9 - 470) * 3))
	assert_almost_eq(c.modulate.a, 1.0, 0.001)
	l.advance(3.125)  # d = 55 → (85, 500), 끝까지 15 → 나갈 때 0.75
	assert_eq(c.position.x, (85 - 14 - 40) * 3.0)
	assert_almost_eq(c.modulate.a, 0.75, 0.001)


func test_belt_cover_order() -> void:
	# 상자 안: 바닥 → 아래 덮개 → 칩 → 위 덮개 (49 §3)
	var l := _belt_layer()
	var box := l.belt_boxes[0]
	var under: TextureRect = l.belt_unders[0][0]
	var over: TextureRect = l.belt_overs[0][0]
	assert_eq(under.get_parent(), box)
	assert_lt(l.belt_floors[0][0].get_parent().get_index(), under.get_index())
	assert_lt(under.get_index(), l.belt_chips[0][0].get_index())
	assert_lt(l.belt_chips[0][3].get_index(), over.get_index())
	assert_eq(under.position, Vector2(80 * 3, (520 - 540) * 3))
	assert_eq(over.scale, Vector2(3, 3))


func test_belt_path_helpers() -> void:
	var p := PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 40)])
	assert_almost_eq(AmbientLayer.path_length(p), 70.0, 0.001)
	assert_eq(AmbientLayer.path_point(p, 10.0), Vector2(10, 0))
	assert_eq(AmbientLayer.path_point(p, 50.0), Vector2(30, 20))
	assert_eq(AmbientLayer.path_point(p, 70.0), Vector2(30, 40))


func test_belt_missing_textures_and_json() -> void:
	var data := BELT_DATA.duplicate(true)
	data["chips"] = [{"name": "no_chip", "w": 1, "h": 1}]
	data["lanes"][0]["floors"][0]["tex"] = "no_floor"
	data["lanes"][0]["over"][0]["tex"] = "no_over"
	var l := _belt_layer(data)
	assert_eq(l.belt_boxes.size(), 2, "길 상자는 남음")
	assert_eq(l.belt_floors[0].size(), 0, "텍스처 없는 바닥만 빠짐")
	assert_eq(l.belt_overs[0].size(), 0)
	assert_eq(l.belt_unders[0].size(), 1)
	assert_eq(l.belt_chips[0].size(), 0, "칩이 없으면 바닥만")
	l.advance(1.0)
	# json 경로가 없거나 깨짐 → 벨트 없음
	assert_eq(_layer({"belts": "res://no/belts.json"}).belt_boxes.size(), 0)
	assert_eq(_layer({"belts": "res://project.godot"}).belt_boxes.size(), 0)


func test_title_front_has_all_belts_below_puffs() -> void:
	assert_eq(AmbientLayer.TITLE["belts"], TITLE_ROOT + "belts.json")
	var l := _layer(AmbientLayer.TITLE)
	assert_eq(l.belt_boxes.size(), 6, "길 여섯")
	assert_lt(l.belt_boxes[5].get_index(), l.puffs[0].get_index(), "벨트는 김·반짝이 아래")
	for i in 6:
		assert_gt(l.belt_floors[i].size() + l.belt_chips[i].size(), 0, "길 %d이 움직임" % i)


func test_belt_json_is_exported() -> void:
	# 실행 중에 읽는 json은 내보내기 목록에 있어야 함 (49 §1)
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	for line in cfg.split("\n"):
		if line.begins_with("include_filter="):
			assert_true(line.contains("assets/sprites/bg/title/belts.json"), line)


# ---- 7s 로비 위 컨베이어·깜빡임 (구현사항 71 §2-1) ----

func test_lobby_belt_flows_right() -> void:
	assert_eq(AmbientLayer.LOBBY["belts"], "res://assets/sprites/bg/lobby/belts.json")
	assert_false(AmbientLayer.LOBBY.has("blinks"), "71 §2-3: 노란 기계를 지워 깜빡임 없음")
	var l := _layer(AmbientLayer.LOBBY)
	assert_eq(l.belt_boxes.size(), 6, "71 §2-4: 위 + 아래 다섯")
	assert_eq(l.belt_floors[0].size(), 1)
	assert_gte(l.belt_chips[0].size(), 6)
	assert_eq(l.blinks.size(), 0)
	var box := l.belt_boxes[0]
	assert_eq(box.position, l.to_screen(Vector2(50, 140)), "71 §2-3: 벽 구멍 앞에서 시작")
	var chip: TextureRect = l.belt_chips[0][0]
	var f: TextureRect = l.belt_floors[0][0]
	l.advance(1.0)
	var x0 := chip.position.x
	var fx0 := f.position.x
	l.advance(0.5)
	assert_gt(chip.position.x, x0, "동전은 오른쪽으로")
	assert_ne(f.position.x, fx0, "바닥도 흐름")


## 71 §2-4: 아래 벨트 다섯 — 평평한 셋은 바닥이 흐르고 동전이 오른쪽으로, 경사 둘은 칩만 아래로
const LOWER_LANES := ["mid", "bot_l", "bot_r", "ramp_l", "ramp_r"]


func _lobby_lanes() -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AmbientLayer.LOBBY["belts"]))
	return d["lanes"]


func test_lobby_lower_lanes_load() -> void:
	var lanes := _lobby_lanes()
	var names: Array = lanes.map(func(x: Dictionary) -> String: return x["name"])
	assert_eq(names, ["top"] + LOWER_LANES, "위 길이 맨 앞(0번), 그다음 아래 다섯")
	var l := _layer(AmbientLayer.LOBBY)
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		assert_eq(l.belt_floors[i].size(), lane["floors"].size(), lane["name"])
		assert_eq(l.belt_unders[i].size(), lane["under"].size(), "%s 덮개 텍스처가 모두 있음" % lane["name"])
		assert_eq(l.belt_overs[i].size(), lane["over"].size(), "%s 위 덮개 텍스처가 모두 있음" % lane["name"])
		assert_gte(l.belt_chips[i].size(), 2, lane["name"])
		var c: Array = lane["clip"]
		assert_eq(l.belt_boxes[i].position, l.to_screen(Vector2(c[0], c[1])), lane["name"])
		assert_true(l.belt_boxes[i].clip_contents, lane["name"])


func test_lobby_lower_flat_lanes_flow_right() -> void:
	var l := _layer(AmbientLayer.LOBBY)
	for i in [1, 2, 3]:
		var f: TextureRect = l.belt_floors[i][0]
		l.advance(0.25)
		var fx0 := f.position.x
		var xs: Array = l.belt_chips[i].map(func(r: TextureRect) -> float: return r.position.x)
		l.advance(0.5)
		assert_ne(f.position.x, fx0, "%d 바닥 흐름" % i)
		var moved := 0
		for k in xs.size():
			var r: TextureRect = l.belt_chips[i][k]
			if r.visible and r.position.x > xs[k]:
				moved += 1
		assert_gt(moved, 0, "%d 동전이 오른쪽으로" % i)


func test_lobby_ramps_carry_chips_down() -> void:
	var l := _layer(AmbientLayer.LOBBY)
	for i in [4, 5]:
		assert_eq(l.belt_floors[i].size(), 0, "경사 바닥은 흐르지 않음 (51과 같음)")
		assert_gt(l.belt_unders[i].size(), 0, "박힌 동전 지우개")
		var chip: TextureRect = l.belt_chips[i][0]
		l.advance(0.5)
		var y0 := chip.position.y
		var a0 := chip.modulate.a
		l.advance(0.5)
		assert_gt(chip.position.y, y0, "%d 문에서 아래로" % i)
		assert_gte(chip.modulate.a, a0, "%d 문에서 흐려졌다 보임" % i)


func test_lobby_lower_floors_cover_painted_coins() -> void:
	# 평평한 길은 바닥이 상자를 모두 덮어 그림에 박힌 동전이 두 번 보이지 않는다. 바닥 조각에는 동전 칸(붉은 기)이 없다
	for lane: Dictionary in _lobby_lanes().slice(1, 4):
		var fl: Dictionary = lane["floors"][0]
		var c: Array = lane["clip"]
		assert_eq([fl["x"], fl["y"], fl["w"], fl["h"]], c, lane["name"])
		var img := (load("res://assets/sprites/bg/lobby/%s.png" % fl["tex"]) as Texture2D).get_image()
		assert_eq(img.get_height(), int(fl["h"]))
		var warm := 0
		for y in img.get_height():
			for x in img.get_width():
				var p := img.get_pixel(x, y)
				if p.r8 - p.b8 >= 25:
					warm += 1
		assert_eq(warm, 0, "%s 바닥 조각에 동전 없음" % lane["name"])


func test_lobby_lower_lanes_on_screen_sizes() -> void:
	# 540×960(=1080×1920), 긴 화면(1080×2424)에서 상자가 그림 비율대로 옮겨짐 (덮기 식)
	for sz: Vector2 in [Vector2(1080, 1920), Vector2(1080, 2424), Vector2(540, 960)]:
		var l := _layer(AmbientLayer.LOBBY, sz)
		for i in range(1, 6):
			var box := l.belt_boxes[i]
			var c: Array = box.get_meta("clip")
			assert_almost_eq(box.size.x, float(c[2]) * l.pixel_scale, 0.01)
			assert_almost_eq(box.position.y, l.origin.y + float(c[1]) * l.pixel_scale, 0.01)


func test_lobby_belt_inside_machines_on_tall_screen() -> void:
	var l := _layer(AmbientLayer.LOBBY, Vector2(1080, 2424))
	var box := l.belt_boxes[0]
	assert_between(box.position.x, 0.0, 1080.0)
	assert_lte(box.position.x + box.size.x, 1080.0)


func test_lobby_belt_fades_in_from_wall_hatch() -> void:
	# 71 §2-3: 동전은 벽 구멍에서 흐려졌다 보이며 나옴, 깜빡임 조각은 json에도 없음
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AmbientLayer.LOBBY["belts"]))
	assert_false(d.has("blinks"))
	assert_gt(float(d["lanes"][0]["fade"][0]), 0.0)
	assert_false(ResourceLoader.exists("res://assets/sprites/bg/lobby/blink_0.png"))


## 139 §2-1: 초록 기계 얼굴 시간표
func test_face_at_timeline() -> void:
	var f: Dictionary = AmbientLayer.LOBBY["faces"]
	var want := {0.0: -1, 3.0: 0, 4.25: -1, 4.5: 0, 5.5: 1, 5.7: 0, 5.9: 1, 6.3: 1, 6.5: 0, 7.0: 2, 8.0: 0, 8.5: 3, 10.0: -1, 15.1: 0}
	for t: float in want:
		assert_eq(AmbientLayer.face_at(t, f), want[t], "t %.2f" % t)


func test_lobby_faces_placed_and_one_visible() -> void:
	var l := _layer(AmbientLayer.LOBBY)
	assert_eq(l.faces.size(), 4)
	for r in l.faces:
		assert_eq(r.position, Vector2(292 * 3, 121 * 3))
		assert_eq(r.scale, Vector2(3, 3))
		assert_false(r.visible, "t 0: 원래 얼굴")
	l.advance(7.0)
	var shown: Array = l.faces.filter(func(r: TextureRect) -> bool: return r.visible)
	assert_eq(shown.size(), 1)
	assert_eq(l.faces.find(shown[0]), 2, "윙크")


func test_faces_missing_file_skips_all() -> void:
	var f: Dictionary = AmbientLayer.LOBBY["faces"].duplicate(true)
	f["frames"] = ["face_open", "no_such_face"]
	var l := _layer({"faces": f})
	assert_eq(l.faces.size(), 0)
	l.advance(3.5)


func test_lobby_faces_match_json() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AmbientLayer.LOBBY["belts"]))
	var c: Dictionary = AmbientLayer.LOBBY["faces"]
	assert_eq(float(d["faces"]["x"]), c["x"])
	assert_eq(float(d["faces"]["y"]), c["y"])
	assert_eq(float(d["faces"]["period"]), c["period"])
	assert_eq(d["faces"]["frames"], c["frames"])
	assert_eq(d["faces"]["timeline"].size(), c["timeline"].size())
	for i in c["timeline"].size():
		for k in 3:
			assert_eq(float(d["faces"]["timeline"][i][k]), float(c["timeline"][i][k]), "구간 %d" % i)
