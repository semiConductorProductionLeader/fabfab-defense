class_name HeroMotion
extends Control
## 전투 대기 화면 무대 공장 움직임 (구현사항 71 §3): 파란 로봇 뜀, 눈 깜빡임 셋, 지붕 칩 빛, 반짝이,
## 굴뚝 연기 (197: 스프라이트 시트 프레임 애니메이션 — 크기·불투명도는 바꾸지 않고 칸만 바꾼다).
## `hero`(TextureRect)의 자식. 조각 좌표는 무대 그림 픽셀, 배율 k. 시간만으로 정해진다 (advance).

const ROOT := "res://assets/sprites/bg/battle_hero/"
const HOP_PERIOD := 1.8
const HOP_DUTY := 0.3
const HOP_HEIGHT := 4.0
const BLINK_PERIOD := 4.0
const BLINK_TIME := 0.16
## 깜빡이는 때: 공장, 파란 로봇, 회색 로봇 (초)
const BLINK_AT := [0.0, 1.3, 2.6]
const GLOW_PERIOD := 2.0
const GLOW_MIN := 0.15
const GLOW_RANGE := 0.45

var time := 0.0
var k := 4.0
var robot: TextureRect
var face_blink: TextureRect
var grey_blink: TextureRect
var glow: TextureRect
var sparkles: Array[TextureRect] = []
## 굴뚝 연기 (197): 시트 smoke.png의 한 칸을 보이는 AtlasTexture. 시트·설정이 없으면 null
var smoke: TextureRect
var smoke_frame := 0
var _smoke_frames := 1
var _smoke_fps := 8.0
var _robot_open: Texture2D
var _robot_closed: Texture2D
var _cfg: Dictionary
var _sparkle_at: Array[Vector2] = []


## 조각이 모두 있으면 hero 바탕을 로봇 없는 그림으로 바꾸고 붙인다. 하나라도 없으면 null (원본 그대로, 31 §7)
static func attach(hero: TextureRect, scale_k: float, root: String = ROOT) -> HeroMotion:
	var cfg: Variant = null
	if FileAccess.file_exists(root + "hero.json"):
		cfg = JSON.parse_string(FileAccess.get_file_as_string(root + "hero.json"))
	var names := ["base", "robot", "robot_blink", "face_blink", "grey_blink", "glow"]
	if not cfg is Dictionary or names.any(func(n: String) -> bool: return not ResourceLoader.exists(root + n + ".png")):
		return null
	var m := HeroMotion.new()
	m._build(hero, scale_k, root, cfg)
	return m


func _build(hero: TextureRect, scale_k: float, root: String, cfg: Dictionary) -> void:
	k = scale_k
	_cfg = cfg
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.texture = load(root + "base.png")
	hero.add_child(self)
	_robot_open = load(root + "robot.png")
	_robot_closed = load(root + "robot_blink.png")
	glow = _piece(load(root + "glow.png"), "glow")
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = mat
	face_blink = _piece(load(root + "face_blink.png"), "face_blink")
	grey_blink = _piece(load(root + "grey_blink.png"), "grey_blink")
	robot = _piece(_robot_open, "robot")
	var sparkle_tex := FactoryDeco.texture("sparkle")
	for p: Array in cfg.get("sparkles", []):
		if sparkle_tex:
			_sparkle_at.append(Vector2(p[0], p[1]))
			sparkles.append(_piece(sparkle_tex))
	_add_smoke(root)
	advance(0.0)


## 197 §3: 시트가 있고 hero.json에 smoke가 있을 때만. 칸 폭 = 시트 폭 / frames
func _add_smoke(root: String) -> void:
	var sc: Variant = _cfg.get("smoke")
	if not sc is Dictionary or not ResourceLoader.exists(root + "smoke.png"):
		return
	var sheet: Texture2D = load(root + "smoke.png")
	_smoke_frames = maxi(1, int(sc.get("frames", 1)))
	_smoke_fps = maxf(0.001, float(sc.get("fps", 8.0)))
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(0, 0, sheet.get_width() / _smoke_frames, sheet.get_height())
	smoke = _piece(atlas, "smoke")


func _piece(tex: Texture2D, key: String = "") -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = tex.get_size()
	r.scale = Vector2(k, k)
	if key != "":
		r.position = Vector2(_cfg[key]["x"], _cfg[key]["y"]) * k
	add_child(r)
	return r


## 파란 로봇이 뜬 높이 (그림 px, 0 = 바닥)
static func hop_height(t: float) -> float:
	var p := fposmod(t, HOP_PERIOD) / HOP_PERIOD
	return roundf(HOP_HEIGHT * sin(PI * p / HOP_DUTY)) if p < HOP_DUTY else 0.0


static func blinking(t: float, i: int) -> bool:
	return fposmod(t - BLINK_AT[i], BLINK_PERIOD) < BLINK_TIME


func advance(delta: float) -> void:
	time += delta
	robot.position = (Vector2(_cfg["robot"]["x"], _cfg["robot"]["y"]) - Vector2(0, hop_height(time))) * k
	face_blink.visible = blinking(time, 0)
	robot.texture = _robot_closed if blinking(time, 1) else _robot_open
	grey_blink.visible = blinking(time, 2)
	glow.modulate.a = GLOW_MIN + GLOW_RANGE * (0.5 + 0.5 * sin(TAU * time / GLOW_PERIOD))
	for i in _sparkle_at.size():
		var p := fposmod(time / AmbientLayer.SPARKLE_PERIOD + i * AmbientLayer.SPARKLE_STAGGER, 1.0)
		_center(sparkles[i], _sparkle_at[i], 1.0)
		sparkles[i].modulate.a = AmbientLayer.sparkle_alpha(p)
	if smoke != null:
		smoke_frame = posmod(int(floor(time * _smoke_fps)), _smoke_frames)
		var atlas := smoke.texture as AtlasTexture
		atlas.region.position.x = atlas.region.size.x * smoke_frame


## 그림 좌표 c에 가운데를 두고 배율 k × m
func _center(r: TextureRect, c: Vector2, m: float) -> void:
	r.scale = Vector2.ONE * k * m
	r.position = c * k - r.size * r.scale / 2.0
