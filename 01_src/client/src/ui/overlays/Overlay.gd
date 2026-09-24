class_name Overlay
extends Control
## 모달 오버레이 바탕: 화면 전체를 어둡게 덮고 가운데 패널을 둔다. 패널 밖을 누르면 닫힌다.
## 오버레이가 열려 있어도 게임은 계속 진행된다 (구현사항 09 §8).

signal closed

const SCREEN := Vector2(1080, 1920)

var panel: Panel
var title_label: Label
var close_button: Button


func _init() -> void:
	size = SCREEN
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.size = SCREEN
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)


## 패널, 제목, 닫기 버튼을 만든다. 자식 클래스가 _init에서 부른다.
func build_panel(pos: Vector2, panel_size: Vector2, title: String) -> void:
	panel = UiKit.panel(self, pos, panel_size, Color(0.12, 0.13, 0.17))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	title_label = UiKit.label(panel, Vector2(30, 10), Vector2(panel_size.x - 200, 90), 48)
	title_label.text = title
	close_button = UiKit.button(panel, Vector2(panel_size.x - 150, 15), Vector2(130, 80), tr("CLOSE"), 32)
	close_button.pressed.connect(close)


func open() -> void:
	visible = true


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if panel == null or not panel.get_rect().has_point(event.position):
			close()
		accept_event()
