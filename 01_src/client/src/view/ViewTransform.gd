class_name ViewTransform
extends RefCounted
## Sim 좌표 ↔ 화면 좌표 (구현사항 09 §4). 1타일 = 135px, 맵은 y 130부터.
## flip이면 위아래를 뒤집는다: 로컬 플레이어의 구역이 항상 아래에 보인다.

const TILE_PX := 135.0
const MAP_TOP := 130.0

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
	return Vector2(p.x * TILE_PX / SimConst.TILE, MAP_TOP + y * TILE_PX / SimConst.TILE)


func tile_center_px(tile: int) -> Vector2:
	return sim_to_screen(map.tile_center(tile))


func map_rect() -> Rect2:
	return Rect2(0, MAP_TOP, map.cols * TILE_PX, map.rows * TILE_PX)


## 맵 밖이면 -1.
func screen_to_tile(pt: Vector2) -> int:
	if not map_rect().has_point(pt):
		return -1
	var col := int(floor(pt.x / TILE_PX))
	var row := int(floor((pt.y - MAP_TOP) / TILE_PX))
	if col < 0 or col >= map.cols or row < 0 or row >= map.rows:
		return -1
	if flip:
		row = map.rows - 1 - row
	return map.tile_index(col, row)
