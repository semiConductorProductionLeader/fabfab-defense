class_name EnemyArt
extends RefCounted
## 적 걷기 시트 경로와 방향 규칙 (구현사항 31 §3). 시트 = 행 4개(남·동·북·서) × 프레임 열, 정사각형 프레임.

enum Dir { SOUTH, EAST, NORTH, WEST }

const ROOT := "res://assets/sprites/enemies/"
const DIRS := 4
## 시트 1px → 화면 px. 일반 적(48px 캔버스)은 모두 같은 픽셀 크기로 보인다
const PIXEL_SCALE := 3.0
## 64px 캔버스 보스는 더 크게 (구현사항 228 §3, 31 §3-2를 바꿈). 정수라 픽셀이 고르다
const BOSS_PIXEL_SCALE := 4.0
const BOSS_FRAME := 64
## 적 테두리 (228 §4): 크림 1텍셀 바깥 테두리 = 적 (유닛에는 없다)
const RIM_SHADER := "res://assets/shaders/sprite_rim.gdshader"
const RIM_COLOR := Color(1.0, 0.96, 0.86, 0.9)
## 이보다 짧은 화면 이동은 방향을 바꾸지 않는다 (px)
const MIN_MOVE := 0.5

static var _cache := {}
## 프레임 크기 → 테두리 머티리얼 (같은 크기 적끼리 나눠 쓴다)
static var _rim := {}
## 테스트가 가짜 시트를 넣는 자리
static var _override := {}


static func sheet_path(id: String) -> String:
	return "%senemy_%s_walk.png" % [ROOT, id]


## 없으면 null (도형으로 대신 그린다).
static func load_sheet(id: String) -> Texture2D:
	if _override.has(id):
		return _override[id]
	if not _cache.has(id):
		var path := sheet_path(id)
		_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return _cache[id]


static func set_override(id: String, tex: Texture2D) -> void:
	_override[id] = tex


static func clear_overrides() -> void:
	_override.clear()


static func frame_size(tex: Texture2D) -> int:
	return tex.get_height() / DIRS


static func frame_count(tex: Texture2D) -> int:
	return maxi(1, tex.get_width() / maxi(1, frame_size(tex)))


## 화면 좌표 이동량으로 방향을 정한다. 가로·세로가 같으면 가로.
static func facing(delta: Vector2, prev: int) -> int:
	if delta.length() < MIN_MOVE:
		return prev
	if absf(delta.x) >= absf(delta.y):
		return Dir.EAST if delta.x > 0 else Dir.WEST
	return Dir.SOUTH if delta.y > 0 else Dir.NORTH


## 시트 1px → 화면 px (228 §3): 64px 이상 캔버스 보스만 BOSS_PIXEL_SCALE, 미니 분열체(48px)는 일반
static func pixel_scale(is_boss: bool, frame: int) -> float:
	return BOSS_PIXEL_SCALE if is_boss and frame >= BOSS_FRAME else PIXEL_SCALE


## 프레임 크기별 테두리 머티리얼 (228 §4)
static func rim_material(frame: int) -> ShaderMaterial:
	if not _rim.has(frame):
		var m := ShaderMaterial.new()
		m.shader = load(RIM_SHADER)
		m.set_shader_parameter("rim_color", RIM_COLOR)
		m.set_shader_parameter("frame_px", float(frame))
		_rim[frame] = m
	return _rim[frame]
