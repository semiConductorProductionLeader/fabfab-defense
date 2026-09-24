class_name ConfirmOverlay
extends Overlay
## 확인 (구현사항 15 §5·§7): 글 한 줄 + 확인/취소. 확인이면 넘겨받은 Callable을 부른다.

var message_label: Label
var ok_button: Button
var cancel_button: Button
var _on_ok := Callable()


func _init() -> void:
	super()
	build_panel(Vector2(90, 660), Vector2(900, 560), "")
	close_button.visible = false
	message_label = UiKit.label(panel, Vector2(30, 120), Vector2(840, 220), 40, HORIZONTAL_ALIGNMENT_CENTER)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cancel_button = UiKit.button(panel, Vector2(60, 390), Vector2(370, 130), tr("CANCEL"), 42)
	ok_button = UiKit.button(panel, Vector2(470, 390), Vector2(370, 130), tr("OK"), 42)
	cancel_button.pressed.connect(close)
	ok_button.pressed.connect(func() -> void:
		var f := _on_ok
		_on_ok = Callable()
		close()
		if f.is_valid():
			f.call())


func ask(text: String, on_ok: Callable) -> void:
	message_label.text = text
	_on_ok = on_ok
	open()
