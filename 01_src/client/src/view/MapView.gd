class_name MapView
extends Node2D
## 맵 쿼터뷰, 반짝 팹 작업장 보드 (구현사항 33 §4, 43 §4, 77, 167, 169). 판 뒤 안쪽 벽 → 위 공장 벽 띠 → 판 틀(크림 윗테·코랄 앞면·민트 띠)
## → 컨베이어 벨트(강철 틀·놋쇠 롤러·흐르는 판 이음과 V자)·회전판(틀 + 벨트 폭에 맞춘 원판·칩) → 스폰 문 → 구역 클린룸 바닥판 → 선택 칸.
## 아래 여백도 같은 로봇 얼굴 줄 (위와 반대로 흐른다). 넓은 면 + 적은 수의 굵은 모양, 무늬는 밝기 차이를 작게 (깔끔하게, 33 판단).

## 사거리 타원 점 수 (구현사항 123 §3)
const RANGE_POINTS := 48
## 판 화면 바탕 (벽 그림이 없을 때 체크, 긴 화면 위아래 띠): 안쪽 벽 그림 × 색조의 평균색 (169 §4, 전 연분홍 체크)
const GROUND := Color("aa9893")
const GROUND_ALT := Color("9e8d89")
## 판 뒤 반짝 팹 안쪽 벽 그림 (169 §4): 배율, 곱하는 색조 (판보다 어둡고 채도 낮게)
const BACKDROP_SCALE := 4.0
const BACKDROP_TINT := Color(0.82, 0.8, 0.84)
## 컨베이어 (169 §3, 로비 벨트 그림체): 벨트 면 / 공유 경로 벨트 면 / 판 이음·이음 뒤 밝은 선 / V자 / 강철 틀·안쪽 선 / 놋쇠 롤러
const BELT_TOP := Color("8c9199")
const BELT_SHARED := Color("80858d")
const BELT_SLAT := Color("6f747b")
const BELT_SLAT_HI := Color("a3a8ae")
const BELT_MARK := Color("fff1c8")
const BELT_RAIL := Color("555b63")
const BELT_RAIL_DARK := Color("3a3f46")
const BELT_ROLLER := Color("e2ad48")
const BELT_ROLLER_HI := Color("ffd98a")
## 판 틀 = 반짝 팹 벽 (167 §3-1, 전 강철): 윗면 테두리 크림 윗테 / 앞면 코랄 벽 / 바깥 둘레 짙은 코랄 선
const FRAME_EDGE := Color("fedea5")
const FRAME_SIDE := Color("e87060")
const FRAME_RIM := Color("c2544d")
## 판 앞면 윗부분 띠: 민트 줄 / 짙은 민트 아랫선 (167, 전 노랑·남색 경고 줄무늬 — 이름은 그대로)
const HAZARD_A := Color("8eedbb")
const HAZARD_B := Color("50b88a")
const BOLT := Color("fff4dc")
## 회전판 윗면 / 테두리
const TURN_TOP := Color("e4e6e8")
const TURN_RIM := Color("8e9093")
## 회전판 가운데 빛나는 칩 (167 §3-2): 빛 색·주기, 반짝이 주기·보이는 시간·어긋남, 볼트가 도는 반지름 비
const CHIP_GLOW := Color("ffe27a")
const CHIP_GLOW_PERIOD := 2.0
const CHIP_SCALE := 2.0
## 칩 빛 타원 = 원판 반지름 × 이 값 / 반짝이 자리 = 칩 가운데 + 원판 반지름 × 이 값 (169 §1)
const CHIP_GLOW_RATIO := 0.72
const SPARKLE_AT := Vector2(0.5, -0.75)
const SPARKLE_PERIOD := 2.4
const SPARKLE_TIME := 0.5
const SPARKLE_STEP := 0.53
const BOLT_ORBIT := 0.78
const MINE_TOP := Color("c4efe6")
const MINE_SIDE := Color("5aaea2")
const MINE_LINE := Color("a3dcd1")
## 동료 구역 주황 (67 §4)
const PARTNER_TOP := Color("ffd3a1")
const PARTNER_SIDE := Color("e08a3c")
const PARTNER_LINE := Color("f6b977")
## 구역 섬 앞면 높이, 판 윗면 테두리, 바깥 바닥 체크 한 칸
const ZONE_SIDE := 22
const FRAME_BORDER := 10
## 판 윗면 안쪽 모서리 반지름 (윗면 상자 모서리 28 − 윗테 FRAME_BORDER)
const INNER_RADIUS := 18
## 판 바깥 둘레 선 두께 (사방, 앞면 아래 포함)
const FRAME_RIM_W := 4.0
const GROUND_TILE := 128.0
## 벨트 틀 폭, 앞면 민트 띠 높이
const RAIL_W := 12.0
const HAZARD_H := 14.0
## 민트 띠 아랫선 두께
const MINT_LINE := 4.0
## 벨트 판 이음 간격·두께 (화면 좌표 기준), 틀 위 롤러 간격·크기 (169 §3)
const SLAT_GAP := 32.0
const SLAT_W := 4.0
const ROLLER_GAP := 32.0
const ROLLER := 8.0
const LIP_RAIL_W := 8.0  # 구역 섬 앞면이 덮은 벨트 위 틀을 앞면 바로 밑에 다시 긋는 폭 (V자를 덜 가리게 RAIL_W보다 좁게)
## 구역 바닥판 그림 배율 (32×27 → 칸 128×108, 169 §2)
const PLATE_SCALE := 4.0
## 벨트 흐름 (화면 px/초, 판 배속과 무관) / 되돌아가는 주기 (가로 V자 간격 64·세로 54의 공배수) / 한 주기에 회전판이 도는 바퀴
const BELT_FLOW_SPEED := 36.0
const BELT_CYCLE := 3456.0
const TURNS_PER_CYCLE := 8.0

