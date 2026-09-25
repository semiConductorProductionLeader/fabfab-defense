class_name TitleScreen
extends Control
## 타이틀 (구현사항 15 §5, 33 §6-4, 43 §3-1, 45 §3): 공장 마을 그림 배경 + 움직이는 층 + 흔들리는 게임 이름
## + 깜빡이는 "터치해서 시작". 아무 곳이나 누르면 로비.

signal start_pressed

const BLINK_SEC := 0.9
## "터치해서 시작" 패널 윗변 ~ 화면 아래끝 거리
const TAP_BOTTOM := 200.0
## 게임 이름 흔들림 (45 §3-4)
const TITLE_Y := 300.0
const TITLE_BOB := 8.0
const TITLE_BOB_SEC := 3.0

var _bg: TextureRect
## 구름·김·드론·반짝이 (45 §3)
var ambient: AmbientLayer
var title_label: Label
var _time := 0.0
var _content: Control
var _tap: Label
## "터치해서 시작" 뒤 반투명 알약 패널 (43 §3-1, 그림 위에서 읽히게)
var tap_pill: Panel
var _blink: Tween


func _init() -> void:
	size = Vector2(1080, 1920)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.shared()
	_bg = UiTheme.art_background(UiTheme.TITLE_BG, size)
	add_child(_bg)
	ambient = AmbientLayer.new(AmbientLayer.TITLE, size)
	add_child(ambient)
	_content = Control.new()
	_content.size = size
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	title_label = UiKit.label(_content, Vector2(40, TITLE_Y), Vector2(1000, 200), 96, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.text = tr("GAME_TITLE")
	title_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	title_label.add_theme_constant_override("outline_size", 12)
	tap_pill = UiKit.panel(_content, Vector2(270, 1720), Vector2(540, 120), UiTheme.CARD)
	tap_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap = UiKit.label(tap_pill, Vector2(0, 0), Vector2(540, 100), 48, HORIZONTAL_ALIGNMENT_CENTER)
	_tap.text = tr("TAP_TO_START")


func _ready() -> void:
	_blink = create_tween().set_loops()
	_blink.tween_property(_tap, "modulate:a", 0.35, BLINK_SEC)
	_blink.tween_property(_tap, "modulate:a", 1.0, BLINK_SEC)


func _process(delta: float) -> void:
	advance(delta)


## 배경 층과 게임 이름 흔들림을 진행 (테스트가 직접 부른다)
func advance(delta: float) -> void:
	_time += delta
	ambient.advance(delta)
	title_label.position.y = TITLE_Y + TITLE_BOB * sin(TAU * _time / TITLE_BOB_SEC)


func blink_tween() -> Tween:
	return _blink


## 긴 화면: 입력 영역은 세로 전체, 글자는 1920 기준 그대로 세로 가운데 (구현사항 17 §5a)
func fit_height(h: float) -> void:
	size = Vector2(1080, h)
	_bg.size = size
	ambient.fit(size)
	_content.position.y = (h - 1920.0) / 2.0
	# 배경은 화면을 덮게 늘어나 언덕이 아래끝에 붙는다 → 패널도 아래끝 기준 (43 §3-1)
	tap_pill.position.y = h - TAP_BOTTOM - _content.position.y


func tap() -> void:
	start_pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		tap()
