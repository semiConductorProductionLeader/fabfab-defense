extends GutTest
## 구현사항 33 §4: 밝은 쿼터뷰 맵 계산 (구역 섬·색)

var map: MapModel


func before_all() -> void:
	map = DefsLoader.build(DataFiles.load_raw()).map


func _view(local_player: int) -> MapView:
	var v := MapView.new()
	add_child_autofree(v)
	v.setup(map, ViewTransform.for_player(map, local_player), local_player)
	return v


func test_zone_rect_covers_zone_tiles() -> void:
	for lp in 2:
		var v := _view(lp)
		for z in 2:
			var r := v.zone_rect(z)
			assert_eq(r.size, Vector2(768, 324), "6×3 구역")
			assert_true(v.vt.map_rect().encloses(r))
			for t in map.zone_tiles[z]:
				assert_true(r.has_point(v.vt.tile_center_px(t)))


func test_local_zone_is_below() -> void:
	for lp in 2:
		var v := _view(lp)
		assert_gt(v.zone_rect(lp).position.y, v.zone_rect(1 - lp).position.y)


func test_zone_colors_by_local_player() -> void:
	var v := _view(0)
	v.set_active_zone(0)
	assert_eq(v.zone_colors(0)["top"], MapView.MINE_TOP)
	v.set_active_zone(1)
	assert_eq(v.zone_colors(1)["top"], MapView.PARTNER_TOP)
	var v1 := _view(1)
	v1.set_active_zone(1)
	assert_eq(v1.zone_colors(1)["side"], MapView.MINE_SIDE)


func test_inactive_zone_is_darker_and_drop_zone_lighter() -> void:
	var v := _view(0)
	v.set_active_zone(0)
	var inactive: Color = v.zone_colors(1)["top"]
	assert_lt(inactive.get_luminance(), MapView.PARTNER_TOP.get_luminance())
	v.set_drop_zone(0)
	var drop: Color = v.zone_colors(0)["top"]
	assert_gt(drop.get_luminance(), MapView.MINE_TOP.get_luminance())


## 67 §4: 동료 구역은 시안처럼 주황
func test_partner_zone_is_orange() -> void:
	assert_eq(MapView.PARTNER_TOP, Color("ffd3a1"))
	assert_eq(MapView.PARTNER_SIDE, Color("e08a3c"))
	assert_eq(MapView.PARTNER_LINE, Color("f6b977"))


## 구현사항 75 §4: 구역 하나인 혼자 하기 맵
func test_solo_map_draws_single_zone() -> void:
	var solo := TestSim.defs().solo_map
	var v := MapView.new()
	add_child_autofree(v)
	v.setup(solo, ViewTransform.for_player(solo, 0), 0)
	var r := v.zone_rect(0)
	assert_eq(r.size, Vector2(768, 648), "6×6 구역")
	for t in solo.zone_tiles[0]:
		assert_true(r.has_point(v.vt.tile_center_px(t)))
	v.queue_redraw()
	await wait_process_frames(2)
	assert_true(is_instance_valid(v))


## 구현사항 77 §4-4: 벨트 움직임
func test_belt_advances_and_wraps() -> void:
	var v := _view(1)
	assert_eq(v.belt_phase, 0.0)
	v.advance(1.0)
	assert_almost_eq(v.belt_phase, MapView.BELT_FLOW_SPEED, 0.001)
	assert_eq(MapView.BELT_FLOW_SPEED, 36.0)
	for i in 200:
		v.advance(0.73)
	assert_between(v.belt_phase, 0.0, MapView.BELT_CYCLE)
	assert_eq(fmod(MapView.BELT_CYCLE, 64.0), 0.0)
	assert_eq(fmod(MapView.BELT_CYCLE, 54.0), 0.0)


## 구현사항 79 §3: 공장 벽이 오른쪽으로 흐른다
func test_wall_advances_and_wraps() -> void:
	var v := _view(1)
	assert_eq(v.wall_offset, 0.0)
	v.advance(1.0)
	assert_almost_eq(v.wall_offset, MapArt.WALL_SPEED, 0.001)
	assert_almost_eq(v.wall_time, 1.0, 0.001)
	for i in 300:
		v.advance(0.73)
	assert_between(v.wall_offset, 0.0, MapArt.WALL_PERIOD)