var map: MapModel
var vt: ViewTransform
var local_player := 0
var active_zone := 0
## 드래그 중 놓을 수 있는 구역 (-1이면 없음)
var drop_zone := -1
## 탭으로 고른 칸 (-1이면 없음, 구현사항 21 §3)
var selected_tile := -1
## 사거리 타원 (구현사항 123): 칸 −1이면 없음
var range_tile := -1
var range_sim := 0

## 벨트 움직임 (px, 0 ~ BELT_CYCLE)
var belt_phase := 0.0
## 벽 흐름 위치 (0 ~ MapArt.WALL_PERIOD, 79 §3)
var wall_offset := 0.0
## 벽 얼굴 표정 시각 (초)
var wall_time := 0.0

var _path_count := {}
var _spawns := {}
## 경로 칸 → {"turn": bool, "dir": 화면 기준 흐름 방향(단위 벡터, 갈라지는 칸은 0), "spin": 화면 기준 회전 방향}
var _belts := {}
var _zone_rects := [Rect2(), Rect2()]
## 판 앞면(두께)까지 덮는 강철 받침 / 그 위 윗면 (StyleBox 하나는 테두리 색이 하나뿐, 7v 리뷰 I-1)
var _slab_box: StyleBoxFlat
## 벽 기계 얼굴 그림 (WallFaces.load_art, 없으면 빈 사전)
var _faces := {}
## 칩 위 반짝이 (45 §2 조각, 없으면 null)
var _sparkle: Texture2D
## 구역 바닥판 (169 §2) / 판 뒤 안쪽 벽 (169 §4), 없으면 null
var _floor_plate: Texture2D
var _backdrop: Texture2D
var _board_box: StyleBoxFlat
## 받침 바깥 짙은 코랄 둘레 (167 §3-1)
var _rim_box: StyleBoxFlat
var _zone_box := StyleBoxFlat.new()
## 회전판 틀 (판 안쪽 둥근 모서리에 닿는 귀퉁이만 둥글게, 169 §1)
var _turn_box := StyleBoxFlat.new()
var _active_box: StyleBoxFlat


