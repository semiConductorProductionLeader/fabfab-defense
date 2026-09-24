extends GutTest
## 구현사항 31 §4: 경로 흐름 방향, 33 §4-5: 소품 자리


func _map() -> MapModel:
	return TestSim.defs().map


## 칸 → 루프마다의 다음 칸 방향 목록
func _all_dirs(m: MapModel) -> Dictionary:
	var out := {}
	for path in m.loop_paths:
		for i in path.size():
			var a: Vector2i = path[i]
			var b: Vector2i = path[(i + 1) % path.size()]
			var t := m.tile_index(a.x, a.y)
			if not out.has(t):
				out[t] = []
			if not out[t].has(b - a):
				out[t].append(b - a)
	return out


func test_direction_points_to_next_path_tile() -> void:
	var m := _map()
	var dirs: Dictionary = MapArt.flow_dirs(m)
	var all := _all_dirs(m)
	for t in all:
		if all[t].size() == 1:
			assert_eq(dirs.get(t), all[t][0], "tile %d" % t)


func test_split_tile_has_no_direction() -> void:
	var m := _map()
	var dirs: Dictionary = MapArt.flow_dirs(m)
	var all := _all_dirs(m)
	var splits := 0
	for t in all:
		if all[t].size() > 1:
			splits += 1
			assert_false(dirs.has(t), "tile %d" % t)
	assert_eq(splits, 1, "8자 맵은 갈라지는 칸이 하나 (row4 오른쪽 끝)")


func test_shared_row_flows_right() -> void:
	var m := _map()
	var dirs: Dictionary = MapArt.flow_dirs(m)
	for c in range(1, m.cols - 1):
		assert_eq(dirs[m.tile_index(c, 4)], Vector2i(1, 0), "col %d" % c)


func test_zone_tiles_have_no_direction() -> void:
	var m := _map()
	var dirs: Dictionary = MapArt.flow_dirs(m)
	for t in m.tile_owner:
		assert_false(dirs.has(t))


func test_factory_strips_frame_the_board() -> void:
	# 43 §4: 위 = 공장 벽, 아래 = 컨베이어 (소품 대신)
	var vt := ViewTransform.new(_map(), false)
	var board := vt.map_rect()
	var area := ViewTransform.MAP_AREA
	assert_eq(MapArt.WALL_RECT.position, area.position, "위 여백 맨 위부터")
	assert_eq(MapArt.WALL_RECT.size.x, 1080.0)
	assert_between(MapArt.WALL_RECT.end.y, board.position.y, board.position.y + 10.0, "보드 윗면이 아래끝을 덮음")
	var front_end := board.end.y + ViewTransform.SLAB
	assert_between(MapArt.BELT_RECT.position.y, front_end - 1.0, front_end, "앞면 바로 아래")
	assert_eq(MapArt.BELT_RECT.end.y, area.end.y, "받침 바로 위까지")
	assert_eq(MapArt.BELT_RECT.size.x, 1080.0)
	var wall := MapArt.bg_texture(MapArt.WALL)
	var belt := MapArt.bg_texture(MapArt.BELT)
	assert_not_null(wall)
	assert_not_null(belt)
	if belt:
		assert_eq(belt.get_width() * 3.0, MapArt.BELT_PERIOD)
		assert_eq(belt.get_height() * 3.0, MapArt.BELT_RECT.size.y)
	assert_null(MapArt.bg_texture("nope"))
