class_name MapArt
extends RefCounted
## 맵 타일 텍스처와 경로 흐름 방향 (구현사항 31 §4).

const ROOT := "res://assets/sprites/map/"
const TILES := ["tile_path", "tile_shared", "tile_floor", "spawn_gate"]

static var _cache := {}


## 없으면 null (단색으로 대신 그린다).
static func texture(name: String) -> Texture2D:
	if not _cache.has(name):
		var path := "%s%s.png" % [ROOT, name]
		_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return _cache[name]


## 경로 칸 → 다음 칸 방향 (Vector2i, 맵 좌표). 루프끼리 방향이 다른 칸(8자가 갈라지는 곳)은 뺀다.
static func flow_dirs(map: MapModel) -> Dictionary:
	var out := {}
	var split := {}
	for path in map.loop_paths:
		for i in path.size():
			var a: Vector2i = path[i]
			var b: Vector2i = path[(i + 1) % path.size()]
			var t := map.tile_index(a.x, a.y)
			if out.has(t) and out[t] != b - a:
				split[t] = true
			out[t] = b - a
	for t in split:
		out.erase(t)
	return out
