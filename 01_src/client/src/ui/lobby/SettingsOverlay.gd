class_name SettingsOverlay
extends Overlay
## 설정 (구현사항 15 §5): 언어(자동/한국어/English/日本語), 사운드, 진동. 값은 프로필에 저장.
## 라이선스 버튼 (구현사항 41 §4a), 패치노트 버튼 (179 §4)

## 언어가 바뀌었다 (화면을 다시 만든다)
signal locale_changed
## 라이선스 화면을 열어 달라
signal license_requested
## 패치노트를 열어 달라 (179 §4)
signal patch_notes_requested

const LOCALE_NAMES := {"": "LANG_AUTO", "ko": "한국어", "en": "English", "ja": "日本語"}

var ctx: MetaContext
## "" | "ko" | "en" | "ja" → Button
var locale_buttons := {}
var sound_button: Button
var vibration_button: Button
var license_button: Button
var patch_notes_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 400), Vector2(900, 1070), tr("SETTINGS"))
	var l := UiKit.label(panel, Vector2(30, 130), Vector2(840, 60), 38)
	l.text = tr("LANGUAGE")
	var i := 0
	for k: String in LOCALE_NAMES:
		var b := UiKit.button(panel, Vector2(30 + (i % 2) * 425, 210 + (i / 2) * 130), Vector2(410, 110), tr(LOCALE_NAMES[k]), 38)
		b.toggle_mode = true
		b.pressed.connect(_set_locale.bind(k))
		locale_buttons[k] = b
		i += 1
	sound_button = UiKit.button(panel, Vector2(30, 540), Vector2(840, 120), "", 38)
	vibration_button = UiKit.button(panel, Vector2(30, 690), Vector2(840, 120), "", 38)
	sound_button.pressed.connect(_toggle.bind("sound"))
	vibration_button.pressed.connect(_toggle.bind("vibration"))
	patch_notes_button = UiKit.button(panel, Vector2(30, 840), Vector2(840, 90), tr("PATCH_NOTES"), 34)
	patch_notes_button.pressed.connect(func() -> void: patch_notes_requested.emit())
	license_button = UiKit.button(panel, Vector2(30, 950), Vector2(840, 90), tr("LICENSES"), 34)
	license_button.pressed.connect(func() -> void: license_requested.emit())
	refresh()


func refresh() -> void:
	var s := ctx.profile.settings
	for k: String in locale_buttons:
		locale_buttons[k].set_pressed_no_signal(s.get("locale", "") == k)
	sound_button.text = "%s: %s" % [tr("SOUND"), tr("ON" if s.get("sound", true) else "OFF")]
	vibration_button.text = "%s: %s" % [tr("VIBRATION"), tr("ON" if s.get("vibration", true) else "OFF")]


func _set_locale(k: String) -> void:
	ctx.profile.settings["locale"] = k
	ctx.save()
	refresh()
	locale_changed.emit()


func _toggle(key: String) -> void:
	ctx.profile.settings[key] = not ctx.profile.settings.get(key, true)
	ctx.save()
	refresh()
