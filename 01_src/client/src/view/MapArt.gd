class_name MapArt
extends RefCounted
## 맵 타일·공장 띠 텍스처와 경로 흐름 방향 (구현사항 31 §4, 33 §4, 43 §4).

const ROOT := "res://assets/sprites/map/"
const TILES := ["spawn_gate"]
const BG_ROOT := "res://assets/sprites/bg/"
## 판 위 여백 = 공장 벽(로봇 얼굴 줄), 아래 여백도 같은 줄 (43 §4, 전 아래는 칩 컨베이어). 화면 고정 (반전과 무관)
## 벽은 끊김 없는 한 바퀴 그림을 오른쪽으로 흘린다 (79 §3), 아래 줄은 왼쪽으로
const WALL := "match_wall_loop"
## 위 여백 130~240 + 보드 윗면 아래로 10px (보드가 덮음)
const WALL_RECT := Rect2(0, 130, 1080, 120)
## 아래 로봇 줄 자리: 보드 앞면(1212~1244) 바로 아래 ~ 아래 받침(1345) 위
const BELT_RECT := Rect2(0, 1243, 1080, 102)
## 벽 한 바퀴 = 그림 폭 289 × 배율 3 (화면 px)
const WALL_PERIOD := 867.0
## 벽 흐름 속도 (화면 px/초, 아래 컨베이어보다 느리게 — 배경이라 눈을 빼앗지 않게)
const WALL_SPEED := 20.0
## 벽 그림 높이 (배율 = WALL_RECT 높이 / 이 값 = 3)
const WALL_TEX_H := 40.0
## 아래 줄은 벽 그림 위 6줄(파이프 끝)을 잘라 34줄 × 3 = BELT_RECT 높이
const BOTTOM_CROP := 6.0
## 아래 줄 표정 시각을 위 줄과 어긋나게 (초)
const BOTTOM_TIME_SHIFT := 2.7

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


## 경로 칸 → 벨트 모양 (구현사항 77 §3).
## {"kind": "straight", "dir"}: 들어오고 나가는 방향이 모두 같은 곧은 벨트.
## {"kind": "turn", "dir", "spin"}: 꺾임·합침·갈라짐 = 회전판. 갈라지는 칸의 dir은 (0, 0).
## spin: 첫 루프의 들어옴 × 나감 외적 (맵 좌표, y 아래 → +1 = 뒤집지 않은 화면에서 시계).
static func belt_tiles(map: MapModel) -> Dictionary:
	var ins := {}
	var outs := {}
	var first := {}
	for path in map.loop_paths:
		for i in path.size():
			var prev: Vector2i = path[(i - 1 + path.size()) % path.size()]
			var a: Vector2i = path[i]
			var b: Vector2i = path[(i + 1) % path.size()]
			var t := map.tile_index(a.x, a.y)
			if not ins.has(t):
				ins[t] = {}
				outs[t] = {}
				first[t] = [a - prev, b - a]
			ins[t][a - prev] = true
			outs[t][b - a] = true
	var out := {}
	for t in ins:
		var o: Array = outs[t].keys()
		var dir: Vector2i = o[0] if o.size() == 1 else Vector2i.ZERO
		if o.size() == 1 and ins[t].size() == 1 and ins[t].has(dir):
			out[t] = {"kind": "straight", "dir": dir}
		else:
			var d_in: Vector2i = first[t][0]
			var d_out: Vector2i = first[t][1]
			out[t] = {"kind": "turn", "dir": dir, "spin": signi(d_in.x * d_out.y - d_in.y * d_out.x)}
	return out
