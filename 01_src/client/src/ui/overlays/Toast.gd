class_name Toast
extends Control
## 잠깐 떴다 사라지는 글자 (토스트·말풍선). 입력은 막지 않는다.

var text_label: Label
var _panel: Panel
var _left := 0.0
var _box := Vector2.ZERO
var _font_size := 0

const LINE_FONT := 40
const LINE_PAD := 48.0


func _init(pos: Vector2 = Vector2(140, 300), box: Vector2 = Vector2(800, 100), color: Color = Color(0, 0, 0, 0.7), font_size: int = 38) -> void:
	position = pos
	size = box
	_box = box
	_font_size = UiTheme.fs(font_size)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = UiKit.panel(self, Vector2.ZERO, box, color)
	text_label = UiKit.label(self, Vector2.ZERO, box, font_size, HORIZONTAL_ALIGNMENT_CENTER)
	if UiTheme.is_cream(color):
		text_label.theme = UiTheme.on_cream()


func show_text(text: String, seconds: float = 2.0) -> void:
	_resize(_box, _font_size)
	text_label.text = text
	_left = seconds
	visible = true


func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false


## 한 줄 글자 말풍선: 글자 폭에 맞춰 넓힌다 (이모트 말풍선에 인사 글자, 101 §4). 가운데 자리는 그대로
func show_line(text: String, seconds: float = 3.0) -> void:
	var font := text_label.get_theme_font("font")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.fs(LINE_FONT)).x
	_resize(Vector2(maxf(_box.x, w + LINE_PAD), _box.y), UiTheme.fs(LINE_FONT))
	text_label.text = text
	_left = seconds
	visible = true


## 가운데 자리는 그대로 두고 크기를 바꾼다
func _resize(box: Vector2, font_size: int) -> void:
	position += (size - box) / 2.0
	size = box
	_panel.size = box
	text_label.size = box
	text_label.add_theme_font_size_override("font_size", font_size)