func test_wall_pieces_cover_the_strip() -> void:
	var v := _view(1)
	for off in [0.0, 0.4, 20.0, 433.5, MapArt.WALL_PERIOD - 0.01]:
		v.wall_offset = off
		var xs := v.wall_xs()
		assert_lte(xs[0], 0.0, "왼쪽 끝 덮음 %s" % off)
		assert_gte(xs[-1] + MapArt.WALL_PERIOD, MapArt.WALL_RECT.end.x, "오른쪽 끝 덮음 %s" % off)
		for i in xs.size():
			assert_eq(xs[i], roundf(xs[i]), "정수 px")
			if i > 0:
				assert_eq(xs[i] - xs[i - 1], MapArt.WALL_PERIOD)
	v.wall_offset = 0.0
	var a := v.wall_xs()
	v.wall_offset = 20.0
	assert_eq(v.wall_xs()[0], a[0] + 20.0, "오른쪽으로 흐름")


func test_wall_faces_ride_with_wall() -> void:
	# 얼굴 칸은 벽 조각과 같은 x로 움직이고, 표정은 WallFaces 시간표를 따른다
	var v := _view(1)
	assert_false(v._faces.is_empty(), "얼굴 그림 읽음")
	if v._faces.is_empty():
		return
	v.wall_offset = 37.0
	v.wall_time = 5.0
	var fs := v.wall_face_draws()
	var n: int = (v._faces["faces"] as Array).size()
	assert_eq(fs.size(), v.wall_xs().size() * n)
	var f0: Dictionary = fs[0]
	var face0: Vector2 = v._faces["faces"][0]
	assert_eq(f0["rect"].position, Vector2(v.wall_xs()[0], MapArt.WALL_RECT.position.y) + face0 * 3.0)
	assert_eq(f0["rect"].size, (v._faces["cell"] as Vector2) * 3.0)
	for k in fs.size():
		var i := k % n
		assert_eq(fs[k]["src"].position.y, WallFaces.expr_at(i, 5.0) * (v._faces["cell"] as Vector2).y)
		assert_eq(fs[k]["src"].position.x, i * (v._faces["cell"] as Vector2).x)


## 아래 여백도 같은 로봇 줄: 왼쪽으로 흐르고, 판 앞면 바로 아래, 긴 화면이면 내려간다
func test_bottom_row_mirrors_wall() -> void:
	var v := _view(1)
	for off in [0.0, 0.4, 20.0, 433.5, MapArt.WALL_PERIOD - 0.01]:
		v.wall_offset = off
		var xs := v.bottom_xs()
		assert_lte(xs[0], 0.0, "왼쪽 끝 덮음 %s" % off)
		assert_gte(xs[-1] + MapArt.WALL_PERIOD, MapArt.WALL_RECT.end.x, "오른쪽 끝 덮음 %s" % off)
		for x in xs:
			assert_eq(x, roundf(x), "정수 px")
	v.wall_offset = 100.0
	var a := v.bottom_xs()[0]
	v.wall_offset = 120.0
	assert_eq(v.bottom_xs()[0], a - 20.0, "왼쪽으로 흐름")
	assert_eq(v.bottom_rect(), MapArt.BELT_RECT)
	assert_eq((MapArt.WALL_TEX_H - MapArt.BOTTOM_CROP) * 3.0, MapArt.BELT_RECT.size.y, "잘라낸 그림 = 자리 높이")
	if v._faces.is_empty():
		return
	var fs := v.bottom_face_draws()
	var n: int = (v._faces["faces"] as Array).size()
	assert_eq(fs.size(), v.bottom_xs().size() * n)
	var face0: Vector2 = v._faces["faces"][0]
	assert_eq(fs[0]["rect"].position,
			Vector2(v.bottom_xs()[0], MapArt.BELT_RECT.position.y + (face0.y - MapArt.BOTTOM_CROP) * 3.0) + Vector2(face0.x * 3.0, 0))
	for f in fs:
		assert_gte(f["rect"].position.y, MapArt.BELT_RECT.position.y, "얼굴이 자리 안")
		assert_lte(f["rect"].end.y, MapArt.BELT_RECT.end.y)


func test_wall_without_faces_still_draws() -> void:
	var v := _view(1)
	v._faces = {}
	assert_eq(v.wall_face_draws().size(), 0)
	assert_eq(v.bottom_face_draws().size(), 0)
	v.advance(0.5)
	await wait_process_frames(2)
	assert_true(is_instance_valid(v))


