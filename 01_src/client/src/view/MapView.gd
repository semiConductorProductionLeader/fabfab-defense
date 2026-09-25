class_name MapView
extends Node2D
## 8자 맵 쿼터뷰, 밝고 깔끔하게 (구현사항 33 §4, 43 §4). 바깥 바닥 → 위 공장 벽 띠 → 보드 판 → 공유 경로 띠 → V자·스폰 문 → 구역 섬 → 선택 칸. (아래 컨베이어는 MatchScreen.belt)
## 타일 그림 대신 넓은 단색 면 + 둥근 모서리 + 두꺼운 앞면(StyleBoxFlat 아래 테두리)으로 그린다.

const GROUND := Color("d3e6e2")
const GROUND_ALT := Color("c7ddd8")
const PATH_TOP := Color("efe5cf")
const SHARED_TOP := Color("e5d8bb")
const PATH_EDGE := Color("cdb991")
const BOARD_SIDE := Color("b39a70")
const FLOW := Color("b9a57fb3")
const MINE_TOP := Color("c4efe6")
const MINE_SIDE := Color("5aaea2")
const MINE_LINE := Color("a3dcd1")
## 동료 구역 주황 (67 §4)
const PARTNER_TOP := Color("ffd3a1")
const PARTNER_SIDE := Color("e08a3c")
const PARTNER_LINE := Color("f6b977")
## 구역 섬 앞면 높이, 보드 윗면 테두리, 바깥 바닥 체크 한 칸
const ZONE_SIDE := 22
const PATH_BORDER := 4
const GROUND_TILE := 128.0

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
var _zone_rects := [Rect2(), Rect2()]
var _board_box: StyleBoxFlat
var _zone_box := StyleBoxFlat.new()
var _active_box: StyleBoxFlat


func _init() -> void:
	_board_box = StyleBoxFlat.new()
	_board_box.bg_color = PATH_TOP
	_board_box.border_color = PATH_EDGE
	_board_box.set_border_width_all(PATH_BORDER)
	_board_box.set_corner_radius_all(28)
	_board_box.shadow_color = Color(0, 0, 0, 0.22)
	_board_box.shadow_size = 14
	_board_box.shadow_offset = Vector2(0, 8)
	_zone_box.set_corner_radius_all(18)
	_zone_box.border_width_bottom = ZONE_SIDE
	_zone_box.shadow_color = Color(0, 0, 0, 0.2)
	_zone_box.shadow_size = 10
	_zone_box.shadow_offset = Vector2(0, 6)
	_active_box = StyleBoxFlat.new()
	_active_box.draw_center = false
	_active_box.border_color = Color.WHITE
	_active_box.set_border_width_all(5)
	_active_box.set_corner_radius_all(18)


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
	_zone_rects.clear()
	for z in map.zone_tiles.size():
		var r := Rect2()
		for t in map.zone_tiles[z]:
			r = _tile_rect(t) if r.size == Vector2.ZERO else r.merge(_tile_rect(t))
		_zone_rects.append(r)
	_board_box.border_width_bottom = int(ViewTransform.SLAB)
	queue_redraw()


## 구역 윗면 화면 사각형 (그 구역 칸 윗면의 합집합)
func zone_rect(owner: int) -> Rect2:
	return _zone_rects[owner]


## 구역 섬 색 {top, side, line}: 로컬 구역은 민트, 동료는 주황. 놓기 구역은 밝게, 활성 아닌 구역은 어둡게.
func zone_colors(owner: int) -> Dictionary:
	var mine := owner == local_player
	var c := {
		"top": MINE_TOP if mine else PARTNER_TOP,
		"side": MINE_SIDE if mine else PARTNER_SIDE,
		"line": MINE_LINE if mine else PARTNER_LINE,
	}
	for k in c:
		if owner == drop_zone:
			c[k] = c[k].lightened(0.25)
		elif owner != active_zone:
			c[k] = c[k].darkened(0.1)
	return c


func set_active_zone(z: int) -> void:
	active_zone = z
	queue_redraw()


