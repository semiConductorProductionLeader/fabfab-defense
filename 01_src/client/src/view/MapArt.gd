class_name MapArt
extends RefCounted
## 맵 타일·공장 띠 텍스처와 경로 흐름 방향 (구현사항 31 §4, 33 §4, 43 §4).

const ROOT := "res://assets/sprites/map/"
const TILES := ["spawn_gate"]
const BG_ROOT := "res://assets/sprites/bg/"
## 판 위 여백 = 공장 벽, 아래 여백 = 컨베이어 (43 §4). 화면 고정 (반전과 무관)
const WALL := "match_wall"
const BELT := "match_belt"
## 위 여백 130~240 + 보드 윗면 아래로 10px (보드가 덮음)
const WALL_RECT := Rect2(0, 130, 1080, 120)
## 보드 앞면(1212~1244) 바로 아래 ~ 아래 받침(1345) 위
const BELT_RECT := Rect2(0, 1243, 1080, 102)
## 컨베이어 반복 주기 = 벨트 그림 폭 38 × 배율 3 (화면 px)
const BELT_PERIOD := 114.0
## 컨베이어 흐름 속도 (화면 px/초, 판 배속과 무관한 연출)
const BELT_SPEED := 60.0

static var _cache := {}


## 없으면 null (단색으로 대신 그린다).
static func texture(name: String) -> Texture2D:
	return _load(ROOT, name)


## 공장 배경 띠 텍스처. 없으면 null (그리지 않는다).
static func bg_texture(name: String) -> Texture2D:
	return _load(BG_ROOT, name)


static func _load(root: String, name: String) -> Texture2D:
	var path := "%s%s.png" % [root, name]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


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
