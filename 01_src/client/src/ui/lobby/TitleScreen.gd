class_name TitleScreen
extends Control
## 타이틀 (구현사항 15 §5): 게임 이름 + "터치해서 시작". 아무 곳이나 누르면 로비.

signal start_pressed


func _init() -> void:
	size = Vector2(1080, 1920)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = ViewPalette.BACKGROUND
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var t := UiKit.label(self, Vector2(40, 620), Vector2(1000, 200), 96, HORIZONTAL_ALIGNMENT_CENTER)
	t.text = tr("GAME_TITLE")
	var s := UiKit.label(self, Vector2(40, 1300), Vector2(1000, 100), 44, HORIZONTAL_ALIGNMENT_CENTER)
	s.text = tr("TAP_TO_START")


func tap() -> void:
	start_pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		tap()