func _init() -> void:
	_faces = WallFaces.load_art()
	_sparkle = FactoryDeco.texture("sparkle")
	_floor_plate = MapArt.texture("floor_plate")
	_backdrop = MapArt.bg_texture("match_backdrop")
	_slab_box = StyleBoxFlat.new()
	_slab_box.bg_color = FRAME_SIDE
	_slab_box.set_corner_radius_all(28)
	_rim_box = StyleBoxFlat.new()
	_rim_box.bg_color = FRAME_RIM
	_rim_box.set_corner_radius_all(32)
	_rim_box.shadow_color = Color(0, 0, 0, 0.22)
	_rim_box.shadow_size = 14
	_rim_box.shadow_offset = Vector2(0, 8)
	_board_box = StyleBoxFlat.new()
	_board_box.bg_color = BELT_TOP
	_board_box.border_color = FRAME_EDGE
	_board_box.set_border_width_all(FRAME_BORDER)
	_board_box.set_corner_radius_all(28)
	_zone_box.set_corner_radius_all(18)
	_turn_box.bg_color = BELT_RAIL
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
	_belts.clear()
	var bt := MapArt.belt_tiles(map)
	for t in bt:
		var b: Dictionary = bt[t]
		var d := Vector2.ZERO
		if b["dir"] != Vector2i.ZERO:
			var cr: Vector2i = Vector2i(t % map.cols, t / map.cols) + b["dir"]
			d = (vt.tile_center_px(map.tile_index(cr.x, cr.y)) - vt.tile_center_px(t)).normalized()
		var spin: int = b.get("spin", 0)
		_belts[t] = {"turn": b["kind"] == "turn", "dir": d, "spin": -spin if vt.flip else spin}
	_zone_rects.clear()
	for z in map.zone_tiles.size():
		var r := Rect2()
		for t in map.zone_tiles[z]:
			r = _tile_rect(t) if r.size == Vector2.ZERO else r.merge(_tile_rect(t))
		_zone_rects.append(r)
	queue_redraw()


## 벨트를 흘린다 (77 §4-4). MatchScreen._process가 부른다.
func advance(delta: float) -> void:
	belt_phase = fmod(belt_phase + BELT_FLOW_SPEED * delta, BELT_CYCLE)
	wall_offset = fmod(wall_offset + MapArt.WALL_SPEED * delta, MapArt.WALL_PERIOD)
	wall_time += delta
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


## 칸 −1 또는 사거리 0 이하면 지운다. 바뀔 때만 다시 그린다
func set_range(tile: int, p_range: int) -> void:
	if tile < 0 or p_range <= 0:
		tile = -1
		p_range = 0
	if tile == range_tile and p_range == range_sim:
		return
	range_tile = tile
	range_sim = p_range
	queue_redraw()


## 쿼터뷰 타원 반지름 (sim_to_screen과 같은 비례)
func range_radius_px() -> Vector2:
	return Vector2(range_sim * ViewTransform.TILE_W / float(SimConst.TILE), range_sim * vt.tile_h / float(SimConst.TILE))


func _draw_range() -> void:
	var c := vt.tile_center_px(range_tile)
	var r := range_radius_px()
	var pts := PackedVector2Array()
	for i in RANGE_POINTS:
		var a := TAU * i / RANGE_POINTS
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	var fill := ViewPalette.SELECT
	fill.a = 0.28
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, Color(0, 0, 0, 0.45), 8.0, true)
	draw_polyline(pts, ViewPalette.SELECT, 5.0, true)


func set_drop_zone(z: int) -> void:
	drop_zone = z
	queue_redraw()


func _tile_rect(t: int) -> Rect2:
	var c := vt.tile_center_px(t)
	var s := Vector2(ViewTransform.TILE_W, vt.tile_h)
	return Rect2(c - s / 2, s)


## 벽 조각 왼쪽 x들 (정수 px, 한 바퀴 간격). 벽 자리 폭을 모두 덮는다.
func wall_xs() -> Array[float]:
	return _row_xs(roundf(wall_offset) - MapArt.WALL_PERIOD)


## 아래 줄 조각 왼쪽 x들: 위 벽과 반대(왼쪽)로 흐르고, 반 바퀴 어긋나 같은 얼굴이 위아래로 겹치지 않는다
func bottom_xs() -> Array[float]:
	return _row_xs(-fmod(roundf(wall_offset) + roundf(MapArt.WALL_PERIOD / 2.0), MapArt.WALL_PERIOD))


