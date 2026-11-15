class_name BattleTab
extends Control
## 전투 탭 = 전투 대기 화면 (구현사항 65): 가운데 공장 무대 (난이도 알약은 첫 버전에서 뺌, 113 §2),
## 큰 "바로 시작!"(혼자 하기) 버튼, 그 아래 랜덤 매칭·친구 초대 (332). 아래 묶음은 탭 아래에 붙는다.
## 큰 버튼 바로 위에 다음 웨이브 돌파 보상 알약 (335 §3-3).
## 랜덤·친구 줄 아래 넓은 "오늘의 도전" 버튼 (340 §6) — 보일 때만 아래 묶음이 그만큼 위로 올라간다.

signal mode_pressed(mode: String)
## 메시지 함·패치노트 버튼 (179 §4)
signal mail_pressed
signal notes_pressed
## 출석 버튼 (217 §5)
signal attendance_pressed
## 위 내 이름표를 눌렀다 (이름 바꾸기 창, 272)
signal nickname_pressed
## 돌파 보상 알약을 눌렀다 (335 §3-3)
signal milestone_pressed
## 오늘의 도전 버튼을 눌렀다 (340 §6)
signal daily_pressed

const HERO_PATH := "res://assets/sprites/bg/battle_hero.png"
const HERO_SCALE := 4.0
## 그림 자리 계산의 위쪽 (113 §2: 난이도 알약을 빼서 위 여백만)
const HERO_TOP := 24.0
## 탭 아래에서 아래 묶음 위까지 (65 §2, 카운터 한도·배속 말풍선은 뺌. 335: 돌파 알약만큼 450 → 548)
const BOTTOM_GROUP := 548.0
## 탭 아래에서 시작 버튼 위까지
const SOLO_FROM_BOTTOM := 450.0
## 돌파 보상 알약 (335 §3-3): 시작 버튼 바로 위
const PILL_SIZE := Vector2(960, 84)
## 랜덤·친구 줄 높이 (107 §1: 160 → 190)
const ROW_H := 190.0
## 랜덤·친구 버튼 폭 (332 §1: 같은 크기 둘, 간격 20)
const ROW_W := 470.0
## 왼쪽 위 세로 아이콘 버튼 (179 §4): 공장 그림(x 156부터) 왼쪽 빈자리
const SIDE_POS := Vector2(16, 16)
const SIDE_SIZE := Vector2(130, 110)
const SIDE_GAP := 16.0
const BADGE := 52.0
const DOT := 36.0
## 오늘의 도전 버튼 (340 §6): 랜덤·친구 줄 아래, 시작 버튼과 같은 폭. 보이면 아래 묶음이 DAILY_H + DAILY_GAP 위로
const DAILY_H := 130.0
const DAILY_GAP := 20.0
## 버튼 오른쪽 상태 알약 (오늘 기록·확인 중·무료 1회). 글자 칸은 그만큼 왼쪽에서 끝난다
const DAILY_TAG := Vector2(290, 66)
const DAILY_TAG_RIGHT := 26.0
## 위 가운데 내 이름표 (272 바뀜): 왼쪽 아이콘 줄(x 146까지) 오른쪽
const NICK_POS := Vector2(170, 16)
const NICK_SIZE := Vector2(740, 96)

