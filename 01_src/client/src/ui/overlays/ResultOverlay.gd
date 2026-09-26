class_name ResultOverlay
extends Overlay
## 결과 (구현사항 69 §3, 09 §8, 15 §8): 리본(승리 빨강·패배 회색), 둘이 함께/혼자 줄, 사유,
## 줄 칸 셋(도달 웨이브·처치·빠른 보스 처치). 로비에서 연 판이면 보상 칸, 보라 광고 2배, 로비로 버튼이 함께 보인다.

signal retry_pressed
signal lobby_pressed
signal double_pressed

## 줄 칸·보상 칸 색 (스킨에 곱한다, 69 §3)
const ROW := Color("f0d9b5")
const ROW_ICONS: Array[String] = ["wave", "enemy", "fast"]
const ROW_KEYS: Array[String] = ["RESULT_ROW_WAVE", "RESULT_ROW_KILLS", "RESULT_ROW_FAST"]
const RETRY_X := 470.0
const RETRY_X_ALONE := 265.0

var team_icon: TextureRect
var team_label: Label
var reason_label: Label
var stat_rows: Array[Panel] = []
var stat_icons: Array[TextureRect] = []
var stat_names: Array[Label] = []
var stat_values: Array[Label] = []
var reward_row: Panel
var reward_label: Label
var double_button: Button
var retry_button: Button
var lobby_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 380), Vector2(900, 1160), "")
	close_button.visible = false
	ribbon.position.y = -40
	set_ribbon(640, 120, 64, "btn_red")
	team_icon = UiKit.icon_rect(panel, Vector2(290, 110), Vector2(64, 64), "mode_friend")
	team_label = UiKit.label(panel, Vector2(370, 106), Vector2(400, 72), 36)
	reason_label = UiKit.label(panel, Vector2(30, 190), Vector2(840, 60), 36, HORIZONTAL_ALIGNMENT_CENTER)
	reason_label.add_theme_color_override("font_color", UiTheme.DANGER_INK)
	for i in 3:
		var r := _row(Vector2(60, 262 + i * 96), Vector2(780, 84))
		stat_rows.append(r)
		stat_icons.append(UiKit.icon_rect(r, Vector2(16, 10), Vector2(56, 56), ROW_ICONS[i]))
		var n := UiKit.label(r, Vector2(88, 2), Vector2(440, 64), 34)
		n.text = tr(ROW_KEYS[i])
		stat_names.append(n)
		stat_values.append(UiKit.label(r, Vector2(540, 2), Vector2(220, 64), 40, HORIZONTAL_ALIGNMENT_RIGHT))
	reward_row = _row(Vector2(60, 560), Vector2(780, 150))
	# 두 줄(골드·경험치)이 칸 높이 안에 들게 38 (1.1배, 105 §2)
	reward_label = UiKit.label(reward_row, Vector2(20, 4), Vector2(740, 128), 38, HORIZONTAL_ALIGNMENT_CENTER)
	double_button = UiKit.button(panel, Vector2(60, 730), Vector2(780, 130), tr("DOUBLE_AD"), 40, "ad", &"PurpleButton")
	double_button.pressed.connect(func() -> void: double_pressed.emit())
	lobby_button = UiKit.button(panel, Vector2(60, 890), Vector2(370, 160), tr("TO_LOBBY"), 38, "home", &"", UiButton.ICON_TOP)
	lobby_button.pressed.connect(func() -> void:
		visible = false
		lobby_pressed.emit())
	retry_button = UiKit.button(panel, Vector2(RETRY_X, 890), Vector2(370, 160), tr("RETRY"), 38, "retry", &"PrimaryButton", UiButton.ICON_TOP)
	retry_button.pressed.connect(func() -> void:
		visible = false
		retry_pressed.emit())
	show_reward(null)


## 크림 줄 칸 (글자는 진한 남색)
func _row(pos: Vector2, sz: Vector2) -> Panel:
	var r := UiKit.panel(panel, pos, sz, UiTheme.WINDOW)
	var sb := UiTheme.kit_box("panel_cream", ROW)
	if sb is StyleBoxTexture:
		sb.modulate_color = ROW
	r.add_theme_stylebox_override("panel", sb)
	return r


## solo = 혼자 하기 판 (로봇 하나). 판 기록은 사람별로 나뉘지 않아 둘이 함께 센 수를 보인다 (69 §1)
func show_outcome(state: MatchState, kills: int, solo: bool = false) -> void:
	var O := SimConst.Outcome
	var win := state.outcome == O.WIN
	set_ribbon(640, 120, 64, "btn_red" if win else "btn_grey")
	set_title(tr("RESULT_WIN") if win else tr("RESULT_LOSE"))
	team_icon.texture = UiKit.icon("mode_solo" if solo else "mode_friend")
	team_label.text = tr("RESULT_TEAM_SOLO" if solo else "RESULT_TEAM_COOP")
	_show_reason(state)
	var vals := [state.wave.number, kills, state.fast_boss_kills]
	for i in 3:
		stat_names[i].text = tr(ROW_KEYS[i])
		stat_values[i].text = str(vals[i])
	open()


func _show_reason(state: MatchState) -> void:
	var O := SimConst.Outcome
	match state.outcome:
		O.LOSE_COUNTER:
			reason_label.text = tr("REASON_COUNTER")
		O.LOSE_BOSS_TIMEOUT:
			reason_label.text = tr("REASON_BOSS_TIMEOUT")
		_:
			reason_label.text = ""


## 보상 문맥. null이면(단독 실행) 보상 줄·2배·로비로를 숨긴다. waiting = 광고 결과를 기다리는 중
func show_reward(m: ResultRewardModel, waiting: bool = false) -> void:
	reward_row.visible = m != null
	double_button.visible = m != null
	lobby_button.visible = m != null
	retry_button.position.x = RETRY_X if m != null else RETRY_X_ALONE
	lobby_button.disabled = waiting
	retry_button.disabled = waiting
	if m == null:
		return
	if m.pending:
		reward_label.text = tr("REWARD_PENDING")
	elif m.failed:
		reward_label.text = tr("REWARD_FAILED")
	else:
		var gold: int = m.reward["gold"] + m.extra_gold()
		# 189 §2-1: 하루 첫 판 보너스가 들었으면 따로 알린다 (옛 서버 답은 bonus_xp 없음 = 0)
		var bonus: int = m.reward.get("bonus_xp", 0)
		var xp_line := tr("REWARD_XP_FIRST").format({"n": m.reward["xp"], "b": bonus}) if bonus > 0 \
				else tr("REWARD_XP").format({"n": m.reward["xp"]})
		reward_label.text = tr("REWARD_GOLD").format({"n": gold}) + "\n" + xp_line
	UiKit.fit_wrap(reward_label, 38, 128)  # 두 줄이 보상 칸 안 (107 §1)
	double_button.disabled = waiting or not m.can_double()
	double_button.text = tr("DOUBLED") if m.doubled else tr("DOUBLE_AD")


## 결과 화면은 바깥을 눌러도 닫히지 않는다.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