## 77 §4: 공장 보드 그리기 — 두 맵·뒤집힘 모두 오류 없이
func test_factory_board_draws_on_both_maps() -> void:
	var solo := TestSim.defs().solo_map
	for pair in [[solo, 0], [map, 0], [map, 1]]:
		var v := MapView.new()
		add_child_autofree(v)
		v.setup(pair[0], ViewTransform.for_player(pair[0], pair[1]), pair[1])
		v.advance(0.4)
	await wait_process_frames(2)
	assert_eq(get_child_count() >= 3, true)


## 77 §5: 옛 흐름 V자·크림 판 상수는 없다
func test_old_cream_board_constants_removed() -> void:
	var consts: Dictionary = (MapView as Script).get_script_constant_map()
	for name in ["FLOW", "PATH_TOP", "SHARED_TOP", "PATH_EDGE", "BOARD_SIDE", "PATH_BORDER"]:
		assert_false(consts.has(name), name)
	# 169 §2: 리벳·노란 안전선은 바닥판 이음매·나사로 바뀜
	for name in ["SAFETY", "SAFETY_INSET", "RIVET_INSET"]:
		assert_false(consts.has(name), name)
	for name in ["BELT_TOP", "BELT_SHARED", "BELT_MARK", "BELT_RAIL", "FRAME_EDGE", "FRAME_SIDE", "HAZARD_A", "HAZARD_B"]:
		assert_true(consts.has(name), name)


## 7v 리뷰 I-1: 판 앞면(두께)은 FRAME_SIDE, 윗면 테두리는 FRAME_EDGE (StyleBox 하나로는 한 색뿐)
func test_frame_front_is_side_color() -> void:
	var v := _view(1)
	assert_eq(v._slab_box.bg_color, MapView.FRAME_SIDE)
	assert_eq(v._board_box.border_color, MapView.FRAME_EDGE)
	assert_eq(v._board_box.border_width_bottom, MapView.FRAME_BORDER, "윗면 상자는 앞면을 칠하지 않는다")


## 7v 리뷰 I-2: 곧은 벨트의 V자는 칸 끝을 넘어 이어진다 (다음 칸이 회전판이어도 갑자기 사라지지 않게)
func test_chevrons_reach_past_tile_end() -> void:
	var v := _view(1)
	for phase in [0.0, 10.0, 31.0, 50.0, 63.9]:
		v.belt_phase = phase
		for t in v._belts:
			if v._belts[t]["turn"]:
				continue
			var d: Vector2 = v._belts[t]["dir"]
			var tr := v._tile_rect(t)
			var far := (tr.get_center() + d * (tr.size * d.abs()).length() / 2.0).dot(d)
			var best := -INF
			for tip in v._chevron_tips(t):
				best = maxf(best, tip.dot(d))
			assert_gte(best, far, "칸 %d phase %s" % [t, phase])


## 123 §3·§4: 사거리 타원 (쿼터뷰 비례)
func test_set_range_ellipse() -> void:
	var v := _view(0)
	var t: int = map.zone_tiles[0][0]
	v.set_range(t, 2500)
	assert_eq(v.range_tile, t)
	assert_eq(v.range_radius_px(), Vector2(2500 * 128 / 1000.0, 2500 * 108 / 1000.0))
	v.set_range(-1, 2500)
	assert_eq(v.range_tile, -1)
	v.set_range(t, 0)
	assert_eq(v.range_tile, -1, "사거리 0은 지움")


## 167 §3-1: 판 틀·바닥은 반짝 팹 건물 색 (크림 윗테·코랄 벽·민트 줄)
func test_sparkle_fab_palette() -> void:
	assert_eq(MapView.FRAME_EDGE, Color("fedea5"))
	assert_eq(MapView.FRAME_SIDE, Color("e87060"))
	assert_eq(MapView.FRAME_RIM, Color("c2544d"))
	assert_eq(MapView.HAZARD_A, Color("8eedbb"))
	assert_eq(MapView.HAZARD_B, Color("50b88a"))
	# 169 §4: 판 바탕은 안쪽 벽 그림과 이어지는 색 (9p 연분홍 체크에서 바뀜)
	assert_eq(MapView.GROUND, Color("aa9893"))
	assert_eq(MapView.GROUND_ALT, Color("9e8d89"))
	var v := _view(0)
	assert_eq(v._rim_box.bg_color, MapView.FRAME_RIM)
	# 구역 섬 색은 그대로 (내 구역 민트, 67 §4 동료 주황)
	assert_eq(MapView.MINE_TOP, Color("c4efe6"))