func set_selected_tile(t: int) -> void:
	selected_tile = t
	queue_redraw()


func set_drop_zone(z: int) -> void:
	drop_zone = z
	queue_redraw()


func _tile_rect(t: int) -> Rect2:
	var c := vt.tile_center_px(t)
	var s := Vector2(ViewTransform.TILE_W, ViewTransform.TILE_H)
	return Rect2(c - s / 2, s)


func _draw() -> void:
	if map == null:
		return
	_draw_ground()
	var wall := MapArt.bg_texture(MapArt.WALL)
	if wall:
		draw_texture_rect(wall, MapArt.WALL_RECT, false)
	var board := vt.map_rect()
	draw_style_box(_board_box, Rect2(board.position, board.size + Vector2(0, ViewTransform.SLAB)))
	var inner := board.grow(-PATH_BORDER)
	for t in _path_count:
		if _path_count[t] > 1:
			draw_rect(_tile_rect(t).intersection(inner), SHARED_TOP)
	for t in _flow_px:
		if not _spawns.has(t):
			_draw_chevron(vt.tile_center_px(t), _flow_px[t])
	var gate := MapArt.texture("spawn_gate")
	for t in _spawns:
		if gate:
			draw_texture_rect(gate, _tile_rect(t).grow(-8.0), false)
		else:
			draw_rect(_tile_rect(t).grow(-8.0), ViewPalette.SPAWN)
	for z in _zone_rects.size():
		_draw_zone(z)
	if selected_tile >= 0:
		var r := _tile_rect(selected_tile).grow(-4.0)
		draw_rect(r.grow(4.0), Color(0, 0, 0, 0.5), false, 2.0)
		draw_rect(r, ViewPalette.SELECT, false, 6.0)


func _draw_ground() -> void:
	var area := ViewTransform.MAP_AREA
	draw_rect(area, GROUND)
	var row := 0
	var y := area.position.y
	while y < area.end.y:
		var x := area.position.x + (GROUND_TILE if row % 2 == 1 else 0.0)
		while x < area.end.x:
			draw_rect(Rect2(x, y, GROUND_TILE, GROUND_TILE).intersection(area), GROUND_ALT)
			x += GROUND_TILE * 2
		y += GROUND_TILE
		row += 1


## 구역 섬: 앞면(아래 테두리)·그림자·윗면 → 칸 사이 선 → 활성 테두리
func _draw_zone(z: int) -> void:
	var r: Rect2 = _zone_rects[z]
	var c := zone_colors(z)
	_zone_box.bg_color = c["top"]
	_zone_box.border_color = c["side"]
	draw_style_box(_zone_box, Rect2(r.position, r.size + Vector2(0, ZONE_SIDE)))
	var x := r.position.x + ViewTransform.TILE_W
	while x < r.end.x - 1.0:
		draw_line(Vector2(x, r.position.y + 6), Vector2(x, r.end.y - 6), c["line"], 2.0)
		x += ViewTransform.TILE_W
	var y := r.position.y + ViewTransform.TILE_H
	while y < r.end.y - 1.0:
		draw_line(Vector2(r.position.x + 6, y), Vector2(r.end.x - 6, y), c["line"], 2.0)
		y += ViewTransform.TILE_H
	if z == active_zone:
		draw_style_box(_active_box, r)


## 경로 흐름 V자 (31 §4-2), 쿼터뷰 눌림 적용 (33 §4-4)
func _draw_chevron(c: Vector2, d: Vector2) -> void:
	var k := ViewTransform.TILE_H / ViewTransform.TILE_W
	var dd := Vector2(d.x, d.y / k).normalized()
	var side := Vector2(-dd.y, dd.x)
	var sq := func(v: Vector2) -> Vector2: return c + Vector2(v.x, v.y * k)
	var tip := dd * 16.0
	var pts := PackedVector2Array([sq.call(tip - dd * 22.0 + side * 20.0), sq.call(tip), sq.call(tip - dd * 22.0 - side * 20.0)])
	draw_polyline(pts, FLOW, 6.0)
