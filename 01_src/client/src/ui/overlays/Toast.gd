class_name Toast
extends Control
## 잠깐 떴다 사라지는 글자 (토스트·말풍선). 입력은 막지 않는다.

var text_label: Label
var _panel: Panel
var _left := 0.0


func _init(pos: Vector2 = Vector2(140, 300), box: Vector2 = Vector2(800, 100), color: Color = Color(0, 0, 0, 0.7), font_size: int = 38) -> void:
	position = pos
	size = box
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = UiKit.panel(self, Vector2.ZERO, box, color)
	text_label = UiKit.label(self, Vector2.ZERO, box, font_size, HORIZONTAL_ALIGNMENT_CENTER)
	if UiTheme.is_cream(color):
		text_label.theme = UiTheme.on_cream()


func show_text(text: String, seconds: float = 2.0) -> void:
	text_label.text = text
	_left = seconds
	visible = true


func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
