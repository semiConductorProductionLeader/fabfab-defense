class_name NotifyAskOverlay
extends Overlay
## "알림 받을까요?" (구현사항 343 §3): 튜토리얼 아닌 판을 처음 끝낸 뒤 로비에서 기기마다 한 번. OS 권한 앞에 무엇을 언제 보내는지 알린다.
## 마스코트 그림 + 본문, **알림 받기**(초록) → answered(true) — 로비가 OS 권한을 묻고 답이 오면 finish()로 닫는다.
## **괜찮아요**(회색)·X·바깥·뒤로 → answered(false). 답은 한 번만.

## 고른 답 (한 번만)
signal answered(yes: bool)

const PANEL_SIZE := Vector2(900, 800)
const PANEL_POS := Vector2((1080 - PANEL_SIZE.x) / 2.0, (1920 - PANEL_SIZE.y) / 2.0)
const SIDE := 40.0
const MASCOT_Y := 90.0
const MASCOT := 180.0
const DESC_Y := 290.0
const DESC_H := 190.0
const DESC_FONT := 32
const YES_Y := 510.0
const YES_H := 130.0
const NO_Y := 660.0
const NO_H := 100.0
const GREY := Color("9aa3ad")

var mascot: TextureRect
var desc_label: Label
var yes_button: Button
var no_button: Button
## 답을 골랐다 (닫기가 또 답하지 않게)
var _answered := false
## 알림 받기 뒤 OS 권한 답을 기다리는 중 — 버튼을 막는다
var busy := false


func setup() -> void:
	build_panel(PANEL_POS, PANEL_SIZE, tr("NOTIFY_ASK_TITLE"))
	var w := PANEL_SIZE.x - 2 * SIDE
	mascot = UiKit.icon_rect(panel, Vector2((PANEL_SIZE.x - MASCOT) / 2.0, MASCOT_Y), Vector2(MASCOT, MASCOT), "emote_good")
	desc_label = UiKit.label(panel, Vector2(SIDE, DESC_Y), Vector2(w, DESC_H), DESC_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	desc_label.text = tr("NOTIFY_ASK_BODY")
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_label.add_theme_color_override("font_color", UiTheme.DIM_INK)
	yes_button = UiKit.button(panel, Vector2(SIDE, YES_Y), Vector2(w, YES_H), tr("NOTIFY_ASK_YES"), 42, "", &"PrimaryButton")
	yes_button.pressed.connect(_on_yes)
	no_button = UiKit.button(panel, Vector2(SIDE, NO_Y), Vector2(w, NO_H), tr("NOTIFY_ASK_NO"), 34)
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		no_button.add_theme_stylebox_override(st, UiTheme.kit_box("btn_grey", GREY))
	no_button.pressed.connect(_on_no)


func open() -> void:
	_answered = false
	busy = false
	_refresh()
	super.open()


## OS 권한 답이 왔다 (로비가 부른다): 닫는다
func finish() -> void:
	busy = false
	close()


func close() -> void:
	if visible and not _answered:
		_answered = true
		answered.emit(false)
	super.close()


func _on_yes() -> void:
	if _answered:
		return
	_answered = true
	busy = true
	_refresh()
	answered.emit(true)


func _on_no() -> void:
	if _answered:
		return
	_answered = true
	answered.emit(false)
	close()


func _refresh() -> void:
	yes_button.disabled = busy
	no_button.disabled = busy
