class_name MapView
extends Node2D
## 맵 쿼터뷰, 밝은 공장 보드 (구현사항 33 §4, 43 §4, 77). 바깥 바닥 → 위 공장 벽 띠 → 강철 판 틀(경고 줄무늬·볼트)
## → 컨베이어 벨트(흐르는 V자)·회전판 → 스폰 문 → 구역 금속판(리벳·안전선) → 선택 칸. (아래 컨베이어는 MatchScreen.belt)
## 타일 그림 대신 넓은 단색 면 + 적은 수의 굵은 모양으로 그린다 (깔끔하게, 33 판단).

## 사거리 타원 점 수 (구현사항 123 §3)
const RANGE_POINTS := 48
## 판 밖 바닥: 반짝 팹 연분홍 벽을 옅게 (167 §3-1, 전 민트 체크)
const GROUND := Color("fbeede")
const GROUND_ALT := Color("f6e2cb")
## 벨트 면 / 공유 경로 벨트 면 / V자 무늬 / 레일 (77 §2)
## 벨트 면은 반짝 팹 회색 받침판 쪽으로 (167 §3-1)
const BELT_TOP := Color("b3b7bc")
const BELT_SHARED := Color("a7abb1")
const BELT_MARK := Color("dfe6eb")
const BELT_RAIL := Color("6cc6ae")
const BELT_RAIL_DARK := Color("3f8f7e")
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
const SPARKLE_PERIOD := 2.4
const SPARKLE_TIME := 0.5
const SPARKLE_STEP := 0.53
const SPARKLE_OFFSET := Vector2(26, -30)
const BOLT_ORBIT := 0.78
## 구역 안전선
const SAFETY := Color(0.965, 0.788, 0.271, 0.85)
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
## 판 바깥 둘레 선 두께 (사방, 앞면 아래 포함)
const FRAME_RIM_W := 4.0
const GROUND_TILE := 128.0
## 벨트 레일 폭, 앞면 경고 줄무늬 높이·한 쌍 폭, 리벳·안전선 안쪽 거리
const RAIL_W := 10.0
const HAZARD_H := 14.0
## 민트 띠 아랫선 두께
const MINT_LINE := 4.0
const RIVET_INSET := 14.0
const SAFETY_INSET := 10.0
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
var _board_box: StyleBoxFlat
## 받침 바깥 짙은 코랄 둘레 (167 §3-1)
var _rim_box: StyleBoxFlat
var _zone_box := StyleBoxFlat.new()
var _active_box: StyleBoxFlat


func _init() -> void:
	_faces = WallFaces.load_art()
	_sparkle = FactoryDeco.texture("sparkle")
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
	return Vector2(range_sim * ViewTransform.TILE_W / float(SimConst.TILE), range_sim * ViewTransform.TILE_H / float(SimConst.TILE))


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
	var s := Vector2(ViewTransform.TILE_W, ViewTransform.TILE_H)
	return Rect2(c - s / 2, s)


## 벽 조각 왼쪽 x들 (정수 px, 한 바퀴 간격). 벽 자리 폭을 모두 덮는다.
func wall_xs() -> Array[float]:
	var xs: Array[float] = []
	var x := roundf(wall_offset) - MapArt.WALL_PERIOD
	while x < MapArt.WALL_RECT.end.x:
		xs.append(x)
		x += MapArt.WALL_PERIOD
	return xs


## 벽 얼굴 그리기 목록 [{rect: 화면, src: 시트 칸}] — 벽 조각마다 얼굴 전부
func wall_face_draws() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _faces.is_empty():
		return out
	var cell: Vector2 = _faces["cell"]
	var faces: Array = _faces["faces"]
	var scale := MapArt.WALL_RECT.size.y / MapArt.WALL_TEX_H
	for x in wall_xs():
		for i in faces.size():
			var at: Vector2 = Vector2(x, MapArt.WALL_RECT.position.y) + (faces[i] as Vector2) * scale
			out.append({"rect": Rect2(at, cell * scale),
				"src": Rect2(Vector2(i * cell.x, WallFaces.expr_at(i, wall_time) * cell.y), cell)})
	return out


func _draw_wall() -> void:
	var wall := MapArt.bg_texture(MapArt.WALL)
	if wall == null:
		return
	var r := MapArt.WALL_RECT
	for x in wall_xs():
		draw_texture_rect(wall, Rect2(x, r.position.y, MapArt.WALL_PERIOD, r.size.y), false)
	if _faces.is_empty():
		return
	var sheet: Texture2D = _faces["sheet"]
	for f in wall_face_draws():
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
	if range_tile >= 0:
		_draw_range()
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


## 구역 섬: 앞면(아래 테두리)·그림자·윗면 → 칸 사이 선 → 리벳·안전선 → 활성 테두리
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
	# 금속 바닥판: 칸 모서리 리벳 넷, 섬 가장자리 안쪽 노란 안전선 (77 §4-3)
	var rivet: Color = c["line"].darkened(0.3)
	for t in map.zone_tiles[z]:
		var tr := _tile_rect(t).grow(-RIVET_INSET)
		for p in [tr.position, Vector2(tr.end.x, tr.position.y), Vector2(tr.position.x, tr.end.y), tr.end]:
			draw_circle(p, 4.0, rivet)
	draw_rect(r.grow(-SAFETY_INSET), SAFETY, false, 4.0)
	if z == active_zone:
		draw_style_box(_active_box, r)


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