func _row_xs(x: float) -> Array[float]:
	var xs: Array[float] = []
	while x < MapArt.WALL_RECT.end.x:
		xs.append(x)
		x += MapArt.WALL_PERIOD
	return xs


## 아래 로봇 줄 자리 (판 앞면 바로 아래 ~ 받침 위, 긴 화면이면 판이 길어진 만큼 내려간다)
func bottom_rect() -> Rect2:
	return Rect2(MapArt.BELT_RECT.position + Vector2(0, vt.grow()), MapArt.BELT_RECT.size)


## 벽 얼굴 그리기 목록 [{rect: 화면, src: 시트 칸}] — 벽 조각마다 얼굴 전부
func wall_face_draws() -> Array[Dictionary]:
	return _face_draws(wall_xs(), MapArt.WALL_RECT.position.y, 0.0, wall_time)


## 아래 줄 얼굴 (그림 위를 잘라낸 만큼 올라가고, 표정은 위 줄과 다른 때에 바뀐다)
func bottom_face_draws() -> Array[Dictionary]:
	var scale := MapArt.WALL_RECT.size.y / MapArt.WALL_TEX_H
	return _face_draws(bottom_xs(), bottom_rect().position.y, MapArt.BOTTOM_CROP * scale, wall_time + MapArt.BOTTOM_TIME_SHIFT)


