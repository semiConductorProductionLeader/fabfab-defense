extends GutTest
## 구현사항 09 §10 인게임 씬 연기(smoke) 테스트. 프레임 대신 step(0.05)를 직접 부른다.

const SCENE := "res://scenes/Match.tscn"

var screen: MatchScreen


func before_each() -> void:
	screen = load(SCENE).instantiate()
	screen.auto_process = false
	screen.start(TestSim.config(11, true), 0)
	add_child_autofree(screen)


func _state() -> MatchState:
	return screen.session.sim.state


func _steps(n: int) -> void:
	for i in n:
		screen.step(0.05)


func _give(zone: int, def_id: String, bench_idx: int) -> UnitState:
	var u := _state().new_unit(screen.defs.unit_by_id[def_id], zone)
	_state().players[zone].bench[bench_idx] = u
	return u


func test_runs_frames_without_errors() -> void:
	_steps(300)
	assert_gt(_state().tick, 0)
	assert_eq(_state().tick, 600, "2배속 300턴")


## 33 §3: 유닛과 적이 한 무리로 발밑 y 정렬
func test_actors_are_y_sorted_together() -> void:
	assert_true(screen.actors.y_sort_enabled)
	assert_eq(screen.unit_layer.get_parent(), screen.actors)
	assert_eq(screen.enemy_layer.get_parent(), screen.actors)
	assert_true(screen.unit_layer.y_sort_enabled)
	assert_true(screen.enemy_layer.y_sort_enabled)


func test_enemy_nodes_follow_state() -> void:
	for i in 10:
		_steps(30)
		assert_eq(screen.enemy_layer.count(), _state().enemies.size())
	assert_gt(_state().enemies.size(), 0)


func test_drag_bench_to_tile_places_unit() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_drag(screen.bench_bar.slot_center(0), screen.vt.tile_center_px(tile))
	_steps(1)
	assert_true(_state().players[0].tiles.has(tile))
	assert_eq(screen.unit_layer.count(), 1)


func test_drag_tile_to_bench_unplaces() -> void:
	_give(0, "silicon", 0)
	var tile: int = screen.defs.map.zone_tiles[0][2]
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, tile))
	_steps(1)
	screen.debug_drag(screen.vt.tile_center_px(tile), screen.bench_bar.slot_center(3))
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile))
	assert_eq(screen.unit_layer.count(), 0)


func test_flip_for_local_player_zero() -> void:
	assert_true(screen.vt.flip)
	var own: int = screen.defs.map.zone_tiles[0][0]
	assert_gt(screen.vt.tile_center_px(own).y, screen.vt.map_rect().get_center().y)


func test_speed_button_submits_set_speed() -> void:
	screen.hud.speed_button.pressed.emit()
	_steps(2)
	assert_eq(_state().speed, 1)


func test_zone_toggle_switches_bench() -> void:
	assert_true(screen.action_bar.zone_button.visible, "혼자 하기는 두 구역")
	assert_eq(screen.active_zone, 0)
	screen.action_bar.zone_button.pressed.emit()
	assert_eq(screen.active_zone, 1)
	_give(1, "copper", 4)
	screen.step(0.0)
	assert_not_null(screen.bench_bar.icon_texture(4))
	assert_null(screen.bench_bar.icon_texture(0))


# ── 탭으로 배치 (구현사항 21) ────────────────────────────────

func test_tap_bench_then_tile_places() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_tap(screen.bench_bar.slot_center(0))
	assert_eq(screen.selected, {"kind": "bench", "index": 0})
	assert_eq(screen.bench_bar.selected_index, 0, "보관함 선택 표시")
	assert_eq(screen.map_view.drop_zone, 0, "옮길 수 있는 구역 강조")
	assert_false(screen.unit_info.visible, "첫 탭은 정보 패널을 열지 않는다")
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.selected["kind"], "none")
	assert_eq(screen.bench_bar.selected_index, -1)
	assert_eq(screen.map_view.drop_zone, -1)
	_steps(1)
	assert_true(_state().players[0].tiles.has(tile))


