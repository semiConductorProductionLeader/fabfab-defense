class_name MapView
extends Node2D
## 8자 맵 쿼터뷰 (구현사항 33 §4). 바깥 바닥 → 보드 앞면 → 칸 윗면 → 앞턱·그림자 → V자·스폰 → 윤곽·선택 → 소품.
## 구역은 타일 그림으로 구분하고, 활성·놓기 강조는 곱색으로 한다.

## 경로 타일을 밝게 그리는 배율 (어두운 적이 묻히지 않게, 31 §4-2)
const PATH_TINT := Color(1.35, 1.35, 1.45)
const INACTIVE_TINT := Color(0.72, 0.72, 0.76)
const DROP_TINT := Color(1.3, 1.3, 1.3)
const BG_TINT := Color(0.45, 0.47, 0.55)
## 배치 칸 앞턱 높이, 그림자 높이
const LIP := 10.0
const SHADE := 14.0
## 바깥 바닥 타일 한 장의 화면 크기 (32px × 4)
const BG_TILE := 128.0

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
var _lips: Array[int] = []
## 경로 칸 중 화면 바로 위가 보드 밖인 칸
var _top_edge_paths: Array[int] = []
var _edges := [[], []]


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
	_lips.clear()
	_top_edge_paths.clear()
	var down := -1 if vt.flip else 1
	for t in map.cols * map.rows:
		var col := t % map.cols
		var row := t / map.cols
		var below := row + down
		if map.tile_owner.has(t) and below >= 0 and below < map.rows and _path_count.has(map.tile_index(col, below)):
			_lips.append(t)
		var above := row - down
		if _path_count.has(t) and (above < 0 or above >= map.rows):
			_top_edge_paths.append(t)
	for z in 2:
		_edges[z] = _compute_edges(z)
	queue_redraw()


## 배치 칸 중 화면상 바로 아래가 경로인 칸 (앞턱을 그린다)
func lip_tiles() -> Array[int]:
	return _lips


func zone_texture_name(owner: int) -> String:
	return "q_zone_mine" if owner == local_player else "q_zone_partner"


## 구역 바깥 경계 선분 [a, b] (화면 좌표)
func zone_edges(owner: int) -> Array:
	return _edges[owner]


func _compute_edges(owner: int) -> Array:
	var out := []
	var hw := ViewTransform.TILE_W / 2
	var hh := ViewTransform.TILE_H / 2
	for t in map.zone_tiles[owner]:
		var col: int = t % map.cols
		var row: int = t / map.cols
		var c := vt.tile_center_px(t)
		var tl := c + Vector2(-hw, -hh)
		var tr_ := c + Vector2(hw, -hh)
		var bl := c + Vector2(-hw, hh)
		var br := c + Vector2(hw, hh)
		# 화면 위·아래 이웃 (반전이면 맵 행이 반대)
		var up := row + (1 if vt.flip else -1)
		var dn := row + (-1 if vt.flip else 1)
		if not _same_zone(col, up, owner):
			out.append([tl, tr_])
		if not _same_zone(col, dn, owner):
			out.append([bl, br])
		if not _same_zone(col - 1, row, owner):
			out.append([tl, bl])
		if not _same_zone(col + 1, row, owner):
			out.append([tr_, br])
	return out


func _same_zone(col: int, row: int, owner: int) -> bool:
	if col < 0 or col >= map.cols or row < 0 or row >= map.rows:
		return false
	return map.tile_owner.get(map.tile_index(col, row), -1) == owner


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
	_draw_background()
	_draw_slab()
	for t in map.cols * map.rows:
		_draw_tile_top(t)
	for t in _lips:
		_draw_lip(t)
	for t in _top_edge_paths:
		_shade(_tile_rect(t).position, SHADE)
	for t in map.cols * map.rows:
		if _path_count.has(t) and not _spawns.has(t) and _flow_px.has(t):
			_draw_chevron(vt.tile_center_px(t), _flow_px[t])
	for z in 2:
		var zc := ViewPalette.MY_ZONE if z == local_player else ViewPalette.PARTNER_ZONE
		var w := 5.0 if z == active_zone else 2.0
		for e in _edges[z]:
			draw_line(e[0], e[1], zc.lightened(0.2), w)
	if selected_tile >= 0:
		draw_rect(_tile_rect(selected_tile).grow(-4.0), ViewPalette.SELECT, false, 6.0)
	for p in MapArt.PROPS:
		var tex := MapArt.prop_texture(p["name"])
		if tex:
			draw_texture_rect(tex, MapArt.prop_rect(p), false)


