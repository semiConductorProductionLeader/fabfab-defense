class_name EmotePicker
extends Overlay
## 이모트 6종 (구현사항 09 §8, 177). 번호가 Cmd.EMOTE의 a 값이다 (번호·순서는 바꾸지 않는다).
## 177: 글꼴 이모지 대신 칩 마스코트 픽셀 그림(ui/emote_<id>.png) + 이름. 3×2 칸.
## 185 §3-4: 6·7번은 시즌 패스 전용 (프로필 emotes에 있어야 쓴다). 창 3×3에 8개.

signal picked(emote: int)

## 번호 → 그림 이름 (전: 👍 🙏 ⬆️ ⏩ 😅 🎉)
const EMOTES := ["good", "help", "block", "faster", "sorry", "nice", "cheer", "crown"]
## 번호 → 이름 글자 키 (요구사항 02 §3의 뜻)
const LABELS := ["EMOTE_GOOD", "EMOTE_HELP", "EMOTE_BLOCK", "EMOTE_FASTER", "EMOTE_SORRY", "EMOTE_NICE", "EMOTE_CHEER", "EMOTE_CROWN"]
## 이 번호부터 패스 전용
const PASS_FROM := 6
const LOCK_PX := 64
## 그림 128 = 32×4 (최근접, 말풍선 그림과 같게)
const ICON := 128
const BTN := Vector2(260, 212)
const GAP := Vector2(20, 18)
## 아래 끝 1547 그대로 (177 §3), 셋째 줄만큼 위로
const PANEL_POS := Vector2(90, 745)
const PANEL_SIZE := Vector2(900, 802)
## 첫 칸 (리본 아래)
const GRID_TOP := 100.0

var _buttons: Array[Button] = []
var _locks: Array[TextureRect] = []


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
		var lock := TextureRect.new()
		lock.texture = UiKit.icon("pass_lock")
		lock.size = Vector2(LOCK_PX, LOCK_PX)
		lock.position = Vector2(BTN.x - LOCK_PX - 12, 12)
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.visible = false
		b.add_child(lock)
		_locks.append(lock)
	set_owned([])


## 가진 패스 전용 이모트 id (185 §3-4). 없는 것은 꺼짐 + 자물쇠 + "시즌 패스"
func set_owned(ids: Array) -> void:
	for i in range(PASS_FROM, EMOTES.size()):
		var have := ids.has(EMOTES[i])
		_buttons[i].disabled = not have
		_buttons[i].text = tr(LABELS[i]) if have else tr("EMOTE_PASS_ONLY")
		_locks[i].visible = not have


func lock_icon(i: int) -> TextureRect:
	return _locks[i]


func emote_button(i: int) -> Button:
	return _buttons[i]
