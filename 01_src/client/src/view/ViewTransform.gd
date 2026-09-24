class_name ViewTransform
extends RefCounted
## Sim 좌표 ↔ 화면 좌표 (구현사항 33 §2). 3/4 쿼터뷰: 칸 윗면 128×108, 보드는 y 240부터.
## flip이면 위아래를 뒤집는다: 로컬 플레이어의 구역이 항상 아래에 보인다.

const TILE_W := 128.0
const TILE_H := 108.0
const ORIGIN_X := 28.0
const BOARD_TOP := 240.0
## 보드 앞면(두께) 높이
const SLAB := 32.0
## 유닛 발밑 = 칸 중심에서 아래로
const UNIT_FOOT := 32.0
## HUD 아래 ~ 보관함 위 (바깥 바닥·소품 영역)
const MAP_AREA := Rect2(0, 130, 1080, 1215)

var map: MapModel
var flip: bool


func _init(p_map: MapModel, p_flip: bool) -> void:
	map = p_map
	flip = p_flip


## 플레이어 0(위 구역)이면 반전한다.
static func for_player(p_map: MapModel, local_player: int) -> ViewTransform:
	return ViewTransform.new(p_map, local_player == 0)


func sim_to_screen(p: Vector2i) -> Vector2:
	var y := p.y
	if flip:
		y = map.rows * SimConst.TILE - y
	return Vector2(ORIGIN_X + p.x * TILE_W / SimConst.TILE, BOARD_TOP + y * TILE_H / SimConst.TILE)


## 칸 윗면 중심 (적이 걷는 바닥점과 같은 식)
func tile_center_px(tile: int) -> Vector2:
	return sim_to_screen(map.tile_center(tile))


func unit_foot_px(tile: int) -> Vector2:
	return tile_center_px(tile) + Vector2(0, UNIT_FOOT)


## 보드 윗면
func map_rect() -> Rect2:
	return Rect2(ORIGIN_X, BOARD_TOP, map.cols * TILE_W, map.rows * TILE_H)


## 윗면 밖(여백·앞면 포함)이면 -1.
func screen_to_tile(pt: Vector2) -> int:
	if not map_rect().has_point(pt):
		return -1
	var col := int(floor((pt.x - ORIGIN_X) / TILE_W))
	var row := int(floor((pt.y - BOARD_TOP) / TILE_H))
	if col < 0 or col >= map.cols or row < 0 or row >= map.rows:
		return -1
	if flip:
		row = map.rows - 1 - row
	return map.tile_index(col, row)
