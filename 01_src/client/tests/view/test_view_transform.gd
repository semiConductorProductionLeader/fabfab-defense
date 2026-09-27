extends GutTest
## 구현사항 33 §2: 쿼터뷰 좌표

var map: MapModel


func before_all() -> void:
	map = DefsLoader.build(DataFiles.load_raw()).map


func test_constants() -> void:
	assert_eq(ViewTransform.TILE_W, 128.0)
	assert_eq(ViewTransform.TILE_H, 108.0)
	assert_eq(ViewTransform.ORIGIN_X + map.cols * ViewTransform.TILE_W + ViewTransform.ORIGIN_X, 1080.0)


func test_tile_center_unflipped() -> void:
	var vt := ViewTransform.new(map, false)
	assert_eq(vt.tile_center_px(map.tile_index(0, 0)), Vector2(92, 294))
	assert_eq(vt.tile_center_px(map.tile_index(7, 8)), Vector2(988, 1158))


func test_tile_center_flipped() -> void:
	var vt := ViewTransform.new(map, true)
	assert_eq(vt.tile_center_px(map.tile_index(0, 8)), Vector2(92, 294), "맨 아래 행이 맨 위로")
	assert_eq(vt.tile_center_px(map.tile_index(3, 0)).y, 1158.0)


func test_unit_foot_below_center() -> void:
	var vt := ViewTransform.new(map, false)
	var t := map.tile_index(2, 6)
	assert_eq(vt.unit_foot_px(t), vt.tile_center_px(t) + Vector2(0, 32))


func test_for_player_flips_player_zero() -> void:
	assert_true(ViewTransform.for_player(map, 0).flip)
	assert_false(ViewTransform.for_player(map, 1).flip)


func test_local_zone_is_at_bottom() -> void:
	for p in 2:
		var vt := ViewTransform.for_player(map, p)
		var own: Array = map.zone_tiles[p]
		var other: Array = map.zone_tiles[1 - p]
		assert_gt(vt.tile_center_px(own[0]).y, vt.tile_center_px(other[0]).y, "플레이어 %d" % p)


func test_screen_to_tile_roundtrip() -> void:
	for flip in [false, true]:
		var vt := ViewTransform.new(map, flip)
		for t in map.cols * map.rows:
			assert_eq(vt.screen_to_tile(vt.tile_center_px(t)), t)
		var r := vt.map_rect()
		assert_eq(r, Rect2(28, 240, 1024, 972))
		assert_eq(vt.screen_to_tile(r.position + Vector2(0.5, 0.5)), map.tile_index(0, 8 if flip else 0))
		assert_eq(vt.screen_to_tile(r.end - Vector2(0.5, 0.5)), map.tile_index(7, 0 if flip else 8))


func test_outside_board_is_minus_one() -> void:
	var vt := ViewTransform.new(map, true)
	for pt in [Vector2(500, 200), Vector2(500, 239.5), Vector2(500, 1220), Vector2(500, 1300), Vector2(20, 600), Vector2(1060, 600)]:
		assert_eq(vt.screen_to_tile(pt), -1, str(pt))


func test_sim_to_screen_formula() -> void:
	var vt := ViewTransform.new(map, false)
	assert_eq(vt.sim_to_screen(Vector2i(1000, 2000)), Vector2(28 + 128, 240 + 216))
	var fl := ViewTransform.new(map, true)
	assert_eq(fl.sim_to_screen(Vector2i(0, 9000)), Vector2(28, 240))


## 구현사항 75 §4: 혼자 하기 8×8 맵
func test_solo_map_is_not_flipped_and_centered() -> void:
	var solo := TestSim.defs().solo_map
	var vt := ViewTransform.for_player(solo, 0)
	assert_false(vt.flip, "구역이 하나면 뒤집지 않는다")
	assert_true(ViewTransform.for_player(map, 0).flip)
	var r := vt.map_rect()
	assert_eq(r.get_center().y, ViewTransform.new(map, false).map_rect().get_center().y, "판 가운데는 9행 판과 같은 자리")
	assert_eq(r.position.y, 294.0)


func test_solo_tile_round_trip() -> void:
	var solo := TestSim.defs().solo_map
	var vt := ViewTransform.for_player(solo, 0)
	assert_eq(vt.tile_center_px(solo.tile_index(0, 0)), Vector2(92, 348))
	for t in solo.cols * solo.rows:
		assert_eq(vt.screen_to_tile(vt.tile_center_px(t)), t)


## 203 §12: 긴 화면 칸 높이 = 108 + 남는 높이 / 9 (정수), 상한 128
func test_tile_h_for_extra() -> void:
	assert_eq(ViewTransform.tile_h_for(0.0), 108.0)
	assert_eq(ViewTransform.tile_h_for(-50.0), 108.0)
	assert_eq(ViewTransform.tile_h_for(8.0), 108.0)
	assert_eq(ViewTransform.tile_h_for(170.0), 126.0)
	assert_eq(ViewTransform.tile_h_for(180.0), 128.0)
	assert_eq(ViewTransform.tile_h_for(900.0), 128.0, "정사각까지")
	assert_eq(ViewTransform.grow_for(126.0), 162.0)
	assert_eq(ViewTransform.grow_for(108.0), 0.0)


func test_taller_tiles_keep_width_and_round_trip() -> void:
	var vt := ViewTransform.new(map, true, 126.0)
	assert_eq(vt.map_rect(), Rect2(28, 240, 1024, 9 * 126))
	assert_eq(vt.grow(), 162.0)
	assert_almost_eq(vt.unit_foot_px(0) - vt.tile_center_px(0), Vector2(0, 32.0 * 126.0 / 108.0), Vector2(0.001, 0.001))
	for t in map.cols * map.rows:
		assert_eq(vt.screen_to_tile(vt.tile_center_px(t)), t)
	vt.set_tile_h(108.0)
	assert_eq(vt.map_rect(), Rect2(28, 240, 1024, 972), "되돌리면 전과 같다")


## 행이 적은 판(혼자 6×6)도 긴 화면에서 판 자리 가운데
func test_short_map_centered_when_tall() -> void:
	var solo := DefsLoader.build(DataFiles.load_raw()).solo_map
	if solo == null:
		pass_test("혼자 맵 없음")
		return
	var vt := ViewTransform.new(solo, false, 126.0)
	var r := vt.map_rect()
	assert_almost_eq(r.get_center().y, 240.0 + 9 * 126.0 / 2.0, 0.01)
