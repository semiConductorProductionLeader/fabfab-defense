class_name BattleTab
extends Control
## 전투 탭 = 전투 대기 화면 (구현사항 65): 가운데 공장 무대 (난이도 알약은 첫 버전에서 뺌, 113 §2),
## 큰 "같이 하기!"(랜덤 매칭) 버튼, 그 아래 친구 초대·혼자 하기. 아래 묶음은 탭 아래에 붙는다.

signal mode_pressed(mode: String)

const HERO_PATH := "res://assets/sprites/bg/battle_hero.png"
const HERO_SCALE := 4.0
## 그림 자리 계산의 위쪽 (113 §2: 난이도 알약을 빼서 위 여백만)
const HERO_TOP := 24.0
## 탭 아래에서 시작 버튼 위까지 (65 §2, 카운터 한도·배속 말풍선은 뺌)
const BOTTOM_GROUP := 450.0
## 친구·혼자 줄 높이 (107 §1: 글자 1.3배에 혼자 아이콘 3배 + 글자가 들어가게 160 → 190)
const ROW_H := 190.0

var ctx: MetaContext
## 공장 그림 (없으면 null)
var hero: TextureRect
## 무대 움직임 (71 §3, 조각이 없으면 null)
var hero_motion: HeroMotion
## 무대 아래 이름 간판 (165 §2, 그림이 없으면 null)
var fab_sign: FabSign
var solo_button: Button
var random_button: Button
var friend_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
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
	# 무대 아래 "반짝 팹" 간판 (165 §2)
	fab_sign = FabSign.make()
	if fab_sign != null:
		add_child(fab_sign)
	# 협동 먼저 (65 §1): 가장 큰 버튼 = 랜덤 매칭
	random_button = UiKit.button(self, Vector2(60, 0), Vector2(960, 220), tr("COOP_START"), 64, "mode_random", &"PrimaryButton")
	friend_button = UiKit.button(self, Vector2(60, 0), Vector2(690, ROW_H), tr("MODE_FRIEND"), 48, "mode_friend", &"OrangeButton")
	solo_button = UiKit.button(self, Vector2(770, 0), Vector2(250, ROW_H), tr("MODE_SOLO"), 32, "mode_solo", &"",
			UiButton.ICON_TOP)
	# 아이콘 그림은 32칸 안에 여백을 둬서 (잘려 보이지 않게, 105 §4) 3배로 그려 크기를 맞춘다
	(solo_button as UiButton).icon_px = 96
	solo_button.pressed.connect(func() -> void: mode_pressed.emit("solo"))
	random_button.pressed.connect(func() -> void: mode_pressed.emit("random"))
	friend_button.pressed.connect(func() -> void: mode_pressed.emit("friend"))
	size = Vector2(1080, 1580)
	_layout()
	resized.connect(_layout)


## 아래 묶음은 탭 아래(H)에 붙이고, 그림은 위 여백과 시작 버튼 사이 가운데 (65 §2)
func _layout() -> void:
	var h := size.y
	if hero != null:
		hero.position = Vector2(floorf((1080 - hero.size.x) / 2), HERO_TOP + floorf((h - BOTTOM_GROUP - HERO_TOP - hero.size.y) / 2))
	if fab_sign != null:
		var sign_y := hero.position.y + hero.size.y - FabSign.OVERLAP if hero != null else HERO_TOP
		fab_sign.position = Vector2(floorf((1080 - fab_sign.size.x) / 2), sign_y)
	random_button.position.y = h - BOTTOM_GROUP
	friend_button.position.y = h - ROW_H - 20
	solo_button.position.y = h - ROW_H - 20


## 무대를 진행한다 (로비가 전투 탭이 보일 때만 부른다, 71 §3). 웨이퍼는 위 재화 줄로 옮겼다 (149 §6)
func advance(delta: float) -> void:
	if hero_motion != null:
		hero_motion.advance(delta)
	if fab_sign != null:
		fab_sign.advance(delta)