var ctx: MetaContext
## 공장 그림 (없으면 null)
var hero: TextureRect
## 무대 움직임 (71 §3, 조각이 없으면 null)
var hero_motion: HeroMotion
## 무대 아래 이름 간판 (167 §2, 그림이 없으면 null)
var fab_sign: FabSign
var solo_button: Button
var random_button: Button
var friend_button: Button
var mail_button: Button
var notes_button: Button
var attendance_button: Button
## 오늘 출석을 받을 수 있으면 빨간 점
var attendance_dot: Panel
## 받을 우편 수 빨간 동그라미 (0이면 숨김)
var mail_badge: Panel
var mail_badge_label: Label
## 내 닉네임 (누르면 바꾸기 창)
var nick_button: Button
var nick_tag: NameTag
## 다음 돌파 보상 알약 (335 §3-3): 왼쪽 "다음 돌파 보상 · N웨이브", 오른쪽 그 보상
var milestone_button: Button
var milestone_label: Label
var milestone_sum: Label
## 오늘의 도전 (340 §6): 서버에 붙었고 튜토리얼을 마쳤을 때만 보인다
var daily_button: Button
var daily_tag: Panel
var daily_tag_label: Label
## 오늘 무료 판이 남았으면 빨간 점
var daily_dot: Panel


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
	# 무대 아래 "반짝 팹" 간판 (167 §2)
	fab_sign = FabSign.make()
	if fab_sign != null:
		add_child(fab_sign)
	# 솔로 먼저 (332 §1, 65 §1 바뀜): 가장 큰 버튼 = 혼자 하기, 그 아래 협동 둘
	solo_button = UiKit.button(self, Vector2(60, 0), Vector2(960, 220), tr("PLAY_NOW"), 64, "mode_solo", &"PrimaryButton")
	# 혼자 아이콘은 32칸 안 여백이 커서 (105 §4) 큰 버튼에서는 4배로 그려 크기를 맞춘다
	(solo_button as UiButton).icon_px = 128
	random_button = UiKit.button(self, Vector2(60, 0), Vector2(ROW_W, ROW_H), tr("MODE_RANDOM"), 44, "mode_random", &"OrangeButton")
	friend_button = UiKit.button(self, Vector2(60 + ROW_W + 20, 0), Vector2(ROW_W, ROW_H), tr("MODE_FRIEND"), 44, "mode_friend", &"")
	# 아래 줄 아이콘은 64로 고정 — 긴 글자(영어·일본어)는 아이콘 대신 글자가 줄어든다
	for b: UiButton in [random_button, friend_button]:
		b.icon_px = 64
	solo_button.pressed.connect(func() -> void: mode_pressed.emit("solo"))
	random_button.pressed.connect(func() -> void: mode_pressed.emit("random"))
	friend_button.pressed.connect(func() -> void: mode_pressed.emit("friend"))
	mail_button = UiKit.icon_button(self, SIDE_POS, SIDE_SIZE, "mail")
	mail_button.tooltip_text = tr("MAILBOX")
	mail_button.pressed.connect(func() -> void: mail_pressed.emit())
	notes_button = UiKit.icon_button(self, SIDE_POS + Vector2(0, SIDE_SIZE.y + SIDE_GAP), SIDE_SIZE, "notes")
	notes_button.tooltip_text = tr("PATCH_NOTES")
	notes_button.pressed.connect(func() -> void: notes_pressed.emit())
	attendance_button = UiKit.icon_button(self, SIDE_POS + Vector2(0, 2 * (SIDE_SIZE.y + SIDE_GAP)), SIDE_SIZE, "calendar")
	attendance_button.tooltip_text = tr("ATTENDANCE")
	attendance_button.pressed.connect(func() -> void: attendance_pressed.emit())
	attendance_dot = UiKit.panel(attendance_button, Vector2(SIDE_SIZE.x - DOT + 6, -8), Vector2(DOT, DOT), Color(0.9, 0.2, 0.25))
	attendance_dot.add_theme_stylebox_override("panel", _round(DOT))
	attendance_dot.visible = false
	mail_badge = UiKit.panel(mail_button, Vector2(SIDE_SIZE.x - BADGE + 10, -12), Vector2(BADGE, BADGE), Color(0.9, 0.2, 0.25))
	mail_badge.add_theme_stylebox_override("panel", _round(BADGE))
	mail_badge_label = UiKit.label(mail_badge, Vector2.ZERO, Vector2(BADGE, BADGE), 26, HORIZONTAL_ALIGNMENT_CENTER)
	mail_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mail_badge_label.add_theme_color_override("font_color", Color.WHITE)
	set_mail_count(ctx.mails.size() if ctx != null else 0)
	_build_nick()
	_build_milestone()
	_build_daily()
	size = Vector2(1080, 1580)
	_layout()
	resized.connect(_layout)


