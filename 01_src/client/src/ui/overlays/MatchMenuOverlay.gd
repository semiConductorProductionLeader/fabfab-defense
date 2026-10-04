class_name MatchMenuOverlay
extends Overlay
## 인게임 메뉴 (구현사항 19 §3): 안내(게임은 멈추지 않음), 효과음·배경음 크기, 진동, 판 나가기.
## 소리 크기 (19 §3 바뀜 1): 로비 설정과 같은 슬라이더 두 줄 (VolumeRow) — 판 안에서 바로 버스에 들어간다
## 화면 흔들림 (254 §5-1): 진동 줄 오른쪽 반. 바꾸면 shake_changed로 판에 바로 알린다
## 슬롯 연출 건너뛰기 (299 §4): 진동 줄 아래 한 줄. 바꾸면 slot_skip_changed로 판에 바로 알린다
## 단독 실행(ctx 없음)이면 소리 크기·진동·흔들림을 숨긴다. 언어는 로비 설정에서만 바꾼다.

signal leave_pressed
## 화면 흔들림을 바꿨다 (254 §5-1)
signal shake_changed(on: bool)
## 슬롯 연출 건너뛰기를 바꿨다 (299 §2)
signal slot_skip_changed(on: bool)

var ctx: MetaContext
var note_label: Label
var sfx_row: VolumeRow
var bgm_row: VolumeRow
var vibration_button: Button
var shake_button: Button
var slot_skip_button: Button
var leave_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 500), Vector2(900, 880), tr("MENU"))
	note_label = UiKit.label(panel, Vector2(30, 120), Vector2(840, 60), 34)
	note_label.text = tr("MENU_NO_PAUSE")
	note_label.add_theme_color_override("font_color", UiTheme.WARN_INK)
	sfx_row = VolumeRow.new("sfx_volume")
	sfx_row.position = Vector2(30, 200)
	panel.add_child(sfx_row)
	bgm_row = VolumeRow.new("bgm_volume")
	bgm_row.position = Vector2(30, 320)
	panel.add_child(bgm_row)
	vibration_button = UiKit.button(panel, Vector2(30, 440), Vector2(410, 110), "", 34)
	shake_button = UiKit.button(panel, Vector2(460, 440), Vector2(410, 110), "", 34)
	shake_button.pressed.connect(_toggle.bind("shake"))
	slot_skip_button = UiKit.button(panel, Vector2(30, 570), Vector2(840, 110), "", 34)
	slot_skip_button.pressed.connect(_toggle.bind("slot_skip"))
	leave_button = UiKit.button(panel, Vector2(30, 700), Vector2(840, 130), tr("LEAVE_MATCH"), 42, "", &"RedButton")
	vibration_button.pressed.connect(_toggle.bind("vibration"))
	leave_button.pressed.connect(func() -> void: leave_pressed.emit())
	setup(null)


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	sfx_row.visible = ctx != null
	bgm_row.visible = ctx != null
	sfx_row.setup(ctx)
	bgm_row.setup(ctx)
	vibration_button.visible = ctx != null
	shake_button.visible = ctx != null
	slot_skip_button.visible = ctx != null
	refresh()


func refresh() -> void:
	if ctx == null:
		return
	var s := ctx.profile.settings
	sfx_row.refresh()
	bgm_row.refresh()
	vibration_button.text = "%s: %s" % [tr("VIBRATION"), tr("ON" if s.get("vibration", true) else "OFF")]
	shake_button.text = "%s: %s" % [tr("SCREEN_SHAKE"), tr("ON" if s.get("shake", true) else "OFF")]
	slot_skip_button.text = "%s: %s" % [tr("SLOT_SKIP"), tr("ON" if s.get("slot_skip", false) else "OFF")]


func _toggle(key: String) -> void:
	ctx.profile.settings[key] = not ctx.profile.settings.get(key, Profile.setting_default(key))
	ctx.save()
	refresh()
	if key == "shake":
		shake_changed.emit(ctx.profile.settings["shake"])
	elif key == "slot_skip":
		slot_skip_changed.emit(ctx.profile.settings["slot_skip"])
