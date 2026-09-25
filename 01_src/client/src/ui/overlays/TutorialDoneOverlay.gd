class_name TutorialDoneOverlay
extends Overlay
## 튜토리얼 완료 (구현사항 93 §4): 리본 "튜토리얼 완료!", 보상 칸, "같이 하러 가기".
## 닫기 버튼·바깥 누르기로 닫히지 않는다 (판이 멈춰 있어 로비로만 나간다).

signal go_pressed

var reward_row: Panel
var reward_label: Label
var go_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 560), Vector2(900, 700), tr("TUTORIAL_DONE"))
	close_button.visible = false
	set_ribbon(640, 120, 56, "btn_green")
	reward_row = UiKit.panel(panel, Vector2(60, 170), Vector2(780, 220), ResultOverlay.ROW)
	reward_label = UiKit.label(reward_row, Vector2(20, 8), Vector2(740, 190), 44, HORIZONTAL_ALIGNMENT_CENTER)
	reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	go_button = UiKit.button(panel, Vector2(60, 440), Vector2(780, 160), tr("TUTORIAL_GO"), 44, "mode_friend", &"PrimaryButton")
	go_button.pressed.connect(func() -> void: go_pressed.emit())


## items: 받은 항목들 (비었으면 이미 받음·실패 글자)
func show_items(items: Array, vd: ViewData) -> void:
	var lines: Array[String] = []
	for it: Dictionary in items:
		lines.append(LobbyModel.item_text(it, vd))
	reward_label.text = "\n".join(lines) if not lines.is_empty() else tr("TUTORIAL_REWARD_TAKEN")
	open()


## 바깥을 눌러도 닫지 않는다
func close() -> void:
	pass
