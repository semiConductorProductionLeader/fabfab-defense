class_name MapModel
extends RefCounted
## 8자 맵 (map_fig8.json). 좌표 단위: 1타일 = SimConst.TILE.
## 타일 번호 = row * cols + col.

var cols: int
var rows: int
## loop_id → Array[Vector2i] 경로 칸 (col, row) 순서
var loop_paths: Array = []
var loop_owner: Array[int] = []
var loop_spawn_index: Array[int] = []
## loop_id → 한 바퀴 길이 (칸 수 × TILE)
var loop_length: Array[int] = []
## owner → Array[int] 배치 칸 타일 번호 (오름차순)
var zone_tiles: Array = []
## 타일 번호 → owner. 배치 칸만 들어 있다.
var tile_owner: Dictionary = {}


static func from_dict(d: Dictionary) -> MapModel:
	var m := MapModel.new()
	m.cols = d["cols"]
	m.rows = d["rows"]
	for loop in d["loops"]:
		var path: Array[Vector2i] = []
		for cr in loop["path"]:
			path.append(Vector2i(cr[0], cr[1]))
		m.loop_paths.append(path)
		m.loop_owner.append(loop["owner"])
		m.loop_spawn_index.append(loop["spawn_index"])
		m.loop_length.append(path.size() * SimConst.TILE)
	for zone in d["zones"]:
		var tiles: Array[int] = []
		for cr in zone["tiles"]:
			var t := m.tile_index(cr[0], cr[1])
			tiles.append(t)
			m.tile_owner[t] = zone["owner"]
		tiles.sort()
		m.zone_tiles.append(tiles)
	return m


func tile_index(col: int, row: int) -> int:
	return row * cols + col


func tile_center(tile: int) -> Vector2i:
	var half := SimConst.TILE / 2
	return Vector2i((tile % cols) * SimConst.TILE + half, (tile / cols) * SimConst.TILE + half)


## 적의 진행 거리 → 좌표. progress 0 = 스폰 칸 중심. 칸 사이는 직선 보간.
func enemy_pos(loop_id: int, progress: int) -> Vector2i:
	var path: Array = loop_paths[loop_id]
	var p := posmod(progress + loop_spawn_index[loop_id] * SimConst.TILE, loop_length[loop_id])
	var seg := p / SimConst.TILE
	var t := p % SimConst.TILE
	var a: Vector2i = path[seg]
	var b: Vector2i = path[(seg + 1) % path.size()]
	var half := SimConst.TILE / 2
	return Vector2i(
		a.x * SimConst.TILE + half + (b.x - a.x) * t,
		a.y * SimConst.TILE + half + (b.y - a.y) * t)


static func dist2(a: Vector2i, b: Vector2i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy
