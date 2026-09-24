class_name MapArt
extends RefCounted
## 맵 타일·소품 텍스처와 경로 흐름 방향 (구현사항 31 §4, 33 §4).

const ROOT := "res://assets/sprites/map/"
const TILES := ["q_path", "q_shared", "q_zone_mine", "q_zone_partner", "q_slab_side", "bg_floor", "spawn_gate"]
const PROP_ROOT := "res://assets/sprites/props/"
## 소품 1px → 화면 px
const PROP_SCALE := 3.0
## 보드 위·아래 여백의 소품 (화면 고정, 반전과 무관). foot = 아랫변 가운데 (33 §4-5)
const PROPS := [
	{"name": "prop_machine", "foot": Vector2(190, 236)},
	{"name": "prop_tanks", "foot": Vector2(540, 236)},
	{"name": "prop_rack", "foot": Vector2(890, 236)},
	{"name": "prop_crates", "foot": Vector2(170, 1340)},
	{"name": "prop_arm", "foot": Vector2(540, 1340)},
	{"name": "prop_pipes", "foot": Vector2(900, 1340)},
]

static var _cache := {}


## 없으면 null (단색으로 대신 그린다).
static func texture(name: String) -> Texture2D:
	return _load(ROOT, name)


## 없으면 null (그리지 않는다).
static func prop_texture(name: String) -> Texture2D:
	return _load(PROP_ROOT, name)


static func _load(root: String, name: String) -> Texture2D:
	var path := "%s%s.png" % [root, name]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


## 소품이 차지하는 화면 사각형 (텍스처가 없으면 크기 0)
static func prop_rect(p: Dictionary) -> Rect2:
	var tex := prop_texture(p["name"])
	var s := tex.get_size() * PROP_SCALE if tex else Vector2.ZERO
	return Rect2(p["foot"] - Vector2(s.x / 2, s.y), s)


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