func _face_draws(xs: Array[float], y: float, crop: float, t: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _faces.is_empty():
		return out
	var cell: Vector2 = _faces["cell"]
	var faces: Array = _faces["faces"]
	var scale := MapArt.WALL_RECT.size.y / MapArt.WALL_TEX_H
	for x in xs:
		for i in faces.size():
			var at: Vector2 = Vector2(x, y - crop) + (faces[i] as Vector2) * scale
			out.append({"rect": Rect2(at, cell * scale),
				"src": Rect2(Vector2(i * cell.x, WallFaces.expr_at(i, t) * cell.y), cell)})
	return out


func _draw_wall() -> void:
	var wall := MapArt.bg_texture(MapArt.WALL)
	if wall == null:
		return
	var r := MapArt.WALL_RECT
	for x in wall_xs():
		draw_texture_rect(wall, Rect2(x, r.position.y, MapArt.WALL_PERIOD, r.size.y), false)
	# 아래 줄: 그림 위(파이프 끝)를 잘라 자리 높이에 맞춘다
	var b := bottom_rect()
	var src_y := MapArt.BOTTOM_CROP
	var src := Rect2(0, src_y, wall.get_width(), wall.get_height() - src_y)
	for x in bottom_xs():
		draw_texture_rect_region(wall, Rect2(x, b.position.y, MapArt.WALL_PERIOD, b.size.y), src)
	if _faces.is_empty():
		return
	var sheet: Texture2D = _faces["sheet"]
	for f in wall_face_draws() + bottom_face_draws():
		draw_texture_rect_region(sheet, f["rect"], f["src"])


func _draw() -> void:
	if map == null:
		return
	_draw_ground()
	_draw_wall()
	var board := vt.map_rect()
	var slab := Rect2(board.position, board.size + Vector2(0, ViewTransform.SLAB))
	draw_style_box(_rim_box, slab.grow(FRAME_RIM_W))
	draw_style_box(_slab_box, slab)
	draw_style_box(_board_box, board)
	_draw_frame_front(board)
	var inner := board.grow(-FRAME_BORDER)
	for t in _belts:
		if not _belts[t]["turn"]:
			_draw_belt(t, inner)
	var chips := chip_tiles()
	for i in chips.size():
		_draw_turntable(chips[i], inner, i)
	var gate := MapArt.texture("spawn_gate")
	for t in _spawns:
		if gate:
			draw_texture_rect(gate, _tile_rect(t).grow(-8.0), false)
		else:
			draw_rect(_tile_rect(t).grow(-8.0), ViewPalette.SPAWN)
	for z in _zone_rects.size():
		_draw_zone(z)
	for rail in lip_rails():
		draw_rect(rail, BELT_RAIL)
		draw_rect(Rect2(rail.position.x, rail.end.y - 2.0, rail.size.x, 2.0), BELT_RAIL_DARK)
	if range_tile >= 0:
		_draw_range()
	if selected_tile >= 0:
		var r := _tile_rect(selected_tile).grow(-4.0)
		draw_rect(r.grow(4.0), Color(0, 0, 0, 0.5), false, 2.0)
		draw_rect(r, ViewPalette.SELECT, false, 6.0)


## 판 뒤 자리: MAP_AREA를 긴 화면에서 판이 길어진 만큼 아래로 늘린 것 (203 §12)
func ground_rect() -> Rect2:
	var a := ViewTransform.MAP_AREA
	return Rect2(a.position, a.size + Vector2(0, vt.grow()))


## 판 뒤: 반짝 팹 안쪽 벽 그림 (169 §4), 없으면 체크. 긴 화면이면 그림을 세로로 늘인다 (그림 대부분은 판·벨트가 덮는다, 203 §12)
func _draw_ground() -> void:
	var area := ground_rect()
	if _backdrop:
		var sz := _backdrop.get_size() * BACKDROP_SCALE
		draw_texture_rect(_backdrop, Rect2(area.position, Vector2(sz.x, sz.y + vt.grow())), false, BACKDROP_TINT)
		return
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


## 구역 섬: 앞면(아래 테두리)·그림자·바탕(이음매 line 색) → 칸마다 클린룸 바닥판(윗면 색으로 곱함, 169 §2) → 활성 테두리
func _draw_zone(z: int) -> void:
	var r: Rect2 = _zone_rects[z]
	var c := zone_colors(z)
	_zone_box.bg_color = c["line"] if _floor_plate else c["top"]
	_zone_box.border_color = c["side"]
	draw_style_box(_zone_box, Rect2(r.position, r.size + Vector2(0, ZONE_SIDE)))
	if _floor_plate:
		for t in map.zone_tiles[z]:
			draw_texture_rect(_floor_plate, _tile_rect(t), false, c["top"])
	else:
		# 바닥판 그림이 없을 때: 칸 경계선만 (그림 없이도 칸이 읽힌다)
		for t in map.zone_tiles[z]:
			draw_rect(_tile_rect(t), c["line"], false, 2.0)
	if z == active_zone:
		draw_style_box(_active_box, r)


## 구역 섬 앞면(ZONE_SIDE)이 바로 아래 가로 벨트의 위 틀을 덮으므로, 앞면 바로 밑에 틀 선을 다시 긋는 자리 (벨트 칸마다)
func lip_rails() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var inner := vt.map_rect().grow(-FRAME_BORDER)
	for r: Rect2 in _zone_rects:
		var lip := Rect2(r.position.x, r.end.y, r.size.x, ZONE_SIDE)
		for t in _belts:
			var b: Dictionary = _belts[t]
			if b["turn"] or absf(b["dir"].x) < 0.5:
				continue
			var tr := _tile_rect(t).intersection(inner)
			var hit := tr.intersection(lip)
			if hit.size.x > 0 and hit.size.y > 0:
				out.append(Rect2(hit.position.x, lip.end.y, hit.size.x, LIP_RAIL_W))
	return out


## 판 앞면: 윗부분 민트 줄 띠 (반짝 팹 벽의 민트 줄무늬, 167 §3-1 — 전 경고 줄무늬) + 칸 경계마다 볼트 (77 §4-1)
func _draw_frame_front(board: Rect2) -> void:
	var band := Rect2(board.position.x + 28.0, board.end.y, board.size.x - 56.0, HAZARD_H)
	draw_rect(band, HAZARD_B)
	draw_rect(Rect2(band.position, Vector2(band.size.x, HAZARD_H - MINT_LINE)), HAZARD_A)
	var y := board.end.y + HAZARD_H + (ViewTransform.SLAB - HAZARD_H) / 2.0
	for k in range(1, map.cols):
		var c := Vector2(board.position.x + ViewTransform.TILE_W * k, y)
		draw_circle(c + Vector2(0, 1), 5.0, FRAME_SIDE.darkened(0.25))
		draw_circle(c, 5.0, BOLT)


## 곧은 벨트 칸 (169 §3): 벨트 면 → 흐르는 판 이음 → 흐름과 나란한 두 변에 강철 틀·놋쇠 롤러 → 흐르는 V자
func _draw_belt(t: int, inner: Rect2) -> void:
	var d: Vector2 = _belts[t]["dir"]
	var tr := _tile_rect(t)
	var r := tr.intersection(inner)
	# 판 바탕이 이미 BELT_TOP이라 공유 칸만 따로 칠한다 (169 §3 움직임·그리기)
	if _path_count.get(t, 0) > 1:
		draw_rect(r, BELT_SHARED)
	var horiz := absf(d.x) > 0.5
	var along := tr.size.x if horiz else tr.size.y
	var across := tr.size.y if horiz else tr.size.x
	var side := Vector2(0, 1) if horiz else Vector2(1, 0)
	var lane := belt_lane(t)
	for p in slat_positions(t):
		if horiz:
			draw_rect(Rect2(p, lane.position.y, SLAT_W, lane.size.y).intersection(lane), BELT_SLAT)
			draw_rect(Rect2(p + SLAT_W, lane.position.y, SLAT_W, lane.size.y).intersection(lane), BELT_SLAT_HI)
		else:
			draw_rect(Rect2(lane.position.x, p, lane.size.x, SLAT_W).intersection(lane), BELT_SLAT)
			draw_rect(Rect2(lane.position.x, p + SLAT_W, lane.size.x, SLAT_W).intersection(lane), BELT_SLAT_HI)
	var rails: Array[Rect2] = []
	if horiz:
		rails = [Rect2(r.position.x, r.position.y, r.size.x, RAIL_W), Rect2(r.position.x, r.end.y - RAIL_W, r.size.x, RAIL_W)]
	else:
		rails = [Rect2(r.position.x, r.position.y, RAIL_W, r.size.y), Rect2(r.end.x - RAIL_W, r.position.y, RAIL_W, r.size.y)]
	for rail in rails:
		draw_rect(rail, BELT_RAIL)
	# 틀 안쪽 선 2px (벨트 쪽)
	if horiz:
		draw_rect(Rect2(r.position.x, r.position.y + RAIL_W - 2, r.size.x, 2), BELT_RAIL_DARK)
		draw_rect(Rect2(r.position.x, r.end.y - RAIL_W, r.size.x, 2), BELT_RAIL_DARK)
	else:
		draw_rect(Rect2(r.position.x + RAIL_W - 2, r.position.y, 2, r.size.y), BELT_RAIL_DARK)
		draw_rect(Rect2(r.end.x - RAIL_W, r.position.y, 2, r.size.y), BELT_RAIL_DARK)
	# 틀 위 놋쇠 롤러 (화면 좌표 32px마다, 제자리)
	for rail in rails:
		var a0 := rail.position.x if horiz else rail.position.y
		var a1 := rail.end.x if horiz else rail.end.y
		# 칸 경계에 걸친 롤러도 양쪽 칸에서 잘라 그려 한 개로 보이게 한다
		var k := ceilf((a0 - ROLLER_GAP / 2.0 - ROLLER / 2.0) / ROLLER_GAP)
		while k * ROLLER_GAP + ROLLER_GAP / 2.0 - ROLLER / 2.0 < a1:
			var m := k * ROLLER_GAP + ROLLER_GAP / 2.0
			k += 1
			if m + ROLLER / 2.0 <= a0:
				continue
			var full := Rect2(m - ROLLER / 2.0, rail.get_center().y - ROLLER / 2.0, ROLLER, ROLLER) if horiz \
				else Rect2(rail.get_center().x - ROLLER / 2.0, m - ROLLER / 2.0, ROLLER, ROLLER)
			var rr := full.intersection(rail)
			if rr.size.x > 0 and rr.size.y > 0:
				draw_rect(rr, BELT_ROLLER)
				var hi := Rect2(full.position, Vector2(full.size.x, 2)).intersection(rail)
				if hi.size.x > 0 and hi.size.y > 0:
					draw_rect(hi, BELT_ROLLER_HI)
	var half_w := (across - 2.0 * RAIL_W) * 0.3
	for tip in _chevron_tips(t):
		var depth := along / 2.0 * 0.4
		var pts := PackedVector2Array([tip - d * depth + side * half_w, tip, tip - d * depth - side * half_w])
		draw_polyline(pts, BELT_MARK, 10.0)


## 벨트 칸의 판이 흐르는 자리 (판 안쪽 테두리로 자른 칸에서 흐름과 나란한 두 변의 강철 틀 폭을 뺀 것, 169 §3)
func belt_lane(t: int) -> Rect2:
	var d: Vector2 = _belts[t]["dir"]
	var r := _tile_rect(t).intersection(vt.map_rect().grow(-FRAME_BORDER))
	if absf(d.x) > 0.5:
		return r.grow_individual(0, -RAIL_W, 0, -RAIL_W)
	return r.grow_individual(-RAIL_W, 0, -RAIL_W, 0)


## 벨트 판 이음 자리 (흐름 축 화면 좌표, 169 §3): 좌표 ≡ belt_phase × 흐름 부호 (mod SLAT_GAP) → 칸 경계에서 끊기지 않고 흐른다.
## 이음(SLAT_W)과 그 뒤 밝은 선(SLAT_W)이 벨트 칸에 걸치는 것만.
func slat_positions(t: int) -> PackedFloat32Array:
	var d: Vector2 = _belts[t]["dir"]
	var horiz := absf(d.x) > 0.5
	var r := _tile_rect(t).intersection(vt.map_rect().grow(-FRAME_BORDER))
	var a0 := r.position.x if horiz else r.position.y
	var a1 := r.end.x if horiz else r.end.y
	var shift := fposmod(belt_phase * signf(d.x if horiz else d.y), SLAT_GAP)
	var out := PackedFloat32Array()
	var p := floorf((a0 - 2.0 * SLAT_W - shift) / SLAT_GAP) * SLAT_GAP + shift
	while p < a1:
		if p + 2.0 * SLAT_W > a0:
			out.append(p)
		p += SLAT_GAP
	return out


## V자 꼭짓점: 간격 = 칸 길이의 반, 셋째는 칸 끝을 넘어 다음 칸으로 (다음 칸이 회전판·스폰 문이면 그 아래로 미끄러져 들어감, 7v 리뷰 I-2).
## 다음 칸이 곧은 벨트면 그 칸의 첫 V자와 같은 자리라 겹쳐 그려진다.
func _chevron_tips(t: int) -> PackedVector2Array:
	var d: Vector2 = _belts[t]["dir"]
	var tr := _tile_rect(t)
	var along := tr.size.x if absf(d.x) > 0.5 else tr.size.y
	var gap := along / 2.0
	var frac := fmod(belt_phase, gap) / gap
	var start := tr.get_center() - d * along / 2.0
	var out := PackedVector2Array()
	for k in 3:
		out.append(start + d * (k + frac) * gap)
	return out


## 회전판 틀 = 칸 윗면 ∩ 판 안쪽 (이웃 곧은 벨트와 같은 사각형, 169 §1)
func turntable_rect(t: int) -> Rect2:
	return _tile_rect(t).intersection(vt.map_rect().grow(-FRAME_BORDER))


## 회전판 틀 귀퉁이 반지름 [왼위, 오른위, 오른아래, 왼아래]: 판 안쪽 모서리와 겹치는 귀퉁이만 INNER_RADIUS
## (네모 틀이 판 윗테의 둥근 모서리 위로 튀어나오지 않게, 169 §1)
func turntable_corner_radii(t: int) -> Array[int]:
	var fr := turntable_rect(t)
	var inner := vt.map_rect().grow(-FRAME_BORDER)
	var corners := [fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)]
	var ic := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	var out: Array[int] = []
	for k in 4:
		out.append(INNER_RADIUS if (corners[k] as Vector2).is_equal_approx(ic[k]) else 0)
	return out


