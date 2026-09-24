extends GutTest
## 구현사항 33 §4: 쿼터뷰 맵 계산

var map: MapModel


func before_all() -> void:
	map = DefsLoader.build(DataFiles.load_raw()).map


func _view(local_player: int) -> MapView:
	var v := MapView.new()
	add_child_autofree(v)
	v.setup(map, ViewTransform.for_player(map, local_player), local_player)
	return v


func _rows(tiles: Array) -> Dictionary:
	var out := {}
	for t in tiles:
		out[t / map.cols] = out.get(t / map.cols, 0) + 1
	return out


func test_lip_tiles_unflipped() -> void:
	# 로컬 1 = 반전 없음: 화면 아래 = 행 +1
	assert_eq(_rows(_view(1).lip_tiles()), {3: 6, 7: 6})


func test_lip_tiles_flipped() -> void:
	assert_eq(_rows(_view(0).lip_tiles()), {1: 6, 5: 6})


func test_zone_texture_by_local_player() -> void:
	var v := _view(0)
	assert_eq(v.zone_texture_name(0), "q_zone_mine")
	assert_eq(v.zone_texture_name(1), "q_zone_partner")
	assert_eq(_view(1).zone_texture_name(1), "q_zone_mine")


func test_zone_outline_is_perimeter() -> void:
	var v := _view(0)
	for z in 2:
		assert_eq(v.zone_edges(z).size(), 18, "6×3 구역 바깥 변")
	var e: Array = v.zone_edges(0)[0]
	assert_true(v.vt.map_rect().grow(1).has_point(e[0]))