## 곧은 벨트 칸: 흐름과 나란한 두 변에 레일, 가운데에 흐르는 V자 (77 §4-2)
func _draw_belt(t: int, inner: Rect2) -> void:
	var d: Vector2 = _belts[t]["dir"]
	var tr := _tile_rect(t)
	var r := tr.intersection(inner)
	if _path_count.get(t, 0) > 1:
		draw_rect(r, BELT_SHARED)
	var horiz := absf(d.x) > 0.5
	var along := tr.size.x if horiz else tr.size.y
	var across := tr.size.y if horiz else tr.size.x
	var side := Vector2(0, 1) if horiz else Vector2(1, 0)
	if horiz:
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, RAIL_W), BELT_RAIL)
		draw_rect(Rect2(r.position.x, r.end.y - RAIL_W, r.size.x, RAIL_W), BELT_RAIL)
		draw_rect(Rect2(r.position.x, r.position.y + RAIL_W, r.size.x, 2), BELT_RAIL_DARK)
		draw_rect(Rect2(r.position.x, r.end.y - RAIL_W - 2, r.size.x, 2), BELT_RAIL_DARK)
	else:
		draw_rect(Rect2(r.position.x, r.position.y, RAIL_W, r.size.y), BELT_RAIL)
		draw_rect(Rect2(r.end.x - RAIL_W, r.position.y, RAIL_W, r.size.y), BELT_RAIL)
		draw_rect(Rect2(r.position.x + RAIL_W, r.position.y, 2, r.size.y), BELT_RAIL_DARK)
		draw_rect(Rect2(r.end.x - RAIL_W - 2, r.position.y, 2, r.size.y), BELT_RAIL_DARK)
	# 레일 위 롤러 눈금 (16px마다, 흐름과 수직)
	var tick := BELT_RAIL_DARK
	tick.a = 0.45
	if horiz:
		var x := r.position.x + 8.0
		while x < r.end.x:
			draw_rect(Rect2(x, r.position.y + 2, 2, RAIL_W - 4), tick)
			draw_rect(Rect2(x, r.end.y - RAIL_W + 2, 2, RAIL_W - 4), tick)
			x += 16.0
	else:
		var y := r.position.y + 8.0
		while y < r.end.y:
			draw_rect(Rect2(r.position.x + 2, y, RAIL_W - 4, 2), tick)
			draw_rect(Rect2(r.end.x - RAIL_W + 2, y, RAIL_W - 4, 2), tick)
			y += 16.0
	var half_w := (across - 2.0 * RAIL_W) * 0.3
	for tip in _chevron_tips(t):
		var depth := along / 2.0 * 0.4
		var pts := PackedVector2Array([tip - d * depth + side * half_w, tip, tip - d * depth - side * half_w])
		draw_polyline(pts, BELT_MARK, 10.0)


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


## 회전판 칸: 타원 판 + 가운데 빛나는 칩(빛·반짝이, 167 §3-2) + 도는 볼트 넷 (77 §4-2)
func _draw_turntable(t: int, inner: Rect2, i: int) -> void:
	var tr := _tile_rect(t)
	if _path_count.get(t, 0) > 1:
		draw_rect(tr.intersection(inner), BELT_SHARED)
	var c := tr.get_center()
	var rad := (tr.size - Vector2(24, 24)) / 2.0
	var pts := PackedVector2Array()
	for k in 32:
		var a := TAU * k / 32.0
		pts.append(c + Vector2(cos(a) * rad.x, sin(a) * rad.y))
	draw_colored_polygon(pts, TURN_TOP)
	pts.append(pts[0])
	draw_polyline(pts, TURN_RIM, 4.0)
	_draw_chip(c, i)
	var spin: int = _belts[t]["spin"]
	var base := spin * TAU * TURNS_PER_CYCLE * belt_phase / BELT_CYCLE
	for k in 4:
		var a := base + k * PI / 2.0
		var p := c + Vector2(cos(a) * rad.x * BOLT_ORBIT, sin(a) * rad.y * BOLT_ORBIT)
		draw_circle(p, 6.0, TURN_RIM)
		draw_circle(p, 5.0, BOLT)
	_draw_sparkle(c, i)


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


## 칩 아래 옅은 빛 타원 + 칩 그림 (그림이 없으면 빛도 없음)
func _draw_chip(c: Vector2, i: int) -> void:
	var chip := MapArt.texture("fab_chip")
	if chip == null:
		return
	var glow := CHIP_GLOW
	glow.a = chip_glow(i, wall_time)
	var r := Vector2(ViewTransform.TILE_W * 0.4, ViewTransform.TILE_H * 0.36)
	var pts := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, glow)
	var s := chip.get_size() * CHIP_SCALE
	draw_texture_rect(chip, Rect2((c - s / 2.0).round(), s), false)


func _draw_sparkle(c: Vector2, i: int) -> void:
	var a := sparkle_alpha(i, wall_time)
	var tex := _sparkle
	if a <= 0.0 or tex == null:
		return
	var s := tex.get_size() * FactoryDeco.PIXEL
	draw_texture_rect(tex, Rect2((c + SPARKLE_OFFSET - s / 2.0).round(), s), false, Color(1, 1, 1, a))
