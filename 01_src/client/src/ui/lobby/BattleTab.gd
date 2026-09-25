class_name BattleTab
extends Control
## 전투 탭 (구현사항 15 §5, 43 §3-3): 정보 카드(난이도, 카운터 한도, 배속 권한), 공장 그림, 모드 버튼 3개.

signal mode_pressed(mode: String)

const HERO_PATH := "res://assets/sprites/bg/battle_hero.png"
const HERO_SCALE := 3.0

var ctx: MetaContext
var info_card: Panel
## 공장 그림 (없으면 null)
var hero: TextureRect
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
	info_card = UiKit.panel(self, Vector2(40, 30), Vector2(1000, 470), UiTheme.CARD)
	var t := UiKit.label(info_card, Vector2(30, 20), Vector2(940, 70), 44)
	t.text = tr("DIFFICULTY")
	normal_button = UiKit.button(info_card, Vector2(30, 100), Vector2(460, 120), tr("DIFF_NORMAL"), 44)
	hard_button = UiKit.button(info_card, Vector2(510, 100), Vector2(460, 120), tr("DIFF_HARD"), 44)
	for b: Button in [normal_button, hard_button]:
		b.toggle_mode = true
	normal_button.pressed.connect(_set_difficulty.bind(0))
	hard_button.pressed.connect(_set_difficulty.bind(1))
	counter_label = UiKit.label(info_card, Vector2(30, 240), Vector2(940, 60), 40)
	var note := UiKit.label(info_card, Vector2(30, 305), Vector2(940, 55), 30)
	note.text = tr("COUNTER_COOP_NOTE")
	speed_label = UiKit.label(info_card, Vector2(30, 370), Vector2(940, 60), 40)
	if ResourceLoader.exists(HERO_PATH):
		hero = TextureRect.new()
		hero.texture = load(HERO_PATH)
		hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero.stretch_mode = TextureRect.STRETCH_SCALE
		hero.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero.size = hero.texture.get_size() * HERO_SCALE
		hero.position = Vector2((1080 - hero.size.x) / 2, 500)
		add_child(hero)
	solo_button = UiKit.button(self, Vector2(140, 990), Vector2(800, 140), tr("MODE_SOLO"), 52, "mode_solo", &"PrimaryButton")
	random_button = UiKit.button(self, Vector2(140, 1150), Vector2(800, 140), tr("MODE_RANDOM"), 52, "mode_random", &"PrimaryButton")
	friend_button = UiKit.button(self, Vector2(140, 1310), Vector2(800, 140), tr("MODE_FRIEND"), 52, "mode_friend", &"PrimaryButton")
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
