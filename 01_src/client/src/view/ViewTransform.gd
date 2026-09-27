class_name ViewTransform
extends RefCounted
## Sim 좌표 ↔ 화면 좌표 (구현사항 33 §2). 3/4 쿼터뷰: 칸 윗면 128×108, 보드는 y 240부터.
## flip이면 위아래를 뒤집는다: 로컬 플레이어의 구역이 항상 아래에 보인다.

const TILE_W := 128.0
const TILE_H := 108.0
## 긴 화면에서 칸 높이 상한 (윗면이 정사각을 넘으면 쿼터뷰가 무너진다, 203 §12)
const TILE_H_MAX := 128.0
const ORIGIN_X := 28.0
const BOARD_TOP := 240.0
## 기준 행 수 (8자 맵). 행이 적은 판은 모자란 높이의 반만큼 아래에서 시작해 판 가운데 자리가 같다 (구현사항 75 §4).
const REF_ROWS := 9
## 보드 앞면(두께) 높이
const SLAB := 32.0
## 유닛 발밑 = 칸 중심에서 아래로
const UNIT_FOOT := 32.0
## HUD 아래 ~ 보관함 위 (바깥 바닥·소품 영역)
const MAP_AREA := Rect2(0, 130, 1080, 1215)

var map: MapModel
var flip: bool
## 보드 윗면 맨 위 y
var board_top: float
## 칸 윗면 높이 (기본 TILE_H, 긴 화면이면 더 큼)
var tile_h := TILE_H


func _init(p_map: MapModel, p_flip: bool, p_tile_h: float = TILE_H) -> void:
	map = p_map
	flip = p_flip
	set_tile_h(p_tile_h)


## 1920보다 남는 높이 → 칸 높이 (기준 행 수로 나눠 정수 px, TILE_H ~ TILE_H_MAX)
static func tile_h_for(extra: float) -> float:
	return clampf(TILE_H + floorf(maxf(0.0, extra) / REF_ROWS), TILE_H, TILE_H_MAX)


## 칸 높이 h일 때 판 자리(기준 행 수)가 1920 화면보다 길어지는 높이. 판 아래 칸들이 이만큼 내려간다
static func grow_for(h: float) -> float:
	return REF_ROWS * (h - TILE_H)


func set_tile_h(h: float) -> void:
	tile_h = h
	board_top = BOARD_TOP + (REF_ROWS - map.rows) * tile_h / 2.0


func grow() -> float:
	return grow_for(tile_h)


## 플레이어 0(위 구역)이면 반전한다. 구역이 하나인 맵(혼자 하기)은 뒤집지 않는다.
static func for_player(p_map: MapModel, local_player: int) -> ViewTransform:
	return ViewTransform.new(p_map, local_player == 0 and p_map.zone_tiles.size() > 1)


func sim_to_screen(p: Vector2i) -> Vector2:
	var y := p.y
	if flip:
		y = map.rows * SimConst.TILE - y
	return Vector2(ORIGIN_X + p.x * TILE_W / SimConst.TILE, board_top + y * tile_h / SimConst.TILE)


## 칸 윗면 중심 (적이 걷는 바닥점과 같은 식)
func tile_center_px(tile: int) -> Vector2:
	return sim_to_screen(map.tile_center(tile))


func unit_foot_px(tile: int) -> Vector2:
	return tile_center_px(tile) + Vector2(0, UNIT_FOOT * tile_h / TILE_H)


## 보드 윗면
func map_rect() -> Rect2:
	return Rect2(ORIGIN_X, board_top, map.cols * TILE_W, map.rows * tile_h)


## 윗면 밖(여백·앞면 포함)이면 -1.
func screen_to_tile(pt: Vector2) -> int:
	if not map_rect().has_point(pt):
		return -1
	var col := int(floor((pt.x - ORIGIN_X) / TILE_W))
	var row := int(floor((pt.y - board_top) / tile_h))
	if col < 0 or col >= map.cols or row < 0 or row >= map.rows:
		return -1
	if flip:
		row = map.rows - 1 - row
	return map.tile_index(col, row)
