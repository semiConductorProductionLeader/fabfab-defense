class_name RetryOverlay
extends Overlay
## 다시 도전 창 (구현사항 339 §5): 혼자 판이 졌고 이번 판에 보스 웨이브를 깼으면 결과 창 대신 먼저 뜬다.
## 리본 "아까워요!" + 설명, 큰 보라 버튼(광고 아이콘) "n웨이브부터 다시 도전", 그 아래 청록 "결과 보기".
## 고르기 전에는 바깥 누름·X로 닫히지 않는다 (dismiss로만). 뒤로 가기는 판 화면이 "결과 보기"로 친다.

signal go_pressed
signal result_pressed

const PANEL_W := 900.0
const SIDE := 50.0
const DESC_Y := 100.0
const DESC_H := 190.0
const DESC_FONT := 36
const GO_Y := 320.0
const GO_H := 140.0
const GO_FONT := 40
const RESULT_GAP := 24.0
const RESULT_H := 110.0
const RESULT_FONT := 36
const BOTTOM := 50.0
const PANEL_H := GO_Y + GO_H + RESULT_GAP + RESULT_H + BOTTOM

var desc_label: Label
var go_button: Button
var result_button: Button


func _init() -> void:
	super()
	open_sfx = &""  # 패배 소리가 같은 때 난다 (256 §5)
	build_panel(Vector2((SCREEN.x - PANEL_W) / 2.0, (SCREEN.y - PANEL_H) / 2.0), Vector2(PANEL_W, PANEL_H), tr("RETRY_TITLE"))
	close_button.visible = false
	var w := PANEL_W - 2 * SIDE
	desc_label = UiKit.label(panel, Vector2(SIDE, DESC_Y), Vector2(w, DESC_H), DESC_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	go_button = UiKit.button(panel, Vector2(SIDE, GO_Y), Vector2(w, GO_H), "", GO_FONT, "ad", &"PurpleButton")
	go_button.pressed.connect(func() -> void: go_pressed.emit())
	result_button = UiKit.button(panel, Vector2(SIDE, GO_Y + GO_H + RESULT_GAP), Vector2(w, RESULT_H), tr("RETRY_RESULT"),
		RESULT_FONT, "", &"TealButton")
	result_button.pressed.connect(func() -> void: result_pressed.emit())


## b = 깬 보스 웨이브, n = 돌아갈 웨이브, ad = 광고를 보고 다시 도전하나 (아니면 아이콘 없이 같은 글자, 339 §1)
func offer(b: int, n: int, ad: bool) -> void:
	set_title(tr("RETRY_TITLE"))
	desc_label.text = tr("RETRY_DESC").format({"b": b})
	go_button.text = tr("RETRY_GO").format({"n": n})
	(go_button as UiButton).icon_tex = UiKit.icon("ad") if ad else null
	result_button.text = tr("RETRY_RESULT")
	set_waiting(false)
	open()


## 광고·되감기를 기다리는 동안 두 버튼을 끈다 (결과 창 2배 버튼과 같다)
func set_waiting(on: bool) -> void:
	go_button.disabled = on
	result_button.disabled = on


## 고르기 전에는 닫히지 않는다
func close() -> void:
	pass


func dismiss() -> void:
	super.close()


func _gui_input(event: InputEvent) -> void:
	if Pointer.is_button(event):
		accept_event()