## 회전판 원판이 내접하는 사각형 = 틀을 레일 폭만큼 줄인 것 → 원 가장자리 = 양쪽 벨트 레일 안쪽 선 (169 §1)
func turntable_disk(t: int) -> Rect2:
	return turntable_rect(t).grow(-RAIL_W)


## 회전판 칸 (169 §1): 강철 틀(벨트 레일이 이어짐)·귀퉁이 놋쇠 볼트 → 벨트 폭에 맞춘 원판 + 가운데 빛나는 칩(빛·반짝이, 167 §3-2) + 도는 볼트 넷 (77 §4-2)
func _draw_turntable(t: int, _inner: Rect2, i: int) -> void:
	var fr := turntable_rect(t)
	var radii := turntable_corner_radii(t)
	_turn_box.corner_radius_top_left = radii[0]
	_turn_box.corner_radius_top_right = radii[1]
	_turn_box.corner_radius_bottom_right = radii[2]
	_turn_box.corner_radius_bottom_left = radii[3]
	draw_style_box(_turn_box, fr)
	for p in [fr.position, Vector2(fr.end.x, fr.position.y), Vector2(fr.position.x, fr.end.y), fr.end]:
		var q: Vector2 = p + (fr.get_center() - p).sign() * (RAIL_W / 2.0 + 4.0)
		var b := Rect2(q - Vector2(ROLLER, ROLLER) / 2.0, Vector2(ROLLER, ROLLER))
		draw_rect(b, BELT_ROLLER)
		draw_rect(Rect2(b.position, Vector2(ROLLER, 2)), BELT_ROLLER_HI)
	var disk := turntable_disk(t)
	var c := disk.get_center()
	var rad := disk.size / 2.0
	var pts := PackedVector2Array()
	for k in 32:
		var a := TAU * k / 32.0
		pts.append(c + Vector2(cos(a) * rad.x, sin(a) * rad.y))
	draw_colored_polygon(pts, TURN_TOP)
	pts.append(pts[0])
	draw_polyline(pts, TURN_RIM, 4.0)
	_draw_chip(c, i, rad)
	var spin: int = _belts[t]["spin"]
	var base := spin * TAU * TURNS_PER_CYCLE * belt_phase / BELT_CYCLE
	for k in 4:
		var a := base + k * PI / 2.0
		var p := c + Vector2(cos(a) * rad.x * BOLT_ORBIT, sin(a) * rad.y * BOLT_ORBIT)
		draw_circle(p, 6.0, TURN_RIM)
		draw_circle(p, 5.0, BOLT)
	_draw_sparkle(c, i, rad)