## 아래 묶음은 탭 아래(H)에 붙이고, 그림은 위 여백과 시작 버튼 사이 가운데 (65 §2)
## 오늘의 도전 버튼이 보이면 그 아래에 두고 나머지 아래 묶음을 그만큼 올린다 (340 §6)
func _layout() -> void:
	var h := size.y
	var up := DAILY_H + DAILY_GAP if daily_button.visible else 0.0
	if hero != null:
		hero.position = Vector2(floorf((1080 - hero.size.x) / 2), HERO_TOP + floorf((h - BOTTOM_GROUP - up - HERO_TOP - hero.size.y) / 2))
	if fab_sign != null:
		var sign_y := hero.position.y + hero.size.y - FabSign.OVERLAP if hero != null else HERO_TOP
		fab_sign.position = Vector2(floorf((1080 - fab_sign.size.x) / 2), sign_y)
	solo_button.position.y = h - SOLO_FROM_BOTTOM - up
	milestone_button.position.y = h - BOTTOM_GROUP - up
	random_button.position.y = h - ROW_H - 20 - up
	friend_button.position.y = h - ROW_H - 20 - up
	daily_button.position.y = h - DAILY_H - 20


func _build_nick() -> void:
	nick_button = Button.new()
	nick_button.position = NICK_POS
	nick_button.size = NICK_SIZE
	nick_button.focus_mode = Control.FOCUS_NONE
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = NicknameOverlay.PREVIEW_BG.darkened(0.08 if st == "pressed" else 0.0)
		sb.border_color = NicknameOverlay.PREVIEW_EDGE
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(int(NICK_SIZE.y / 2))
		nick_button.add_theme_stylebox_override(st, sb)
	add_child(nick_button)
	UiKit.icon_rect(nick_button, Vector2(20, (NICK_SIZE.y - 64) / 2.0), Vector2(64, 64), "partner")
	nick_tag = NameTag.make(nick_button, Vector2(96, 0), Vector2(NICK_SIZE.x - 130, NICK_SIZE.y), 40, false)
	# 로비 테마의 기본 글자는 밝다 — 크림 바탕 위는 짙은 글자
	for l: Label in [nick_tag.name_label, nick_tag.num_label]:
		l.add_theme_color_override("font_color", UiTheme.INK)
		l.add_theme_constant_override("outline_size", 0)
	nick_button.pressed.connect(func() -> void: nickname_pressed.emit())
	refresh_nickname()


func _build_milestone() -> void:
	milestone_button = Button.new()
	milestone_button.position = Vector2(60, 0)
	milestone_button.size = PILL_SIZE
	milestone_button.focus_mode = Control.FOCUS_NONE
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = NicknameOverlay.PREVIEW_BG.darkened(0.08 if st == "pressed" else 0.0)
		sb.border_color = NicknameOverlay.PREVIEW_EDGE
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(int(PILL_SIZE.y / 2))
		milestone_button.add_theme_stylebox_override(st, sb)
	add_child(milestone_button)
	UiKit.icon_rect(milestone_button, Vector2(24, (PILL_SIZE.y - 56) / 2.0), Vector2(56, 56), "wave")
	milestone_label = UiKit.label(milestone_button, Vector2(96, 0), Vector2(470, PILL_SIZE.y), 34)
	milestone_sum = UiKit.label(milestone_button, Vector2(574, 0), Vector2(PILL_SIZE.x - 574 - 30, PILL_SIZE.y), 30, HORIZONTAL_ALIGNMENT_RIGHT)
	# 크림 바탕 위는 짙은 글자 (이름표와 같게)
	for l: Label in [milestone_label, milestone_sum]:
		l.theme_type_variation = &""
		l.add_theme_constant_override("outline_size", 0)
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 0)
	milestone_label.add_theme_color_override("font_color", UiTheme.INK)
	milestone_sum.add_theme_color_override("font_color", UiTheme.WARN_INK)
	milestone_button.pressed.connect(func() -> void: milestone_pressed.emit())
	refresh_milestone()


## 다음 돌파 보상을 다시 그린다 (335 §3-3: 프로필이 바뀐 뒤). 표가 없으면(옛 데이터) 숨긴다
func refresh_milestone() -> void:
	if milestone_button == null or ctx == null:
		return
	milestone_button.visible = not MatchRewards.milestones(ctx.meta).is_empty()
	var next := MatchRewards.next_milestone(ctx.meta, ctx.profile.milestone_wave)
	if next.is_empty():
		milestone_label.text = tr("MILESTONE_ALL_DONE")
		milestone_sum.text = ""
	else:
		milestone_label.text = tr("MILESTONE_NEXT_LOBBY").format({"w": int(next["wave"])})
		milestone_sum.text = LobbyModel.milestone_sum_text(MatchRewards.milestone_summary([next]))
	UiKit.fit(milestone_label, 34)
	UiKit.fit(milestone_sum, 30)


