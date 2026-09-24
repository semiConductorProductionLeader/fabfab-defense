class_name ReconnectOverlay
extends Overlay
## 다시 연결하는 중 (구현사항 27 §6): 남은 초 + 나가기. 판 화면·로비가 함께 쓴다.
## 밖을 누르거나 뒤로 가기로는 닫히지 않는다 (dismiss로만).

signal leave_pressed

var message_label: Label
var leave_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 710), Vector2(900, 460), "")
	close_button.visible = false
	message_label = UiKit.label(panel, Vector2(30, 90), Vector2(840, 150), 44, HORIZONTAL_ALIGNMENT_CENTER)
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	leave_button = UiKit.button(panel, Vector2(265, 290), Vector2(370, 130), tr("LEAVE_MATCH"), 42)
	leave_button.pressed.connect(func() -> void: leave_pressed.emit())


func show_seconds(n: int) -> void:
	message_label.text = tr("RECONNECTING").format({"n": maxi(0, n)})
	if not visible:
		open()


func close() -> void:
	pass


func dismiss() -> void:
	super.close()
