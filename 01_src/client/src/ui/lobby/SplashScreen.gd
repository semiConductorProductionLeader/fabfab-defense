class_name SplashScreen
extends Control
## 스플래시 (구현사항 41 §3): 흰 바탕에 회사 로고 → 엔진 로고. 로고마다 나타남·보임·사라짐, 누르면 건너뜀.
## 시간은 step(delta)로 센다 (테스트가 넣는다).

signal finished

## scale: 픽셀 그림 배율 (최근접), width: 벡터 그림 폭 (선형)
const LOGOS := [
	{"path": "res://assets/sprites/splash/factoryjam.png", "scale": 3.0},
	{"path": "res://assets/sprites/splash/godot_logo.svg", "width": 768.0},
]
const FADE_IN := 0.4
const HOLD := 1.2
const FADE_OUT := 0.4
const BG := Color.WHITE
## 한 프레임에 세는 시간 상한 (느린 첫 프레임이 로고를 건너뛰지 않게)
const MAX_STEP := 0.1

var logo_index := -1
var elapsed := 0.0
## false면 _process로 진행하지 않는다 (테스트가 step을 부른다)
var auto_process := true
var logo: TextureRect
var _logos: Array
var _bg: ColorRect
var _done := false


func _init(logos: Array = LOGOS) -> void:
	_logos = logos
	size = Vector2(1080, 1920)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = ColorRect.new()
	_bg.color = BG
	_bg.size = size
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	logo = TextureRect.new()
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_SCALE
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	_show(0)


func _process(delta: float) -> void:
	if auto_process:
		tick(delta)


## 프레임 시간을 MAX_STEP으로 잘라 step에 넘긴다
func tick(delta: float) -> void:
	step(minf(delta, MAX_STEP))


func step(delta: float) -> void:
	if _done:
		return
	if logo_index >= _logos.size():
		_finish()
		return
	elapsed += delta
	if elapsed >= FADE_IN + HOLD + FADE_OUT:
		_show(logo_index + 1)
		if logo_index >= _logos.size():
			_finish()
		return
	logo.modulate.a = _alpha(elapsed)


## 지금 로고를 끝낸다 (다음 로고로, 마지막이면 끝)
func skip() -> void:
	if _done:
		return
	_show(logo_index + 1)
	if logo_index >= _logos.size():
		_finish()


## 긴 화면: 바탕은 세로 전체, 로고는 세로 가운데 (17 §5a)
func fit_height(h: float) -> void:
	size = Vector2(1080, h)
	_bg.size = size
	_place()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		skip()


static func _alpha(t: float) -> float:
	if t < FADE_IN:
		return t / FADE_IN
	if t < FADE_IN + HOLD:
		return 1.0
	return clampf(1.0 - (t - FADE_IN - HOLD) / FADE_OUT, 0.0, 1.0)


## i번째부터 텍스처가 있는 로고를 보인다 (없는 로고는 건너뜀). 없으면 logo_index = 로고 수
func _show(i: int) -> void:
	elapsed = 0.0
	logo_index = i
	while logo_index < _logos.size():
		var path: String = _logos[logo_index]["path"]
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex:
				logo.texture = tex
				break
		logo_index += 1
	if logo_index >= _logos.size():
		logo.visible = false
		return
	var d: Dictionary = _logos[logo_index]
	var ts := logo.texture.get_size()
	if d.has("scale"):
		logo.size = ts * float(d["scale"])
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	else:
		logo.size = Vector2(d["width"], d["width"] * ts.y / ts.x)
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	logo.modulate.a = 0.0
	_place()


func _place() -> void:
	logo.position = (size - logo.size) / 2.0


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
