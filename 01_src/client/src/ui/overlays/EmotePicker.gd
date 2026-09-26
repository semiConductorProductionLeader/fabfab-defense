class_name EmotePicker
extends Overlay
## 이모트 6종 (구현사항 09 §8, 177). 번호가 Cmd.EMOTE의 a 값이다 (번호·순서는 바꾸지 않는다).
## 177: 글꼴 이모지 대신 칩 마스코트 픽셀 그림(ui/emote_<id>.png) + 이름. 3×2 칸.

signal picked(emote: int)

## 번호 → 그림 이름 (전: 👍 🙏 ⬆️ ⏩ 😅 🎉)
const EMOTES := ["good", "help", "block", "faster", "sorry", "nice"]
## 번호 → 이름 글자 키 (요구사항 02 §3의 뜻)
const LABELS := ["EMOTE_GOOD", "EMOTE_HELP", "EMOTE_BLOCK", "EMOTE_FASTER", "EMOTE_SORRY", "EMOTE_NICE"]
## 그림 128 = 32×4 (최근접, 말풍선 그림과 같게)
const ICON := 128
const BTN := Vector2(260, 212)
const GAP := Vector2(20, 18)
const PANEL_POS := Vector2(90, 975)
const PANEL_SIZE := Vector2(900, 572)
## 첫 칸 (리본 아래)
const GRID_TOP := 100.0

var _buttons: Array[Button] = []


static func icon(i: int) -> Texture2D:
	return UiKit.icon("emote_" + EMOTES[i])


func _init() -> void:
	super()
	build_panel(PANEL_POS, PANEL_SIZE, tr("EMOTE"))
	var left := (PANEL_SIZE.x - (BTN.x * 3 + GAP.x * 2)) / 2.0
	for i in EMOTES.size():
		var pos := Vector2(left + (i % 3) * (BTN.x + GAP.x), GRID_TOP + (i / 3) * (BTN.y + GAP.y))
		var b := UiKit.button(panel, pos, BTN, tr(LABELS[i]), 28, "emote_" + EMOTES[i], &"", UiButton.ICON_TOP) as UiButton
		b.icon_px = ICON
		b.pressed.connect(func() -> void:
			picked.emit(i)
			close())
		_buttons.append(b)


func emote_button(i: int) -> Button:
	return _buttons[i]