## 오늘의 도전 버튼 (340 §6): 보라 젤리 + 트로피, 글자는 왼쪽 칸 가운데, 오른쪽 짙은 상태 알약
func _build_daily() -> void:
	daily_button = UiKit.button(self, Vector2(60, 0), Vector2(960, DAILY_H), tr("DAILY_TITLE"), 44, DailyModel.TROPHY, &"PurpleButton")
	(daily_button as UiButton).icon_px = 64
	daily_button.name = "DailyButton"
	var right := DAILY_TAG.x + DAILY_TAG_RIGHT
	UiKit.reserve_right(daily_button, "PurpleButton", right)
	var sb := daily_button.get_theme_stylebox(&"normal")
	var face := DAILY_H - sb.content_margin_top - sb.content_margin_bottom
	daily_tag = UiKit.panel(daily_button, Vector2(960 - right, sb.content_margin_top + floorf((face - DAILY_TAG.y) / 2.0)),
		DAILY_TAG, Color.BLACK)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.16, 0.05, 0.26, 0.55)
	box.set_corner_radius_all(int(DAILY_TAG.y / 2))
	daily_tag.add_theme_stylebox_override("panel", box)
	daily_tag_label = MetalPill.label(daily_tag, Vector2(12, 0), DAILY_TAG - Vector2(24, 0), 28, HORIZONTAL_ALIGNMENT_CENTER)
	daily_dot = UiKit.panel(daily_button, Vector2(960 - DOT + 6, -8), Vector2(DOT, DOT), Color(0.9, 0.2, 0.25))
	daily_dot.add_theme_stylebox_override("panel", _round(DOT))
	daily_button.pressed.connect(func() -> void: daily_pressed.emit())
	refresh_daily()


## 오늘의 도전 버튼을 다시 그린다 (340 §6): 보이나, 상태 글자 (오늘 기록 → 확인 중 → 무료 1회), 무료 판 빨간 점.
## 보임이 바뀌면 아래 묶음을 다시 놓는다
func refresh_daily() -> void:
	if daily_button == null or ctx == null:
		return
	var show := ctx.daily_visible()
	var free := ctx.daily_free_left()
	daily_tag_label.text = DailyModel.status_text(ctx.daily, free)
	UiKit.fit(daily_tag_label, 28)
	daily_tag.visible = daily_tag_label.text != ""
	daily_dot.visible = free
	if daily_button.visible != show:
		daily_button.visible = show
		_layout()


## 내 닉네임을 다시 그린다 (바꾼 뒤·프로필이 바뀐 뒤)
func refresh_nickname() -> void:
	if nick_tag != null and ctx != null:
		nick_tag.set_nick(ctx.profile.nickname, "-")


## 무대를 진행한다 (로비가 전투 탭이 보일 때만 부른다, 71 §3). 웨이퍼는 위 재화 줄로 옮겼다 (149 §6)
func advance(delta: float) -> void:
	if hero_motion != null:
		hero_motion.advance(delta)
	if fab_sign != null:
		fab_sign.advance(delta)


## 흰 테두리 빨간 동그라미 (우편 배지·출석 점)
static func _round(d: float) -> StyleBoxFlat:
	var round := StyleBoxFlat.new()
	round.bg_color = Color(0.9, 0.2, 0.25)
	round.set_corner_radius_all(int(d / 2))
	round.border_color = Color.WHITE
	round.set_border_width_all(3)
	return round


func set_attendance_dot(on: bool) -> void:
	attendance_dot.visible = on


## 받을 우편 수 배지 (99 넘으면 99+)
func set_mail_count(n: int) -> void:
	mail_badge.visible = n > 0
	mail_badge_label.text = "99+" if n > 99 else str(n)
	UiKit.fit(mail_badge_label, 26)
