class_name BattleTab
extends Control
## 전투 탭 = 전투 대기 화면 (구현사항 65): 위 난이도 알약, 가운데 공장 무대, 정보 말풍선,
## 큰 "같이 하기!"(랜덤 매칭) 버튼, 그 아래 친구 초대·혼자 하기. 아래 묶음은 탭 아래에 붙는다.

signal mode_pressed(mode: String)

const HERO_PATH := "res://assets/sprites/bg/battle_hero.png"
const HERO_SCALE := 4.0
## 알약 아래 끝 (그림 자리 계산의 위쪽)
const PILL_BOTTOM := 136.0
## 탭 아래에서 말풍선 위까지 (65 §2)
const BOTTOM_GROUP := 560.0

var ctx: MetaContext
## 난이도 알약 (보통·어려움 토글)
var diff_pill: Panel
## 카운터 한도·최대 배속 말풍선
var info_bubble: Panel
## 공장 그림 (없으면 null)
var hero: TextureRect
## 무대 움직임 (71 §3, 조각이 없으면 null)
var hero_motion: HeroMotion
var normal_button: Button
var hard_button: Button
var counter_label: Label
var speed_label: Label
var solo_button: Button
var random_button: Button
var friend_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	diff_pill = UiKit.panel(self, Vector2(250, 24), Vector2(580, 112), UiTheme.SLOT)
	normal_button = UiKit.button(diff_pill, Vector2(10, 10), Vector2(276, 92), tr("DIFF_NORMAL"), 40)
	hard_button = UiKit.button(diff_pill, Vector2(294, 10), Vector2(276, 92), tr("DIFF_HARD"), 40)
	for b: Button in [normal_button, hard_button]:
		b.toggle_mode = true
	normal_button.pressed.connect(_set_difficulty.bind(0))
	hard_button.pressed.connect(_set_difficulty.bind(1))
	if ResourceLoader.exists(HERO_PATH):
		hero = TextureRect.new()
		hero.texture = load(HERO_PATH)
		hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hero.stretch_mode = TextureRect.STRETCH_SCALE
		hero.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero.size = hero.texture.get_size() * HERO_SCALE
		add_child(hero)
		hero_motion = HeroMotion.attach(hero, HERO_SCALE)
	info_bubble = UiKit.panel(self, Vector2(200, 0), Vector2(680, 120), UiTheme.SLOT)
	counter_label = UiKit.label(info_bubble, Vector2(0, 8), Vector2(680, 52), 32, HORIZONTAL_ALIGNMENT_CENTER)
	speed_label = UiKit.label(info_bubble, Vector2(0, 60), Vector2(680, 52), 32, HORIZONTAL_ALIGNMENT_CENTER)
	# 협동 먼저 (65 §1): 가장 큰 버튼 = 랜덤 매칭
	random_button = UiKit.button(self, Vector2(60, 0), Vector2(960, 220), tr("COOP_START"), 64, "mode_random", &"PrimaryButton")
	friend_button = UiKit.button(self, Vector2(60, 0), Vector2(690, 160), tr("MODE_FRIEND"), 48, "mode_friend", &"OrangeButton")
	solo_button = UiKit.button(self, Vector2(770, 0), Vector2(250, 160), tr("MODE_SOLO"), 32, "mode_solo", &"",
			UiButton.ICON_TOP)
	solo_button.pressed.connect(func() -> void: mode_pressed.emit("solo"))
	random_button.pressed.connect(func() -> void: mode_pressed.emit("random"))
	friend_button.pressed.connect(func() -> void: mode_pressed.emit("friend"))
	size = Vector2(1080, 1580)
	_layout()
	resized.connect(_layout)
	refresh()


## 아래 묶음은 탭 아래(H)에 붙이고, 그림은 알약과 말풍선 사이 가운데 (65 §2)
func _layout() -> void:
	var h := size.y
	if hero != null:
		hero.position = Vector2(floorf((1080 - hero.size.x) / 2), PILL_BOTTOM + floorf((h - BOTTOM_GROUP - PILL_BOTTOM - hero.size.y) / 2))
	info_bubble.position.y = h - BOTTOM_GROUP
	random_button.position.y = h - 420
	friend_button.position.y = h - 180
	solo_button.position.y = h - 180


## 무대를 진행한다 (로비가 전투 탭이 보일 때만 부른다, 71 §3)
func advance(delta: float) -> void:
	if hero_motion != null:
		hero_motion.advance(delta)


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
