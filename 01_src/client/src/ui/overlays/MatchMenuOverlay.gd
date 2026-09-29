class_name MatchMenuOverlay
extends Overlay
## 인게임 메뉴 (구현사항 19 §3): 안내(게임은 멈추지 않음), 사운드·진동, 판 나가기.
## 화면 흔들림 (254 §5-1): 진동 줄 오른쪽 반. 바꾸면 shake_changed로 판에 바로 알린다
## 단독 실행(ctx 없음)이면 사운드·진동을 숨긴다. 언어는 로비 설정에서만 바꾼다.

signal leave_pressed
## 화면 흔들림을 바꿨다 (254 §5-1)
signal shake_changed(on: bool)

var ctx: MetaContext
var note_label: Label
var sound_button: Button
var vibration_button: Button
var shake_button: Button
var leave_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 560), Vector2(900, 760), tr("MENU"))
	note_label = UiKit.label(panel, Vector2(30, 120), Vector2(840, 60), 34)
	note_label.text = tr("MENU_NO_PAUSE")
	note_label.add_theme_color_override("font_color", UiTheme.WARN_INK)
	sound_button = UiKit.button(panel, Vector2(30, 220), Vector2(840, 120), "", 38)
	vibration_button = UiKit.button(panel, Vector2(30, 370), Vector2(410, 120), "", 34)
	shake_button = UiKit.button(panel, Vector2(460, 370), Vector2(410, 120), "", 34)
	shake_button.pressed.connect(_toggle.bind("shake"))
	leave_button = UiKit.button(panel, Vector2(30, 580), Vector2(840, 130), tr("LEAVE_MATCH"), 42, "", &"RedButton")
	sound_button.pressed.connect(_toggle.bind("sound"))
	vibration_button.pressed.connect(_toggle.bind("vibration"))
	leave_button.pressed.connect(func() -> void: leave_pressed.emit())
	setup(null)


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	sound_button.visible = ctx != null
	vibration_button.visible = ctx != null
	shake_button.visible = ctx != null
	refresh()


func refresh() -> void:
	if ctx == null:
		return
	var s := ctx.profile.settings
	sound_button.text = "%s: %s" % [tr("SOUND"), tr("ON" if s.get("sound", true) else "OFF")]
	vibration_button.text = "%s: %s" % [tr("VIBRATION"), tr("ON" if s.get("vibration", true) else "OFF")]
	shake_button.text = "%s: %s" % [tr("SCREEN_SHAKE"), tr("ON" if s.get("shake", true) else "OFF")]


func _toggle(key: String) -> void:
	ctx.profile.settings[key] = not ctx.profile.settings.get(key, true)
	ctx.save()
	refresh()
	if key == "shake":
		shake_changed.emit(ctx.profile.settings["shake"])
