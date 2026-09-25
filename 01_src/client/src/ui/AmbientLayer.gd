class_name AmbientLayer
extends Control
## 움직이는 배경 층 (구현사항 45 §3, 47 §3, 49 §3): 그림 배경 위 구름·김·반짝이·드론, 오가는 그림 구름, 눈 깜빡임,
## 흐르는 컨베이어.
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
## 47 §3: 그림 구름이 제자리에서 오감, 웃는 건물 눈 깜빡임
const SWAY_AMP := 12.0
const SWAY_PERIOD := 18.0
const SWAY_PERIOD_STEP := 2.5
const SWAY_PHASE := 1.1
const BLINK_PERIOD := 4.0
const BLINK_TIME := 0.16
const BLINK_STAGGER := 1.37
const TITLE_ROOT := "res://assets/sprites/bg/title/"
## 49 §3: 컨베이어 (그림 px/초, 칩 간격, 가장 넓은 칩)
const BELT_SPEED := 8.0
const CHIP_GAP := 42
const CHIP_MAX_W := 34

## 긴 화면(1080×2424)에서도 보이는 그림 x 범위 (최종 리뷰 I-1: 덮기 식이라 좌우 약 37px가 잘린다)
const SAFE_X := Vector2(40, 320)

## 타이틀 뒤층 (마을 뒤, 47 §4): 귀여운 구름(45 §3-3) + 그림 구름 (clouds.json과 같아야 함)
const TITLE_BACK := {
	"clouds": [
		{"tex": "cloud_a", "x": 20.0, "y": 40.0, "speed": 5.0},
		{"tex": "cloud_b", "x": 210.0, "y": 105.0, "speed": 8.0},
		{"tex": "cloud_a", "x": 300.0, "y": 188.0, "speed": 3.5},
	],
	"sway": [
		{"tex": TITLE_ROOT + "cloud_0.png", "x": 137.0, "y": 4.0, "edge": 0},
		{"tex": TITLE_ROOT + "cloud_1.png", "x": 256.0, "y": 19.0, "edge": 1},
		{"tex": TITLE_ROOT + "cloud_2.png", "x": 83.0, "y": 80.0, "edge": 0},
		{"tex": TITLE_ROOT + "cloud_3.png", "x": 308.0, "y": 111.0, "edge": 1},
		{"tex": TITLE_ROOT + "cloud_4.png", "x": 0.0, "y": 123.0, "edge": -1},
		{"tex": TITLE_ROOT + "cloud_5.png", "x": 178.0, "y": 139.0, "edge": 0},
		{"tex": TITLE_ROOT + "cloud_6.png", "x": 334.0, "y": 154.0, "edge": 1},
	],
}
## 타이틀 앞층 (45 §3-3, 47 §4): 깜빡임은 blinks.json과 같아야 함
const TITLE := {
	# 49 §2: belts.json과 같아야 함
	"belts": {
		"segments": [
			{"tile": TITLE_ROOT + "belt_a.png", "x": 0.0, "y": 540.0, "w": 80.0, "h": 19.0},
			{"tile": TITLE_ROOT + "belt_b.png", "x": 131.0, "y": 540.0, "w": 41.0, "h": 19.0},
			{"tile": TITLE_ROOT + "belt_c.png", "x": 302.0, "y": 540.0, "w": 58.0, "h": 19.0},
		],
		"chips": [
			{"tex": TITLE_ROOT + "chip_0.png", "dy": 0.0},
			{"tex": TITLE_ROOT + "chip_1.png", "dy": 0.0},
			{"tex": TITLE_ROOT + "chip_2.png", "dy": 0.0},
			{"tex": TITLE_ROOT + "chip_3.png", "dy": 0.0},
		],
	},
	"puffs": [Vector2(48, 211), Vector2(78, 211), Vector2(145, 251), Vector2(265, 241), Vector2(305, 245)],
	"sparkles": [Vector2(212, 303), Vector2(105, 485), Vector2(196, 460), Vector2(262, 462), Vector2(103, 540), Vector2(142, 490)],
	"drone_y": 70.0,
	"blinks": [
		{"tex": TITLE_ROOT + "blink_0.png", "x": 244.0, "y": 368.0},
		{"tex": TITLE_ROOT + "blink_1.png", "x": 314.0, "y": 500.0},
		{"tex": TITLE_ROOT + "blink_2.png", "x": 244.0, "y": 533.0},
	],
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
var sways: Array[TextureRect] = []
## 컨베이어 구간마다: 잘라 보이는 상자, 이어 붙인 바닥, 실린 칩들 (49 §3)
var belt_boxes: Array[Control] = []
var belt_floors: Array[TextureRect] = []
var belt_chips: Array = []
var blinks: Array[TextureRect] = []
var _cfg: Dictionary
var _cloud_cfg: Array = []
var _puff_at: Array = []
var _sparkle_at: Array = []
var _sway_cfg: Array = []
var _blink_cfg: Array = []
var _belt_cfg: Array = []


func _init(cfg: Dictionary, p_size: Vector2 = Vector2(1080, 1920)) -> void:
	_cfg = cfg
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cfg.has("belts"):
		_build_belts(cfg["belts"])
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
	for c: Dictionary in cfg.get("sway", []):
		var tex := FactoryDeco.texture(c["tex"])
		if tex:
			_sway_cfg.append(c)
			sways.append(_piece(tex))
	for c: Dictionary in cfg.get("blinks", []):
		var tex := FactoryDeco.texture(c["tex"])
		if tex:
			_blink_cfg.append(c)
			blinks.append(_piece(tex))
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


func _build_belts(belts: Dictionary) -> void:
	var chip_tex: Array[Texture2D] = []
	var chip_dy: Array[float] = []
	for c: Dictionary in belts.get("chips", []):
		var tex := FactoryDeco.texture(c["tex"])
		if tex:
			chip_tex.append(tex)
			chip_dy.append(float(c["dy"]))
	for g: Dictionary in belts.get("segments", []):
		var tile := FactoryDeco.texture(g["tile"])
		if tile == null:
			continue
		var i := belt_boxes.size()
		var box := Control.new()
		box.clip_contents = true
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(box)
		var fl := TextureRect.new()
		fl.texture = tile
		fl.stretch_mode = TextureRect.STRETCH_TILE
		fl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fl.size = Vector2(float(g["w"]) + tile.get_width() * 2, float(g["h"]))
		box.add_child(fl)
		var chips: Array[TextureRect] = []
		if not chip_tex.is_empty():
			var n := ceili((float(g["w"]) + CHIP_MAX_W) / CHIP_GAP) + 1
			for k in n:
				var j := (i + k) % chip_tex.size()
				var r := TextureRect.new()
				r.texture = chip_tex[j]
				r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				r.mouse_filter = Control.MOUSE_FILTER_IGNORE
				r.size = chip_tex[j].get_size()
				r.set_meta("dy", chip_dy[j])
				box.add_child(r)
				chips.append(r)
		_belt_cfg.append(g)
		belt_boxes.append(box)
		belt_floors.append(fl)
		belt_chips.append(chips)


## 흐른 거리 (정수 그림 px). 시간 합의 소수 오차로 한 칸 덜 세지 않게 아주 작은 값을 더한다
static func belt_distance(t: float) -> int:
	return floori(BELT_SPEED * t + 1e-4)


## i번째 그림 구름의 x 어긋남 (그림 px). edge ±1이면 그쪽 바깥으로만 (47 §3)
static func sway_dx(i: int, edge: int, t: float) -> float:
	var a := TAU * t / (SWAY_PERIOD + SWAY_PERIOD_STEP * i) + SWAY_PHASE * i
	if edge == 0:
		return SWAY_AMP * sin(a)
	return edge * SWAY_AMP * (0.5 - 0.5 * cos(a))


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
	_place_belts()
	for i in sways.size():
		var c: Dictionary = _sway_cfg[i]
		sways[i].scale = Vector2.ONE * pixel_scale
		sways[i].position = to_screen(Vector2(c["x"] + sway_dx(i, c["edge"], time), c["y"]))
	for i in blinks.size():
		var c: Dictionary = _blink_cfg[i]
		blinks[i].scale = Vector2.ONE * pixel_scale
		blinks[i].position = to_screen(Vector2(c["x"], c["y"]))
		blinks[i].visible = fposmod(time + BLINK_STAGGER * i, BLINK_PERIOD) < BLINK_TIME
	if drone:
		_place_drone()


func _place_belts() -> void:
	var d := belt_distance(time)
	for i in belt_boxes.size():
		var g: Dictionary = _belt_cfg[i]
		var box := belt_boxes[i]
		box.position = to_screen(Vector2(g["x"], g["y"]))
		box.size = Vector2(g["w"], g["h"]) * pixel_scale
		var fl := belt_floors[i]
		var tw := fl.texture.get_width()
		fl.scale = Vector2.ONE * pixel_scale
		fl.position = Vector2((d % tw - tw) * pixel_scale, 0)
		var chips: Array = belt_chips[i]
		var loop := chips.size() * CHIP_GAP
		for k in chips.size():
			var r: TextureRect = chips[k]
			r.scale = Vector2.ONE * pixel_scale
			r.position = Vector2(((d + k * CHIP_GAP) % loop - CHIP_MAX_W) * pixel_scale, float(r.get_meta("dy")) * pixel_scale)


func _place_drone() -> void:
	var dt := time - DRONE_DELAY
	var local := fposmod(dt, DRONE_PERIOD)
	drone.visible = dt >= 0.0 and local < DRONE_CROSS
	var left := -DRONE_FRAME + (IMG.x + DRONE_FRAME) * (local / DRONE_CROSS)
	var y := float(_cfg["drone_y"]) + 3.0 * sin(time * 3.0)
	_put_center(drone, Vector2(left + DRONE_FRAME / 2.0, y), 1.0)
	var frame := int(time * DRONE_FPS) % DRONE_FRAMES
	(drone.texture as AtlasTexture).region = Rect2(frame * DRONE_FRAME, 0, DRONE_FRAME, DRONE_FRAME)
