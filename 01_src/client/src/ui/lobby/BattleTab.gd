class_name BattleTab
extends Control
## 전투 탭 (구현사항 15 §5): 난이도, 카운터 한도, 배속 권한, 모드 버튼 3개.

signal mode_pressed(mode: String)

var ctx: MetaContext
var normal_button: Button
var hard_button: Button
var counter_label: Label
var speed_label: Label
var solo_button: Button
var random_button: Button
var friend_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	size = Vector2(1080, 1580)
	var t := UiKit.label(self, Vector2(60, 60), Vector2(960, 80), 44)
	t.text = tr("DIFFICULTY")
	normal_button = UiKit.button(self, Vector2(60, 160), Vector2(470, 130), tr("DIFF_NORMAL"), 44)
	hard_button = UiKit.button(self, Vector2(550, 160), Vector2(470, 130), tr("DIFF_HARD"), 44)
	for b: Button in [normal_button, hard_button]:
		b.toggle_mode = true
	normal_button.pressed.connect(_set_difficulty.bind(0))
	hard_button.pressed.connect(_set_difficulty.bind(1))
	counter_label = UiKit.label(self, Vector2(60, 350), Vector2(960, 70), 40)
	var note := UiKit.label(self, Vector2(60, 420), Vector2(960, 60), 30)
	note.text = tr("COUNTER_COOP_NOTE")
	speed_label = UiKit.label(self, Vector2(60, 500), Vector2(960, 70), 40)
	solo_button = UiKit.button(self, Vector2(140, 720), Vector2(800, 170), tr("MODE_SOLO"), 52, "", &"PrimaryButton")
	random_button = UiKit.button(self, Vector2(140, 930), Vector2(800, 170), tr("MODE_RANDOM"), 52, "", &"PrimaryButton")
	friend_button = UiKit.button(self, Vector2(140, 1140), Vector2(800, 170), tr("MODE_FRIEND"), 52, "", &"PrimaryButton")
	solo_button.pressed.connect(func() -> void: mode_pressed.emit("solo"))
	random_button.pressed.connect(func() -> void: mode_pressed.emit("random"))
	friend_button.pressed.connect(func() -> void: mode_pressed.emit("friend"))
	refresh()


func _set_difficulty(d: int) -> void:
	ctx.profile.difficulty = d
	ctx.save()


func refresh() -> void:
	var p := ctx.profile
	normal_button.set_pressed_no_signal(p.difficulty == 0)
	hard_button.set_pressed_no_signal(p.difficulty == 1)
	counter_label.text = tr("COUNTER_LIMIT").format({"n": LobbyModel.counter_limit(p, ctx.meta, ctx.defs)})
	var premium: bool = LobbyModel.pass_summary(p, ctx.meta, ctx.now())["premium"]
	var r := ctx.defs.rules
	speed_label.text = tr("MAX_SPEED").format({"n": r.pass_max_speed if premium else r.free_max_speed})
	if premium:
		speed_label.text += " " + tr("PASS_TAG")