func _draw_background() -> void:
	var area := ViewTransform.MAP_AREA
	var tex := MapArt.texture("bg_floor")
	if tex == null:
		draw_rect(area, ViewPalette.BACKGROUND)
		return
	var y := area.position.y
	while y < area.end.y:
		var x := area.position.x
		var h := minf(BG_TILE, area.end.y - y)
		while x < area.end.x:
			var w := minf(BG_TILE, area.end.x - x)
			draw_texture_rect_region(tex, Rect2(x, y, w, h), Rect2(0, 0, 32 * w / BG_TILE, 32 * h / BG_TILE), BG_TINT)
			x += BG_TILE
		y += BG_TILE


func _draw_slab() -> void:
	var r := vt.map_rect()
	var y := r.end.y
	var tex := MapArt.texture("q_slab_side")
	for c in map.cols:
		var cell := Rect2(r.position.x + c * ViewTransform.TILE_W, y, ViewTransform.TILE_W, ViewTransform.SLAB)
		if tex:
			draw_texture_rect(tex, cell, false)
		else:
			draw_rect(cell, ViewPalette.SLAB)
	_shade(Vector2(r.position.x, y + ViewTransform.SLAB), 16.0, r.size.x, 0.45)


func _draw_tile_top(t: int) -> void:
	var r := _tile_rect(t)
	if _path_count.has(t):
		var shared: bool = _path_count[t] > 1
		var tex := MapArt.texture("q_shared" if shared else "q_path")
		if tex:
			draw_texture_rect(tex, r, false, PATH_TINT)
		else:
			draw_rect(r, ViewPalette.SHARED_PATH if shared else ViewPalette.PATH)
		if _spawns.has(t):
			var gate := MapArt.texture("spawn_gate")
			if gate:
				draw_texture_rect(gate, r, false)
			else:
				draw_rect(r, ViewPalette.SPAWN)
	elif map.tile_owner.has(t):
		var owner: int = map.tile_owner[t]
		var tint := Color.WHITE
		if owner == drop_zone:
			tint = DROP_TINT
		elif owner != active_zone:
			tint = INACTIVE_TINT
		var tex := MapArt.texture(zone_texture_name(owner))
		if tex:
			draw_texture_rect(tex, r, false, tint)
		else:
			var zc := ViewPalette.MY_ZONE if owner == local_player else ViewPalette.PARTNER_ZONE
			draw_rect(r, zc.darkened(0.4) * tint)
	draw_rect(r, ViewPalette.SEAM, false, 1.0)


## 배치 칸 앞턱: 아래 경로 칸 윗부분에 옆면 색 + 그림자
func _draw_lip(t: int) -> void:
	var r := _tile_rect(t)
	var owner: int = map.tile_owner[t]
	var zc := ViewPalette.MY_ZONE if owner == local_player else ViewPalette.PARTNER_ZONE
	draw_rect(Rect2(r.position.x, r.end.y, r.size.x, LIP), ViewPalette.lip_color(zc))
	_shade(Vector2(r.position.x, r.end.y + LIP), SHADE)


## 위에서 아래로 옅어지는 검은 띠
func _shade(top_left: Vector2, h: float, w: float = ViewTransform.TILE_W, alpha: float = 0.35) -> void:
	var pts := PackedVector2Array([top_left, top_left + Vector2(w, 0), top_left + Vector2(w, h), top_left + Vector2(0, h)])
	var c0 := Color(0, 0, 0, alpha)
	var c1 := Color(0, 0, 0, 0)
	draw_polygon(pts, PackedColorArray([c0, c0, c1, c1]))


## 경로 흐름 V자 (31 §4-2), 쿼터뷰 눌림 적용 (33 §4-3)
func _draw_chevron(c: Vector2, d: Vector2) -> void:
	var k := ViewTransform.TILE_H / ViewTransform.TILE_W
	var dd := Vector2(d.x, d.y / k).normalized()
	var side := Vector2(-dd.y, dd.x)
	var sq := func(v: Vector2) -> Vector2: return c + Vector2(v.x, v.y * k)
	var tip := dd * 16.0
	var pts := PackedVector2Array([sq.call(tip - dd * 22.0 + side * 20.0), sq.call(tip), sq.call(tip - dd * 22.0 - side * 20.0)])
	draw_polyline(pts, ViewPalette.FLOW, 6.0)
