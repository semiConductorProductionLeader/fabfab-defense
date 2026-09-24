class_name EmotePicker
extends Overlay
## 이모트 6종 (구현사항 09 §8). 번호가 Cmd.EMOTE의 a 값이다.

signal picked(emote: int)

const EMOTES := ["👍", "🙏", "⬆️", "⏩", "😅", "🎉"]

var _buttons: Array[Button] = []


func _init() -> void:
	super()
	build_panel(Vector2(90, 1180), Vector2(900, 380), tr("EMOTE"))
	for i in EMOTES.size():
		var b := UiKit.button(panel, Vector2(30 + i * 142, 150), Vector2(130, 130), EMOTES[i], 64)
		b.pressed.connect(func() -> void:
			picked.emit(i)
			close())
		_buttons.append(b)


func emote_button(i: int) -> Button:
	return _buttons[i]