## 167 §3-2: 빛나는 칩은 회전판(꺾이는 칸)마다
func test_chip_tiles_are_turntables() -> void:
	var solo := TestSim.defs().solo_map
	var v := _view(0)
	assert_eq(v.chip_tiles().size(), 6, "8자 맵 네 모서리 + 합침·갈라짐")
	for t in v.chip_tiles():
		assert_true(v._belts[t]["turn"])
	var s := MapView.new()
	add_child_autofree(s)
	s.setup(solo, ViewTransform.for_player(solo, 0), 0)
	assert_eq(s.chip_tiles().size(), 4, "혼자 하기 네 모서리")


func test_chip_glow_pulses_out_of_step() -> void:
	var lo := INF
	var hi := -INF
	for k in 80:
		var t := k * 0.05
		for i in 6:
			var a := MapView.chip_glow(i, t)
			lo = minf(lo, a)
			hi = maxf(hi, a)
	assert_gte(lo, 0.2 - 0.001)
	assert_lte(hi, 0.65 + 0.001)
	assert_gt(hi - lo, 0.3)
	assert_ne(MapView.chip_glow(0, 1.0), MapView.chip_glow(1, 1.0), "회전판마다 어긋남")


func test_sparkles_twinkle_few_at_a_time() -> void:
	var ever := {}
	for k in 480:
		var t := k * 0.01
		var on := 0
		for i in 6:
			var a := MapView.sparkle_alpha(i, t)
			assert_between(a, 0.0, 1.0)
			if a > 0.0:
				on += 1
				ever[i] = true
		assert_lte(on, 2, "한 시각에 많아야 둘 (t %s)" % t)
	assert_eq(ever.size(), 6, "모두 한 번은 반짝")
	assert_eq(MapView.sparkle_alpha(0, 0.25), 1.0, "반짝임 가운데가 가장 밝음")
	assert_eq(MapView.sparkle_alpha(0, 1.0), 0.0)


## 169 §1: 회전판 원은 양쪽 벨트의 레일 사이 폭에 딱 맞고, 틀은 판 안쪽을 넘지 않는다
func test_turntable_disk_fits_belt_lanes() -> void:
	var solo := TestSim.defs().solo_map
	for pair in [[map, 0], [map, 1], [solo, 0]]:
		var m: MapModel = pair[0]
		var v := MapView.new()
		add_child_autofree(v)
		v.setup(m, ViewTransform.for_player(m, pair[1]), pair[1])
		var inner := v.vt.map_rect().grow(-MapView.FRAME_BORDER)
		var checked := 0
		for t in v.chip_tiles():
			var frame := v.turntable_rect(t)
			var disk := v.turntable_disk(t)
			assert_true(inner.encloses(frame), "틀은 판 안쪽 안 %d" % t)
			assert_eq(disk, frame.grow(-MapView.RAIL_W))
			assert_eq(frame, v._tile_rect(t).intersection(inner))
			var c := t % m.cols
			var r := t / m.cols
			for nb in [Vector2i(c - 1, r), Vector2i(c + 1, r), Vector2i(c, r - 1), Vector2i(c, r + 1)]:
				if nb.x < 0 or nb.x >= m.cols or nb.y < 0 or nb.y >= m.rows:
					continue
				var n := m.tile_index(nb.x, nb.y)
				if not v._belts.has(n) or v._belts[n]["turn"]:
					continue
				var br := v._tile_rect(n).intersection(inner)
				var d: Vector2 = v._belts[n]["dir"]
				if absf(d.x) > 0.5:
					assert_almost_eq(disk.position.y, br.position.y + MapView.RAIL_W, 0.01, "가로 벨트 위 레일 안쪽 = 원 위 (칸 %d)" % t)
					assert_almost_eq(disk.end.y, br.end.y - MapView.RAIL_W, 0.01, "아래")
				else:
					assert_almost_eq(disk.position.x, br.position.x + MapView.RAIL_W, 0.01, "세로 벨트 왼 레일 안쪽 = 원 왼쪽 (칸 %d)" % t)
					assert_almost_eq(disk.end.x, br.end.x - MapView.RAIL_W, 0.01, "오른쪽")
				checked += 1
		assert_gte(checked, v.chip_tiles().size() * 2, "회전판마다 이웃 벨트 둘 이상")


