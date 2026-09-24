class_name MapView
extends Node2D
## 8자 맵 칸 그리기 (구현사항 09 §5, 31 §4). 경로·공유 경로·스폰·구역 칸을 타일 그림으로 (없으면 단색).
## 구역 색은 반투명으로 덮고, 활성 구역은 테두리를 굵게. 경로에는 흐름 방향 V자.

const GAP := 3.0
## 경로 타일을 밝게 그리는 배율 (어두운 적이 묻히지 않게, 31 §4-2)
const PATH_TINT := Color(1.35, 1.35, 1.45)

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
## 경로 칸 → 화면 기준 흐름 방향 (단위 벡터)
var _flow_px := {}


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
	_flow_px.clear()
	var dirs := MapArt.flow_dirs(map)
	for t in dirs:
		var cr: Vector2i = Vector2i(t % map.cols, t / map.cols) + dirs[t]
		_flow_px[t] = (vt.tile_center_px(map.tile_index(cr.x, cr.y)) - vt.tile_center_px(t)).normalized()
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
	var tex_path := MapArt.texture("tile_path")
	var tex_shared := MapArt.texture("tile_shared")
	var tex_floor := MapArt.texture("tile_floor")
	var tex_gate := MapArt.texture("spawn_gate")
	for t in map.cols * map.rows:
		var c := vt.tile_center_px(t)
		var r := Rect2(c - Vector2(s, s) / 2 + Vector2(GAP, GAP), Vector2(s - GAP * 2, s - GAP * 2))
		if _path_count.has(t):
			var shared: bool = _path_count[t] > 1
			var tex := tex_shared if shared else tex_path
			if tex:
				draw_texture_rect(tex, r, false, PATH_TINT)
			else:
				draw_rect(r, ViewPalette.SHARED_PATH if shared else ViewPalette.PATH)
			if _spawns.has(t):
				if tex_gate:
					draw_texture_rect(tex_gate, r, false)
				else:
					draw_rect(r, ViewPalette.SPAWN)
			elif _flow_px.has(t):
				_draw_chevron(c, _flow_px[t])
		elif map.tile_owner.has(t):
			var owner: int = map.tile_owner[t]
			var zc := ViewPalette.MY_ZONE if owner == local_player else ViewPalette.PARTNER_ZONE
			if tex_floor:
				draw_texture_rect(tex_floor, r, false)
				draw_rect(r, Color(zc, 0.6 if owner == drop_zone else 0.35))
			else:
				draw_rect(r, zc.darkened(0.2) if owner == drop_zone else zc.darkened(0.55))
			draw_rect(r, zc, false, 6.0 if owner == active_zone else 2.0)
			if t == selected_tile:
				draw_rect(r.grow(-4.0), ViewPalette.SELECT, false, 8.0)


## 경로 흐름 V자 (31 §4-2)
func _draw_chevron(c: Vector2, d: Vector2) -> void:
	var side := Vector2(-d.y, d.x)
	var tip := c + d * 16.0
	var pts := PackedVector2Array([tip - d * 22.0 + side * 20.0, tip, tip - d * 22.0 - side * 20.0])
	draw_polyline(pts, ViewPalette.FLOW, 6.0)
