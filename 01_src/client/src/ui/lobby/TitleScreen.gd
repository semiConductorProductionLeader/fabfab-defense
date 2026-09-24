class_name TitleScreen
extends Control
## 타이틀 (구현사항 15 §5, 33 §6-4): 그림 + 게임 이름 + 깜빡이는 "터치해서 시작". 아무 곳이나 누르면 로비.

signal start_pressed

const ART_PATH := "res://assets/sprites/ui/title_art.png"
const ART_SCALE := 6.0
const BLINK_SEC := 0.9

## 타이틀 그림 (없으면 null)
var art: TextureRect
var _bg: TextureRect
var _content: Control
var _tap: Label
var _blink: Tween


func _init() -> void:
	size = Vector2(1080, 1920)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.shared()
	_bg = UiTheme.background(size)
	add_child(_bg)
	_content = Control.new()
	_content.size = size
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	if ResourceLoader.exists(ART_PATH):
		art = TextureRect.new()
		art.texture = load(ART_PATH)
		var s := art.texture.get_size() * ART_SCALE
		art.size = s
		art.position = Vector2((1080 - s.x) / 2, 520)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(art)
	var t := UiKit.label(_content, Vector2(40, 300), Vector2(1000, 200), 96, HORIZONTAL_ALIGNMENT_CENTER)
	t.text = tr("GAME_TITLE")
	t.add_theme_color_override("font_color", UiTheme.ACCENT)
	t.add_theme_constant_override("outline_size", 12)
	_tap = UiKit.label(_content, Vector2(40, 1300), Vector2(1000, 100), 44, HORIZONTAL_ALIGNMENT_CENTER)
	_tap.text = tr("TAP_TO_START")


func _ready() -> void:
	_blink = create_tween().set_loops()
	_blink.tween_property(_tap, "modulate:a", 0.35, BLINK_SEC)
	_blink.tween_property(_tap, "modulate:a", 1.0, BLINK_SEC)


func blink_tween() -> Tween:
	return _blink


## 긴 화면: 입력 영역은 세로 전체, 글자는 1920 기준 그대로 세로 가운데 (구현사항 17 §5a)
func fit_height(h: float) -> void:
	size = Vector2(1080, h)
	_bg.size = size
	_content.position.y = (h - 1920.0) / 2.0


func tap() -> void:
	start_pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		tap()
