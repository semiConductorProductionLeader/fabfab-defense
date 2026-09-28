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
## 49 §3: 컨베이어 기본값 (그림 px/초, 칩 간격) — belts.json에 없을 때
const BELT_SPEED := 8.0
const CHIP_GAP := 42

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
	# 49 §3: 길 여섯은 json을 실행 중에 읽는다
	"belts": TITLE_ROOT + "belts.json",
	"puffs": [Vector2(48, 211), Vector2(78, 211), Vector2(145, 251), Vector2(265, 241), Vector2(305, 245)],
	"sparkles": [Vector2(212, 303), Vector2(196, 460)],
	"drone_y": 70.0,
	"blinks": [
		{"tex": TITLE_ROOT + "blink_0.png", "x": 244.0, "y": 368.0},
		{"tex": TITLE_ROOT + "blink_1.png", "x": 314.0, "y": 500.0},
		{"tex": TITLE_ROOT + "blink_2.png", "x": 244.0, "y": 533.0},
	],
}
const LOBBY_ROOT := "res://assets/sprites/bg/lobby/"
## 로비 (45 §3-3, 71 §2-1·§2-3·§2-4, 139): 위 컨베이어(왼쪽 벽 구멍에서 나옴)·아래 벨트 다섯, 초록 기계 표정
## (belts.json의 faces와 같아야 함). 71 §2-3에서 노란 기계와 그 깜빡임을 지움.
const LOBBY := {
	"belts": LOBBY_ROOT + "belts.json",
	"faces": {
		"x": 292.0, "y": 121.0, "period": 12.0,
		"frames": ["face_open", "face_talk", "face_wink", "face_wow"],
		"timeline": [[3.0, 4.2, 0], [4.36, 5.4, 0],
			[5.4, 5.6, 1], [5.6, 5.8, 0], [5.8, 6.0, 1], [6.0, 6.2, 0], [6.2, 6.4, 1], [6.4, 6.6, 0],
			[6.6, 7.8, 2], [7.8, 8.2, 0], [8.2, 9.4, 3]],
	},
	"puffs": [Vector2(44, 338), Vector2(316, 368)],
	# 71 §2-4: (44, 510)은 왼쪽 경사 동전 자리 — 동전이 움직이게 되어 뺌
	"sparkles": [Vector2(316, 525), Vector2(44, 470), Vector2(316, 480)],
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
## 컨베이어 길마다: 잘라 보이는 상자, 바닥들, 아래 덮개들, 실린 칩들, 위 덮개들 (49 §3)
var belt_boxes: Array[Control] = []
var belt_floors: Array = []
var belt_unders: Array = []
var belt_chips: Array = []
var belt_overs: Array = []
var _belt_speed := BELT_SPEED
var _belt_gap := CHIP_GAP
var blinks: Array[TextureRect] = []
var _cfg: Dictionary
var _cloud_cfg: Array = []
var _puff_at: Array = []
var _sparkle_at: Array = []
var _sway_cfg: Array = []
var _blink_cfg: Array = []
## 초록 기계 표정 조각 (139 §3): frames 순서, 한 번에 하나만 보임
var faces: Array[TextureRect] = []
var _faces_cfg: Dictionary = {}


func _init(cfg: Dictionary, p_size: Vector2 = Vector2(1080, 1920)) -> void:
	_cfg = cfg
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cfg.has("belts"):
		var b: Variant = cfg["belts"]
		if b is String:
			_build_belts(_read_json(b), (b as String).get_base_dir() + "/")
		elif b is Dictionary:
			_build_belts(b, cfg.get("belts_root", TITLE_ROOT))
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
	if cfg.has("faces"):
		_build_faces(cfg["faces"])
	if cfg.has("drone_y"):
		var sheet := FactoryDeco.texture(cfg.get("drone_tex", "drone"))
		if sheet:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(0, 0, DRONE_FRAME, DRONE_FRAME)
			drone = _piece(atlas)
	fit(p_size)


## 조각 파일이 하나라도 없으면 표정 움직임 전체를 뺀다 (원래 그림 그대로)
func _build_faces(cfg: Dictionary) -> void:
	var texs: Array[Texture2D] = []
	for n: String in cfg["frames"]:
		var tex := FactoryDeco.texture(LOBBY_ROOT + n + ".png")
		if tex == null:
			return
		texs.append(tex)
	_faces_cfg = cfg
	for tex in texs:
		faces.append(_piece(tex))


## 시간 t에 보일 표정 번호 (없으면 -1 = 원래 얼굴)
static func face_at(t: float, cfg: Dictionary) -> int:
	var p := fposmod(t, float(cfg["period"]))
	for seg: Array in cfg["timeline"]:
		if p >= float(seg[0]) and p < float(seg[1]):
			return int(seg[2])
	return -1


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


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


func _belt_rect(parent: Control, tex_name: String, root: String) -> TextureRect:
	var tex := FactoryDeco.texture(root + tex_name + ".png")
	if tex == null:
		return null
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = tex.get_size()
	parent.add_child(r)
	return r


func _build_belts(data: Dictionary, root: String) -> void:
	if data.is_empty():
		return
	_belt_speed = float(data.get("speed", BELT_SPEED))
	_belt_gap = maxi(1, int(data.get("gap", CHIP_GAP)))
	var chip_tex: Array[Texture2D] = []
	for c: Dictionary in data.get("chips", []):
		var tex := FactoryDeco.texture(root + str(c["name"]) + ".png")
		if tex:
			chip_tex.append(tex)
	for lane: Dictionary in data.get("lanes", []):
		var li := belt_boxes.size()
		var box := Control.new()
		box.clip_contents = true
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(box)
		var floors: Array[TextureRect] = []
		for fl: Dictionary in lane.get("floors", []):
			var fbox := Control.new()
			fbox.clip_contents = true
			fbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(fbox)
			# "frames" (53 §2): 가로로 붙인 장, 폭이 0이면 고를 장이 없으니 뺀다
			var frames: bool = fl["axis"] == "frames"
			var r := _belt_rect(fbox, fl["tex"], root) if not frames or int(fl["w"]) > 0 else null
			if r == null:
				fbox.queue_free()
				continue
			var ts := r.texture.get_size()
			if frames:
				r.set_meta("frames", maxi(1, int(ts.x) / int(fl["w"])))
			else:
				r.stretch_mode = TextureRect.STRETCH_TILE
				r.size = Vector2(float(fl["w"]) + ts.x, float(fl["h"])) if fl["axis"] == "x" \
					else Vector2(float(fl["w"]), float(fl["h"]) + ts.y)
			r.set_meta("cfg", fl)
			floors.append(r)
		var unders: Array[TextureRect] = []
		for o: Dictionary in lane.get("under", []):
			var r := _belt_rect(box, o["tex"], root)
			if r:
				r.set_meta("at", Vector2(o["x"], o["y"]))
				unders.append(r)
		var path := PackedVector2Array()
		for p: Array in lane.get("path", []):
			path.append(Vector2(p[0], p[1]))
		var chips: Array[TextureRect] = []
		if path.size() >= 2 and not chip_tex.is_empty():
			var n := maxi(1, ceili(path_length(path) / _belt_gap))
			for k in n:
				var r := TextureRect.new()
				r.texture = chip_tex[(li + k) % chip_tex.size()]
				r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				r.mouse_filter = Control.MOUSE_FILTER_IGNORE
				r.size = r.texture.get_size()
				box.add_child(r)
				chips.append(r)
		var overs: Array[TextureRect] = []
		for o: Dictionary in lane.get("over", []):
			var r := _belt_rect(box, o["tex"], root)
			if r:
				r.set_meta("at", Vector2(o["x"], o["y"]))
				overs.append(r)
		box.set_meta("clip", lane.get("clip", [0, 0, 0, 0]))
		box.set_meta("path", path)
		box.set_meta("fade", lane.get("fade", [0, 0]))
		belt_boxes.append(box)
		belt_floors.append(floors)
		belt_unders.append(unders)
		belt_chips.append(chips)
		belt_overs.append(overs)


## 흐른 거리 (정수 그림 px). 시간 합의 소수 오차로 한 칸 덜 세지 않게 아주 작은 값을 더한다
static func belt_distance(t: float, speed: float = BELT_SPEED) -> int:
	return floori(speed * t + 1e-4)


static func path_length(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	return total


## 꺾은선 위 거리 s의 점 (끝을 넘으면 마지막 선을 따라 늘인다)
static func path_point(path: PackedVector2Array, s: float) -> Vector2:
	for i in path.size() - 1:
		var seg := path[i].distance_to(path[i + 1])
		if s <= seg or i == path.size() - 2:
			return path[i] if seg == 0.0 else path[i].lerp(path[i + 1], s / seg)
		s -= seg
	return path[0] if path.size() > 0 else Vector2.ZERO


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
	if not faces.is_empty():
		var shown := face_at(time, _faces_cfg)
		for i in faces.size():
			faces[i].scale = Vector2.ONE * pixel_scale
			faces[i].position = to_screen(Vector2(_faces_cfg["x"], _faces_cfg["y"]))
			faces[i].visible = i == shown
	if drone:
		_place_drone()


func _place_belts() -> void:
	var d := belt_distance(time, _belt_speed)
	var ps := pixel_scale
	for i in belt_boxes.size():
		var box := belt_boxes[i]
		var clip: Array = box.get_meta("clip")
		var at := Vector2(clip[0], clip[1])
		box.position = to_screen(at)
		box.size = Vector2(clip[2], clip[3]) * ps
		for r: TextureRect in belt_floors[i]:
			var fl: Dictionary = r.get_meta("cfg")
			var fbox := r.get_parent() as Control
			fbox.position = (Vector2(fl["x"], fl["y"]) - at) * ps
			fbox.size = Vector2(fl["w"], fl["h"]) * ps
			r.scale = Vector2.ONE * ps
			if r.has_meta("frames"):
				r.position = Vector2(-(d % int(r.get_meta("frames"))) * int(fl["w"]) * ps, 0)
				continue
			var x_axis: bool = fl["axis"] == "x"
			var tl := r.texture.get_width() if x_axis else r.texture.get_height()
			var o := d % tl - tl if int(fl["dir"]) > 0 else -(d % tl)
			r.position = Vector2(o * ps, 0) if x_axis else Vector2(0, o * ps)
		for r: TextureRect in belt_unders[i] + belt_overs[i]:
			r.scale = Vector2.ONE * ps
			r.position = (r.get_meta("at") - at) * ps
		var chips: Array = belt_chips[i]
		if chips.is_empty():
			continue
		var path: PackedVector2Array = box.get_meta("path")
		var fade: Array = box.get_meta("fade")
		var total := path_length(path)
		var loop := chips.size() * _belt_gap
		for k in chips.size():
			var r: TextureRect = chips[k]
			var s := (d + k * _belt_gap) % loop
			r.visible = s <= total
			if not r.visible:
				continue
			var p := path_point(path, s)
			var w := int(r.size.x)
			var h := int(r.size.y)
			r.scale = Vector2.ONE * ps
			r.position = (Vector2(floori(p.x) - w / 2, floori(p.y) - h / 2) - at) * ps
			var a := 1.0
			if float(fade[0]) > 0.0:
				a *= minf(1.0, s / float(fade[0]))
			if float(fade[1]) > 0.0:
				a *= minf(1.0, (total - s) / float(fade[1]))
			r.modulate.a = a


func _place_drone() -> void:
	var dt := time - DRONE_DELAY
	var local := fposmod(dt, DRONE_PERIOD)
	drone.visible = dt >= 0.0 and local < DRONE_CROSS
	var left := -DRONE_FRAME + (IMG.x + DRONE_FRAME) * (local / DRONE_CROSS)
	var y := float(_cfg["drone_y"]) + 3.0 * sin(time * 3.0)
	_put_center(drone, Vector2(left + DRONE_FRAME / 2.0, y), 1.0)
	var frame := int(time * DRONE_FPS) % DRONE_FRAMES
	(drone.texture as AtlasTexture).region = Rect2(frame * DRONE_FRAME, 0, DRONE_FRAME, DRONE_FRAME)
