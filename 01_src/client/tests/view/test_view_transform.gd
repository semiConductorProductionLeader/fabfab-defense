extends GutTest
## 구현사항 09 §4 좌표 변환

var map: MapModel


func before_all() -> void:
	map = TestSim.defs().map


func test_tile_center_unflipped() -> void:
	var vt := ViewTransform.new(map, false)
	assert_eq(vt.tile_center_px(map.tile_index(0, 0)), Vector2(67.5, 197.5))
	assert_eq(vt.tile_center_px(map.tile_index(7, 8)), Vector2(1012.5, 130 + 8.5 * 135))


func test_tile_center_flipped() -> void:
	var vt := ViewTransform.new(map, true)
	assert_eq(vt.tile_center_px(map.tile_index(0, 8)), Vector2(67.5, 197.5), "맨 아래 행이 맨 위로")
	assert_eq(vt.tile_center_px(map.tile_index(3, 0)).y, 130 + 8.5 * 135)


func test_for_player_flips_player_zero() -> void:
	assert_true(ViewTransform.for_player(map, 0).flip)
	assert_false(ViewTransform.for_player(map, 1).flip)


func test_own_zone_is_at_bottom() -> void:
	for p in 2:
		var vt := ViewTransform.for_player(map, p)
		var own: Array = map.zone_tiles[p]
		var other: Array = map.zone_tiles[1 - p]
		assert_gt(vt.tile_center_px(own[0]).y, vt.tile_center_px(other[0]).y, "플레이어 %d" % p)


func test_screen_to_tile_roundtrip_flipped() -> void:
	for flip in [false, true]:
		var vt := ViewTransform.new(map, flip)
		for t in map.cols * map.rows:
			assert_eq(vt.screen_to_tile(vt.tile_center_px(t)), t)
		var top_left := vt.map_rect().position
		assert_eq(vt.screen_to_tile(top_left + Vector2(0.5, 0.5)), map.tile_index(0, 8 if flip else 0))
		var bottom_right := vt.map_rect().end
		assert_eq(vt.screen_to_tile(bottom_right - Vector2(0.5, 0.5)), map.tile_index(7, 0 if flip else 8))


func test_outside_map_is_minus_one() -> void:
	var vt := ViewTransform.new(map, true)
	assert_eq(vt.screen_to_tile(Vector2(500, 129.5)), -1)
	assert_eq(vt.screen_to_tile(Vector2(500, 130 + 1215 + 0.5)), -1)
	assert_eq(vt.screen_to_tile(Vector2(-1, 500)), -1)
	assert_eq(vt.screen_to_tile(Vector2(1080.5, 500)), -1)


func test_sim_to_screen_scales() -> void:
	var vt := ViewTransform.new(map, false)
	assert_eq(vt.sim_to_screen(Vector2i(1000, 2000)), Vector2(135, 130 + 270))
	var fl := ViewTransform.new(map, true)
	assert_eq(fl.sim_to_screen(Vector2i(1000, 2000)), Vector2(135, 130 + 7000 * 0.135))