## 169 §1: 칩도 원에 맞춰 작게 (보이는 몸이 원의 0.6 안)
func test_turn_chip_fits_disk() -> void:
	var v := _view(0)
	var tex := MapArt.texture("turn_chip")
	assert_not_null(tex)
	if tex == null:
		return
	var body := Vector2(tex.get_image().get_used_rect().size) * MapView.CHIP_SCALE
	for t in v.chip_tiles():
		var disk := v.turntable_disk(t)
		assert_lte(body.x, disk.size.x * 0.6, "칸 %d 가로" % t)
		assert_lte(body.y, disk.size.y * 0.6, "칸 %d 세로" % t)
	assert_lt(v.turntable_disk(v.chip_tiles()[0]).size.x, ViewTransform.TILE_W - 24.0, "전(칸 − 24)보다 작다")


## 169 §3: 벨트 판 이음은 화면 좌표 기준 32px 간격 — 이웃 칸끼리 이어지고, 칸 끝까지 덮고, 흐름 방향으로 흐른다
func test_belt_slats_continue_and_flow() -> void:
	var solo := TestSim.defs().solo_map
	var vsign := {}
	for pair in [[map, 0], [map, 1], [solo, 0]]:
		var m: MapModel = pair[0]
		var v := MapView.new()
		add_child_autofree(v)
		v.setup(m, ViewTransform.for_player(m, pair[1]), pair[1])
		for t in v._belts:
			if v._belts[t]["turn"]:
				continue
			var d: Vector2 = v._belts[t]["dir"]
			var axis := 0 if absf(d.x) > 0.5 else 1
			var sign := signf(d[axis])
			if m == map and axis == 1:
				vsign["%d:%d" % [pair[1], t]] = sign
			var lane := v.belt_lane(t)
			var a0: float = lane.position[axis]
			var a1: float = lane.end[axis]
			for ph in [0.0, 5.0, 17.0]:
				v.belt_phase = ph
				var a := v.slat_positions(t)
				assert_gt(a.size(), 1, "칸 %d" % t)
				for k in range(1, a.size()):
					assert_almost_eq(a[k] - a[k - 1], MapView.SLAT_GAP, 0.01)
				for q in a:
					assert_almost_eq(fposmod(q - sign * ph, MapView.SLAT_GAP), 0.0, 0.01, "화면 좌표 기준, 흐름 방향으로 %.0fpx (칸 %d)" % [ph, t])
				assert_lte(a[0], a0 + MapView.SLAT_GAP - 2.0 * MapView.SLAT_W, "칸 시작 쪽이 비지 않음 (칸 %d)" % t)
				assert_gt(a[0] + 2.0 * MapView.SLAT_W, a0, "첫 이음이 칸에 걸침")
				assert_gte(a[a.size() - 1] + MapView.SLAT_GAP, a1, "칸 끝 쪽이 비지 않음 (칸 %d)" % t)
				assert_lt(a[a.size() - 1], a1, "끝 이음이 칸 안")
	var flipped := 0
	for key in vsign:
		var parts: PackedStringArray = key.split(":")
		if parts[0] != "0":
			continue
		var other := "1:" + parts[1]
		if vsign.has(other):
			assert_eq(vsign[other], -vsign[key], "세로 벨트는 내 쪽이 바뀌면 화면 흐름 부호가 뒤집힘 (칸 %s)" % parts[1])
			flipped += 1
	assert_gt(flipped, 0, "세로 벨트 비교")
	assert_eq(fmod(MapView.BELT_CYCLE, MapView.SLAT_GAP), 0.0, "되돌아가도 끊기지 않음")


## 169 §3: 판이 흐르는 자리 = 판 안쪽으로 자른 칸 − 흐름과 나란한 두 변의 틀 폭
func test_belt_lane_between_rails() -> void:
	var v := _view(0)
	var inner := v.vt.map_rect().grow(-MapView.FRAME_BORDER)
	for t in v._belts:
		if v._belts[t]["turn"]:
			continue
		var r := v._tile_rect(t).intersection(inner)
		var lane := v.belt_lane(t)
		var d: Vector2 = v._belts[t]["dir"]
		if absf(d.x) > 0.5:
			assert_eq(lane.size, Vector2(r.size.x, r.size.y - 2.0 * MapView.RAIL_W), "칸 %d" % t)
		else:
			assert_eq(lane.size, Vector2(r.size.x - 2.0 * MapView.RAIL_W, r.size.y), "칸 %d" % t)
		assert_eq(lane.get_center(), r.get_center())


