class_name AmbientLayer
extends Control
## 움직이는 배경 층 (구현사항 45 §3): 그림 배경 위 구름·김·반짝이·드론.
## 설정은 배경 그림 픽셀(360×640) 좌표, 화면에는 배경과 같은 덮기 식으로 옮긴다. 시간만으로 정해진다 (advance).

const IMG := Vector2(360, 640)
const PUFF_PERIOD := 3.0
const PUFF_RISE := 28.0
const PUFF_DRIFT := 4.0
const PUFF_STAGGER := 0.37
const SPARKLE_PERIOD := 2.4
const SPARKLE_STAGGER := 0.29
const DRONE_PERIOD := 16.0
const DRONE_CROSS := 9.0
const DRONE_DELAY := 3.0
const DRONE_FRAME := 48.0
const DRONE_FRAMES := 4
const DRONE_FPS := 8.0

## 긴 화면(1080×2424)에서도 보이는 그림 x 범위 (최종 리뷰 I-1: 덮기 식이라 좌우 약 37px가 잘린다)
const SAFE_X := Vector2(40, 320)

## 45 §3-3
const TITLE := {
	"clouds": [
		{"tex": "cloud_a", "x": 20.0, "y": 40.0, "speed": 5.0},
		{"tex": "cloud_b", "x": 210.0, "y": 105.0, "speed": 8.0},
		{"tex": "cloud_a", "x": 300.0, "y": 150.0, "speed": 3.5},
	],
	"puffs": [Vector2(48, 211), Vector2(78, 211), Vector2(145, 251), Vector2(265, 241), Vector2(305, 245)],
	"sparkles": [Vector2(212, 303), Vector2(105, 485), Vector2(196, 460), Vector2(262, 462), Vector2(103, 540), Vector2(142, 490)],
	"drone_y": 70.0,
}
const LOBBY := {
	"puffs": [Vector2(44, 338), Vector2(316, 368)],
	"sparkles": [Vector2(44, 510), Vector2(316, 525), Vector2(44, 470), Vector2(316, 480)],
}

var time := 0.0
## 그림 1px의 화면 크기, 그림 (0,0)의 화면 위치
var pixel_scale := 3.0
var origin := Vector2.ZERO
var clouds: Array[TextureRect] = []
## 곳마다 2덩이 (곳 i의 덩이 = 2i, 2i+1)
var puffs: Array[TextureRect] = []
var sparkles: Array[TextureRect] = []
var drone: TextureRect
var _cfg: Dictionary
var _cloud_cfg: Array = []
var _puff_at: Array = []
var _sparkle_at: Array = []


func _init(cfg: Dictionary, p_size: Vector2 = Vector2(1080, 1920)) -> void:
	_cfg = cfg
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Dictionary in cfg.get("clouds", []):
		var tex := FactoryDeco.texture(c["tex"])
		if tex:
			_cloud_cfg.append(c)
			clouds.append(_piece(tex))
	var puff_tex := FactoryDeco.texture(cfg.get("puff_tex", "puff"))
	if puff_tex:
		for p: Vector2 in cfg.get("puffs", []):
			_puff_at.append(p)
			puffs.append(_piece(puff_tex))
			puffs.append(_piece(puff_tex))
	var sparkle_tex := FactoryDeco.texture(cfg.get("sparkle_tex", "sparkle"))
	if sparkle_tex:
		for p: Vector2 in cfg.get("sparkles", []):
			_sparkle_at.append(p)
			sparkles.append(_piece(sparkle_tex))
	if cfg.has("drone_y"):
		var sheet := FactoryDeco.texture(cfg.get("drone_tex", "drone"))
		if sheet:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(0, 0, DRONE_FRAME, DRONE_FRAME)
			drone = _piece(atlas)
	fit(p_size)


## 크기를 바꾸고 배경과 같은 덮기 식으로 다시 맞춘다. 시간은 그대로
func fit(p_size: Vector2) -> void:
	size = p_size
	pixel_scale = maxf(p_size.x / IMG.x, p_size.y / IMG.y)
	origin = (p_size - IMG * pixel_scale) / 2.0
	_place()


func to_screen(p: Vector2) -> Vector2:
	return origin + p * pixel_scale


func advance(delta: float) -> void:
	time += delta
	_place()


## 구름 왼쪽 끝 그림 x: 오른쪽으로 흐르다 360을 넘으면 -w에서 다시
static func cloud_x(x0: float, speed: float, t: float, w: float) -> float:
	return fposmod(x0 + speed * t + w, IMG.x + w) - w


static func puff_alpha(p: float) -> float:
	return minf(1.0, 6.0 * p) * (1.0 - p)


static func sparkle_alpha(p: float) -> float:
	return pow(maxf(0.0, sin(TAU * p)), 3.0)


func _piece(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = tex.get_size()
	add_child(r)
	return r


## 그림 좌표 가운데 c에 k배로 놓는다
func _put_center(r: TextureRect, c: Vector2, k: float) -> void:
	r.scale = Vector2.ONE * pixel_scale * k
	r.position = to_screen(c) - r.size * r.scale / 2.0


func _place() -> void:
	for i in clouds.size():
		var c: Dictionary = _cloud_cfg[i]
		var r := clouds[i]
		r.scale = Vector2.ONE * pixel_scale
		r.position = to_screen(Vector2(cloud_x(c["x"], c["speed"], time, r.size.x), c["y"]))
	for i in _puff_at.size():
		for k in 2:
			var p := fposmod(time / PUFF_PERIOD + k * 0.5 + i * PUFF_STAGGER, 1.0)
			var r := puffs[i * 2 + k]
			_put_center(r, _puff_at[i] + Vector2(PUFF_DRIFT * p, -PUFF_RISE * p), 0.4 + 0.8 * p)
			r.modulate.a = puff_alpha(p)
	for i in _sparkle_at.size():
		var p := fposmod(time / SPARKLE_PERIOD + i * SPARKLE_STAGGER, 1.0)
		_put_center(sparkles[i], _sparkle_at[i], 1.0)
		sparkles[i].modulate.a = sparkle_alpha(p)
	if drone:
		_place_drone()


func _place_drone() -> void:
	var dt := time - DRONE_DELAY
	var local := fposmod(dt, DRONE_PERIOD)
	drone.visible = dt >= 0.0 and local < DRONE_CROSS
	var left := -DRONE_FRAME + (IMG.x + DRONE_FRAME) * (local / DRONE_CROSS)
	var y := float(_cfg["drone_y"]) + 3.0 * sin(time * 3.0)
	_put_center(drone, Vector2(left + DRONE_FRAME / 2.0, y), 1.0)
	var frame := int(time * DRONE_FPS) % DRONE_FRAMES
	(drone.texture as AtlasTexture).region = Rect2(frame * DRONE_FRAME, 0, DRONE_FRAME, DRONE_FRAME)
