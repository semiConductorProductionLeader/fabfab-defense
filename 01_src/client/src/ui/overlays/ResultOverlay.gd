class_name ResultOverlay
extends Overlay
## 결과 (구현사항 09 §8, 15 §8): 승리/패배, 사유, 도달 웨이브, 처치 수, 빠른 보스 처치 수.
## 로비에서 연 판이면 보상 줄, 광고 2배, 로비로 버튼이 함께 보인다.

signal retry_pressed
signal lobby_pressed
signal double_pressed

var reason_label: Label
var stats_label: Label
var reward_label: Label
var double_button: Button
var retry_button: Button
var lobby_button: Button


func _init() -> void:
	super()
	build_panel(Vector2(90, 380), Vector2(900, 1160), "")
	close_button.visible = false
	title_label.size = Vector2(840, 120)
	title_label.add_theme_font_size_override("font_size", 80)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.position = Vector2(30, 40)
	reason_label = UiKit.label(panel, Vector2(30, 180), Vector2(840, 80), 40, HORIZONTAL_ALIGNMENT_CENTER)
	stats_label = UiKit.label(panel, Vector2(30, 280), Vector2(840, 260), 38, HORIZONTAL_ALIGNMENT_CENTER)
	reward_label = UiKit.label(panel, Vector2(30, 560), Vector2(840, 150), 42, HORIZONTAL_ALIGNMENT_CENTER)
	double_button = UiKit.button(panel, Vector2(170, 740), Vector2(560, 120), tr("DOUBLE_AD"), 40)
	double_button.pressed.connect(func() -> void: double_pressed.emit())
	lobby_button = UiKit.button(panel, Vector2(60, 960), Vector2(370, 120), tr("TO_LOBBY"), 42)
	lobby_button.pressed.connect(func() -> void:
		visible = false
		lobby_pressed.emit())
	retry_button = UiKit.button(panel, Vector2(470, 960), Vector2(370, 120), tr("RETRY"), 42)
	retry_button.pressed.connect(func() -> void:
		visible = false
		retry_pressed.emit())
	show_reward(null)


## forfeited = 인게임 메뉴에서 포기 (Sim 결과는 NONE, 구현사항 19 §4)
func show_outcome(state: MatchState, kills: int, forfeited: bool = false) -> void:
	var O := SimConst.Outcome
	title_label.text = tr("RESULT_WIN") if state.outcome == O.WIN and not forfeited else tr("RESULT_LOSE")
	if forfeited:
		reason_label.text = tr("REASON_FORFEIT")
	else:
		_show_reason(state)
	var lines: Array[String] = [
		tr("RESULT_WAVE").format({"n": state.wave.number}),
		tr("RESULT_KILLS").format({"n": kills}),
		tr("RESULT_FAST").format({"n": state.fast_boss_kills}),
	]
	stats_label.text = "\n".join(lines)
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
	reward_label.visible = m != null
	double_button.visible = m != null
	lobby_button.visible = m != null
	retry_button.position.x = 470 if m != null else 250
	lobby_button.disabled = waiting
	retry_button.disabled = waiting
	if m == null:
		return
	var gold: int = m.reward["gold"] + m.extra_gold()
	reward_label.text = tr("REWARD_GOLD").format({"n": gold}) + "\n" + tr("REWARD_XP").format({"n": m.reward["xp"]})
	double_button.disabled = waiting or not m.can_double()
	double_button.text = tr("DOUBLED") if m.doubled else tr("DOUBLE_AD")


## 결과 화면은 바깥을 눌러도 닫히지 않는다.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()