## 구역 섬 앞면 밑 벨트 틀: 섬 바로 아래 가로 벨트마다 앞면 밑에 붙고, V자 가운데를 가리지 않는다
func test_lip_rails_under_zones() -> void:
	for lp in 2:
		var v := _view(lp)
		var rails := v.lip_rails()
		assert_eq(rails.size(), 12, "구역마다 아래 가로 벨트 6칸")
		for rail in rails:
			var on_lip := false
			for z in 2:
				var r := v.zone_rect(z)
				if is_equal_approx(rail.position.y, r.end.y + MapView.ZONE_SIDE) and rail.position.x >= r.position.x and rail.end.x <= r.end.x:
					on_lip = true
			assert_true(on_lip, "앞면 바로 밑")
			var lane_mid := rail.position.y - MapView.ZONE_SIDE + ViewTransform.TILE_H / 2.0
			assert_lt(rail.end.y, lane_mid - 16.0, "V자 가운데(끝)를 가리지 않음")


## 169 §3: 컨베이어 색 (로비 벨트 그림체)
func test_conveyor_palette() -> void:
	assert_eq(MapView.BELT_TOP, Color("8c9199"))
	assert_eq(MapView.BELT_SHARED, Color("80858d"))
	assert_eq(MapView.BELT_SLAT, Color("6f747b"))
	assert_eq(MapView.BELT_SLAT_HI, Color("a3a8ae"))
	assert_eq(MapView.BELT_MARK, Color("fff1c8"))
	assert_eq(MapView.BELT_RAIL, Color("555b63"))
	assert_eq(MapView.BELT_ROLLER, Color("e2ad48"))
	assert_eq(MapView.BELT_RAIL_DARK, Color("3a3f46"))
	assert_eq(MapView.BELT_ROLLER_HI, Color("ffd98a"))
	assert_eq(MapView.RAIL_W, 12.0)
	assert_gt(MapView.BELT_MARK.get_luminance() - MapView.BELT_TOP.get_luminance(), 0.3, "V자가 벨트 위에서 읽힘")


## 169 §2: 구역 바닥 = 섬 바탕(이음매) line 색 + 칸마다 바닥판(윗면 색으로 곱함)
func test_zone_floor_plates() -> void:
	var v := _view(0)
	assert_not_null(v._floor_plate, "바닥판 그림")
	await wait_process_frames(2)
	var last := v._zone_rects.size() - 1
	assert_eq(v._zone_box.bg_color, v.zone_colors(last)["line"], "섬 바탕 = 이음매 색")


## 169 §4: 판 뒤 안쪽 벽 그림, 판보다 어둡고 채도 낮게
func test_backdrop_wall_is_muted() -> void:
	var v := _view(0)
	assert_not_null(v._backdrop, "벽 그림")
	var tint := MapView.BACKDROP_TINT
	for k in 3:
		assert_lt(tint[k], 0.9, "어둡게")
	assert_lt(tint.get_luminance(), MapView.FRAME_EDGE.get_luminance())
	if v._backdrop:
		assert_eq(v._backdrop.get_size() * MapView.BACKDROP_SCALE, Vector2(1080, 1216), "맵 영역 전체")


## 169 §1: 틀 귀퉁이는 판 안쪽 둥근 모서리에 닿을 때만 둥글게 (네 모서리 칸마다 하나, 합침·갈라짐 칸은 없음)
func test_turntable_frame_rounds_board_corners() -> void:
	var solo := TestSim.defs().solo_map
	for pair in [[map, 0, 4], [map, 1, 4], [solo, 0, 4]]:
		var m: MapModel = pair[0]
		var v := MapView.new()
		add_child_autofree(v)
		v.setup(m, ViewTransform.for_player(m, pair[1]), pair[1])
		var rounded := 0
		for t in v.chip_tiles():
			var radii := v.turntable_corner_radii(t)
			var n := radii.count(MapView.INNER_RADIUS)
			assert_lte(n, 1, "칸 %d" % t)
			rounded += n
		assert_eq(rounded, pair[2], "판 네 모서리")
	assert_eq(MapView.INNER_RADIUS, 28 - MapView.FRAME_BORDER)

