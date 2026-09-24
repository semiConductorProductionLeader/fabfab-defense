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


func test_props_stay_off_board() -> void:
	var vt := ViewTransform.new(_map(), false)
	var board := vt.map_rect()
	board.size.y += ViewTransform.SLAB
	for p in MapArt.PROPS:
		var r := MapArt.prop_rect(p)
		if MapArt.prop_texture(p["name"]) == null:
			continue
		assert_false(r.intersects(board), p["name"] + " 보드와 겹침")
		assert_true(ViewTransform.MAP_AREA.encloses(r), p["name"] + " 맵 영역 밖")