## 빛나는 칩을 두는 칸 = 회전판 칸 (칸 번호 순, 순서가 빛·반짝이 어긋남 번호 i)
func chip_tiles() -> Array[int]:
	var out: Array[int] = []
	for t in _belts:
		if _belts[t]["turn"]:
			out.append(t)
	out.sort()
	return out


## 칩 빛 불투명도 (0.2 ~ 0.65, 회전판 i마다 0.37초 어긋남, 167 §3-2)
static func chip_glow(i: int, t: float) -> float:
	return 0.2 + 0.45 * (0.5 + 0.5 * sin(TAU * (t + i * 0.37) / CHIP_GLOW_PERIOD))


## 반짝이 불투명도: 주기 2.4초 앞 0.5초만 sin 모양으로 켜짐 (회전판 i마다 0.53초 어긋남)
static func sparkle_alpha(i: int, t: float) -> float:
	var p := fposmod(t + i * SPARKLE_STEP, SPARKLE_PERIOD)
	return sin(PI * p / SPARKLE_TIME) if p < SPARKLE_TIME else 0.0


## 칩 아래 옅은 빛 타원(원판 반지름 × CHIP_GLOW_RATIO) + 작은 칩 그림 (그림이 없으면 빛도 없음, 169 §1)
func _draw_chip(c: Vector2, i: int, rad: Vector2) -> void:
	var chip := MapArt.texture("turn_chip")
	if chip == null:
		return
	var glow := CHIP_GLOW
	glow.a = chip_glow(i, wall_time)
	var r := rad * CHIP_GLOW_RATIO
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, glow)
	var s := chip.get_size() * CHIP_SCALE
	draw_texture_rect(chip, Rect2((c - s / 2.0).round(), s), false)


func _draw_sparkle(c: Vector2, i: int, rad: Vector2) -> void:
	var a := sparkle_alpha(i, wall_time)
	var tex := _sparkle
	if a <= 0.0 or tex == null:
		return
	var s := tex.get_size() * FactoryDeco.PIXEL
	draw_texture_rect(tex, Rect2((c + rad * SPARKLE_AT - s / 2.0).round(), s), false, Color(1, 1, 1, a))
