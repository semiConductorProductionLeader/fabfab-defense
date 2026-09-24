extends GutTest

var map: MapModel


func before_all() -> void:
	map = DefsLoader.build(DataFiles.load_raw()).map


func test_size_and_zones() -> void:
	assert_eq(map.cols, 8)
	assert_eq(map.rows, 9)
	assert_eq(map.zone_tiles[0].size(), 18)
	assert_eq(map.tile_owner.get(map.tile_index(1, 1)), 0)
	assert_eq(map.tile_owner.get(map.tile_index(6, 7)), 1)
	assert_false(map.tile_owner.has(map.tile_index(0, 0)), "경로 칸은 배치 칸이 아니다")
	assert_false(map.tile_owner.has(map.tile_index(3, 4)), "공유 경로는 배치 칸이 아니다")


func test_tile_center() -> void:
	assert_eq(map.tile_center(map.tile_index(2, 3)), Vector2i(2500, 3500))


func test_enemy_pos_spawn_and_interpolation() -> void:
	assert_eq(map.enemy_pos(0, 0), Vector2i(7500, 500))      # 위 루프 스폰 (7,0)
	assert_eq(map.enemy_pos(0, 500), Vector2i(7000, 500))    # (6,0) 방향 절반
	assert_eq(map.enemy_pos(0, 1000), Vector2i(6500, 500))
	assert_eq(map.enemy_pos(1, 0), Vector2i(7500, 8500))     # 아래 루프 스폰 (7,8)


func test_enemy_pos_wraps_each_lap() -> void:
	assert_eq(map.loop_length[0], 22000)
	assert_eq(map.enemy_pos(0, 22000), map.enemy_pos(0, 0))
	assert_eq(map.enemy_pos(0, 22000 * 3 + 1500), map.enemy_pos(0, 1500))


func test_shared_row_flows_right_for_both_loops() -> void:
	# 두 루프 모두 11번째 칸이 (0,4), 18번째 칸이 (7,4)
	for loop_id in 2:
		assert_eq(map.enemy_pos(loop_id, 11000), Vector2i(500, 4500))
		assert_eq(map.enemy_pos(loop_id, 12000), Vector2i(1500, 4500))
		assert_eq(map.enemy_pos(loop_id, 18000), Vector2i(7500, 4500))