func test_tap_tile_then_bench_unplaces() -> void:
	_give(0, "silicon", 0)
	var tile: int = screen.defs.map.zone_tiles[0][2]
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, tile))
	_steps(1)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.map_view.selected_tile, tile, "칸 선택 표시")
	screen.debug_tap(screen.bench_bar.slot_center(4))
	assert_eq(screen.map_view.selected_tile, -1)
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile))
	assert_not_null(_state().players[0].bench[0])


func test_selection_cleared_on_zone_switch() -> void:
	_give(0, "silicon", 0)
	_give(1, "copper", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	screen.action_bar.zone_button.pressed.emit()
	assert_eq(screen.selected["kind"], "none")
	assert_eq(screen.bench_bar.selected_index, -1)


func test_selection_cleared_when_unit_leaves() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	screen.session.submit(Cmd.make(Cmd.SELL, 0, 0, Cmd.bench_location(0)))
	_steps(1)
	assert_eq(screen.selected["kind"], "none")
	assert_eq(screen.bench_bar.selected_index, -1)


func test_drag_clears_selection() -> void:
	_give(0, "silicon", 0)
	_give(0, "copper", 1)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	var tile: int = screen.defs.map.zone_tiles[0][1]
	screen.debug_drag(screen.bench_bar.slot_center(1), screen.vt.tile_center_px(tile))
	assert_eq(screen.selected["kind"], "none")
	_steps(1)
	assert_eq(_state().players[0].tiles.get(tile).def.id, "copper", "드래그 명령만")
	assert_not_null(_state().players[0].bench[0])


## 리뷰 C1: 동료 복귀로 활성 구역이 자동으로 바뀌면 다른 구역 보관함 선택을 푼다 (같은 칸 번호로 PLACE 금지)
func test_selection_cleared_when_control_returns() -> void:
	_give(0, "silicon", 0)
	_give(1, "copper", 0)
	screen.action_bar.zone_button.pressed.emit()
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	assert_eq(screen.selected["kind"], "bench")
	_state().players[1].controlled_by = 1
	screen._on_overlay_event({"type": SimConst.Ev.CONTROL_CHANGED, "player": 1, "controlled_by": 1})
	screen.step(0.0)
	assert_eq(screen.active_zone, 0)
	assert_eq(screen.selected["kind"], "none")
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_tap(screen.vt.tile_center_px(tile))
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile), "고르지 않은 유닛이 배치되면 안 된다")


## 리뷰 I1: 빈 곳에서 시작한 밀기는 선택과 강조를 함께 유지한다
func test_swipe_from_empty_keeps_highlight() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	var a: int = screen.defs.map.zone_tiles[0][0]
	var b: int = screen.defs.map.zone_tiles[0][5]
	screen.debug_drag(screen.vt.tile_center_px(a), screen.vt.tile_center_px(b))
	assert_eq(screen.selected["kind"], "bench")
	assert_eq(screen.map_view.drop_zone, 0)


## 리뷰 I2: 고른 칸의 유닛이 다른 유닛으로 바뀌면(교환 적용) 선택을 푼다
func test_selection_cleared_when_unit_swapped() -> void:
	_give(0, "silicon", 0)
	_give(0, "copper", 1)
	var a: int = screen.defs.map.zone_tiles[0][0]
	var b: int = screen.defs.map.zone_tiles[0][1]
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, a))
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 1, b))
	_steps(1)
	screen.debug_tap(screen.vt.tile_center_px(b))
	assert_eq(screen.selected, {"kind": "tile", "tile": b})
	screen.session.submit(Cmd.make(Cmd.MOVE, 0, 0, a, b))
	_steps(1)
	assert_eq(_state().players[0].tiles[b].def.id, "silicon")
	assert_eq(screen.selected["kind"], "none")
