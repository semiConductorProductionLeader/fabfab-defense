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
	# 45 §3-3: 타이틀 구름 3(47 §4부터 뒤층)·김 5·반짝이 6·드론, 로비 김 2·반짝이 4
	assert_eq(AmbientLayer.TITLE_BACK["clouds"].size(), 3)
	assert_eq(AmbientLayer.TITLE["puffs"].size(), 5)
	assert_eq(AmbientLayer.TITLE["sparkles"].size(), 6)
	assert_true(AmbientLayer.TITLE.has("drone_y"))
	for c: Dictionary in AmbientLayer.TITLE_BACK["clouds"]:
		assert_lt(float(c["y"]), 190.0, "하늘 띠에서 출발")
	assert_false(AmbientLayer.LOBBY.has("clouds"))
	assert_false(AmbientLayer.LOBBY.has("drone_y"))
	assert_eq(AmbientLayer.LOBBY["puffs"].size(), 2)
	assert_eq(AmbientLayer.LOBBY["sparkles"].size(), 4)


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

const BELT_CFG := {"belts": {
	"segments": [
		{"tile": TITLE_ROOT + "belt_a.png", "x": 0.0, "y": 540.0, "w": 80.0, "h": 19.0},
		{"tile": TITLE_ROOT + "belt_c.png", "x": 302.0, "y": 540.0, "w": 58.0, "h": 19.0},
	],
	"chips": [{"tex": TITLE_ROOT + "chip_0.png", "dy": 0.0}, {"tex": TITLE_ROOT + "chip_1.png", "dy": 0.0}],
}}


func test_belt_segments_are_clipped_boxes() -> void:
	var l := _layer(BELT_CFG)
	assert_eq(l.belt_boxes.size(), 2)
	var b := l.belt_boxes[0]
	assert_true(b.clip_contents)
	assert_eq(b.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(b.position, Vector2(0, 540 * 3))
	assert_eq(b.size, Vector2(80 * 3, 19 * 3))
	assert_eq(l.belt_boxes[1].position, Vector2(302 * 3, 540 * 3))
	# 긴 화면: 배경과 같은 덮기 식
	l.fit(Vector2(1080, 2424))
	var s := 2424.0 / 640.0
	assert_almost_eq(b.position.x, (1080.0 - 360.0 * s) / 2.0, 0.01)
	assert_almost_eq(b.size.x, 80.0 * s, 0.01)


func test_belt_floor_scrolls_and_wraps() -> void:
	var l := _layer(BELT_CFG)
	var floor_rect: TextureRect = l.belt_floors[0]
	assert_eq(floor_rect.stretch_mode, TextureRect.STRETCH_TILE)
	assert_eq(floor_rect.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(floor_rect.scale, Vector2(3, 3))
	assert_eq(floor_rect.position.x, -12.0 * 3, "d 0 → -tw")
	l.advance(0.5)  # d = 4
	assert_eq(floor_rect.position.x, (4.0 - 12.0) * 3)
	l.advance(1.0)  # d = 12 → 0 → -tw
	assert_eq(floor_rect.position.x, -12.0 * 3)
	assert_gte(floor_rect.size.x * 3, (80.0 + 12.0) * 3, "구간을 늘 덮는다")


func test_belt_chips_ride_and_wrap() -> void:
	var l := _layer(BELT_CFG)
	var chips: Array = l.belt_chips[0]
	var n := ceili((80.0 + AmbientLayer.CHIP_MAX_W) / AmbientLayer.CHIP_GAP) + 1
	assert_eq(chips.size(), n)
	# 칩 k: (d + 42k) mod (42n) − 34, 텍스처는 차례로
	assert_eq(chips[0].position.x, -34.0 * 3)
	assert_eq(chips[1].position.x, (42.0 - 34.0) * 3)
	assert_ne(chips[0].texture, chips[1].texture)
	l.advance(1.0)  # d = 8
	assert_eq(chips[0].position.x, (8.0 - 34.0) * 3)
	l.advance(0.06)  # d = floor(8.48) = 8 → 정수 그림 px
	assert_eq(chips[0].position.x, (8.0 - 34.0) * 3)
	l.advance(42.0 * n / 8.0 - 1.06)  # 한 바퀴
	assert_almost_eq(chips[0].position.x, -34.0 * 3, 0.01)
	# 둘째 구간은 칩 순서가 하나 밀린다 (구간 i의 칩 k = chips[(i + k) mod 2])
	assert_eq(l.belt_chips[1][0].texture, chips[1].texture)


func test_belt_missing_textures() -> void:
	var cfg := {"belts": {
		"segments": [{"tile": "res://no/such.png", "x": 0.0, "y": 0.0, "w": 10.0, "h": 5.0},
			{"tile": TITLE_ROOT + "belt_a.png", "x": 0.0, "y": 540.0, "w": 80.0, "h": 19.0}],
		"chips": [{"tex": "res://no/chip.png", "dy": 0.0}],
	}}
	var l := _layer(cfg)
	assert_eq(l.belt_boxes.size(), 1, "텍스처 없는 구간은 없음")
	assert_eq(l.belt_chips[0].size(), 0, "칩이 없으면 바닥만")
	l.advance(1.0)


func test_title_front_has_belts_below_puffs() -> void:
	var l := _layer(AmbientLayer.TITLE)
	assert_eq(l.belt_boxes.size(), 3)
	assert_lt(l.belt_boxes[2].get_index(), l.puffs[0].get_index(), "벨트는 김·반짝이 아래")
