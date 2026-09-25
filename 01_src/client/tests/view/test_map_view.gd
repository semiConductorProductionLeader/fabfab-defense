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
