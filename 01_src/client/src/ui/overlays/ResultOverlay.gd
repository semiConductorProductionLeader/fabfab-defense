class_name ResultOverlay
extends Overlay
## 결과 (구현사항 09 §8): 승리/패배, 사유, 도달 웨이브, 처치 수, 빠른 보스 처치 수, 다시 하기.

signal retry_pressed

var reason_label: Label
var stats_label: Label
var retry_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 520), Vector2(900, 820), "")
	close_button.visible = false
	title_label.size = Vector2(840, 120)
	title_label.add_theme_font_size_override("font_size", 80)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.position = Vector2(30, 40)
	reason_label = UiKit.label(panel, Vector2(30, 180), Vector2(840, 80), 40, HORIZONTAL_ALIGNMENT_CENTER)
	stats_label = UiKit.label(panel, Vector2(30, 290), Vector2(840, 300), 38, HORIZONTAL_ALIGNMENT_CENTER)
	retry_button = UiKit.button(panel, Vector2(250, 640), Vector2(400, 120), tr("RETRY"), 44)
	retry_button.pressed.connect(func() -> void:
		visible = false
		retry_pressed.emit())


func show_outcome(state: MatchState, kills: int) -> void:
	var O := SimConst.Outcome
	title_label.text = tr("RESULT_WIN") if state.outcome == O.WIN else tr("RESULT_LOSE")
	match state.outcome:
		O.LOSE_COUNTER:
			reason_label.text = tr("REASON_COUNTER")
		O.LOSE_BOSS_TIMEOUT:
			reason_label.text = tr("REASON_BOSS_TIMEOUT")
		_:
			reason_label.text = ""
	var lines: Array[String] = [
		tr("RESULT_WAVE").format({"n": state.wave.number}),
		tr("RESULT_KILLS").format({"n": kills}),
		tr("RESULT_FAST").format({"n": state.fast_boss_kills}),
	]
	stats_label.text = "\n".join(lines)
	open()


## 결과 화면은 바깥을 눌러도 닫히지 않는다.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
