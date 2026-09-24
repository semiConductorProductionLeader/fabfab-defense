class_name MapView
extends Node2D
## 8자 맵 칸 그리기 (구현사항 09 §5). 경로·공유 경로·스폰·구역 칸. 활성 구역은 테두리를 굵게.

const GAP := 3.0

var map: MapModel
var vt: ViewTransform
var local_player := 0
var active_zone := 0
## 드래그 중 놓을 수 있는 구역 (-1이면 없음)
var drop_zone := -1
## 탭으로 고른 칸 (-1이면 없음, 구현사항 21 §3)
var selected_tile := -1

var _path_count := {}
var _spawns := {}


func setup(p_map: MapModel, p_vt: ViewTransform, p_local_player: int) -> void:
	map = p_map
	vt = p_vt
	local_player = p_local_player
	_path_count.clear()
	_spawns.clear()
	for loop_id in map.loop_paths.size():
		var path: Array = map.loop_paths[loop_id]
		for cr in path:
			var t := map.tile_index(cr.x, cr.y)
			_path_count[t] = _path_count.get(t, 0) + 1
		var sp: Vector2i = path[map.loop_spawn_index[loop_id]]
		_spawns[map.tile_index(sp.x, sp.y)] = true
	queue_redraw()


func set_active_zone(z: int) -> void:
	active_zone = z
	queue_redraw()


func set_selected_tile(t: int) -> void:
	selected_tile = t
	queue_redraw()


func set_drop_zone(z: int) -> void:
	drop_zone = z
	queue_redraw()


func _draw() -> void:
	if map == null:
		return
	draw_rect(vt.map_rect(), ViewPalette.BACKGROUND)
	var s := ViewTransform.TILE_PX
	for t in map.cols * map.rows:
		var c := vt.tile_center_px(t)
		var r := Rect2(c - Vector2(s, s) / 2 + Vector2(GAP, GAP), Vector2(s - GAP * 2, s - GAP * 2))
		if _path_count.has(t):
			var col := ViewPalette.SHARED_PATH if _path_count[t] > 1 else ViewPalette.PATH
			if _spawns.has(t):
				col = ViewPalette.SPAWN
			draw_rect(r, col)
		elif map.tile_owner.has(t):
			var owner: int = map.tile_owner[t]
			var zc := ViewPalette.MY_ZONE if owner == local_player else ViewPalette.PARTNER_ZONE
			var fill := zc.darkened(0.55)
			if owner == drop_zone:
				fill = zc.darkened(0.2)
			draw_rect(r, fill)
			draw_rect(r, zc, false, 6.0 if owner == active_zone else 2.0)
			if t == selected_tile:
				draw_rect(r.grow(-4.0), ViewPalette.SELECT, false, 8.0)
