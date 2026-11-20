class_name TutorialDoneOverlay
extends Overlay
## 튜토리얼 완료 (구현사항 93 §4): 리본 "튜토리얼 완료!", 보상 칸, "좋아요!" (344 §3-1, 전 "같이 하러 가기") → 로비 전투 탭.
## 닫기 버튼·바깥 누르기로 닫히지 않는다 (판이 멈춰 있어 로비로만 나간다).

signal go_pressed
signal retry_pressed

var reward_row: Panel
var reward_label: Label
var go_button: Button
## 받기 실패 때만 (최종 리뷰 I1)
var retry_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 560), Vector2(900, 700), tr("TUTORIAL_DONE"))
	close_button.visible = false
	set_ribbon(640, 120, 56, "btn_green")
	reward_row = UiKit.panel(panel, Vector2(60, 170), Vector2(780, 220), ResultOverlay.ROW)
	reward_label = UiKit.label(reward_row, Vector2(20, 8), Vector2(740, 190), 44, HORIZONTAL_ALIGNMENT_CENTER)
	reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	go_button = UiKit.button(panel, Vector2(60, 440), Vector2(780, 160), tr("TUTORIAL_GO"), 44, "mode_solo", &"PrimaryButton")  # 344: 혼자 판으로 (전 mode_friend)
	go_button.pressed.connect(func() -> void: go_pressed.emit())
	retry_button = UiKit.button(reward_row, Vector2(200, 116), Vector2(380, 88), tr("TUTORIAL_RETRY"), 36)
	retry_button.visible = false
	retry_button.pressed.connect(func() -> void: retry_pressed.emit())


## 보상을 받는 중: 나가기를 막는다
func show_claiming() -> void:
	_set_text(tr("TUTORIAL_CLAIMING"), false)
	go_button.disabled = true
	open()


## 받기 실패 (연결): 다시 받기
func show_failed() -> void:
	_set_text(tr("SERVER_UNREACHABLE"), true)
	go_button.disabled = false
	open()


func _set_text(t: String, retry: bool) -> void:
	reward_label.text = t
	retry_button.visible = retry
	reward_label.size.y = 100.0 if retry else 190.0


## items: 받은 항목들 (비었으면 이미 받음·실패 글자)
func show_items(items: Array, vd: ViewData) -> void:
	var lines: Array[String] = []
	for it: Dictionary in items:
		lines.append(LobbyModel.item_text(it, vd))
	_set_text("\n".join(lines) if not lines.is_empty() else tr("TUTORIAL_REWARD_TAKEN"), false)
	go_button.disabled = false
	open()


## 바깥을 눌러도 닫지 않는다
func close() -> void:
	pass
