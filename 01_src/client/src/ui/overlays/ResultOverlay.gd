class_name ResultOverlay
extends Overlay
## 결과 (구현사항 69 §3, 09 §8, 15 §8): 리본(승리 빨강·패배 회색), 둘이 함께/혼자 줄, 사유,
## 줄 칸 셋(도달 웨이브·처치·빠른 보스 처치). 로비에서 연 판이면 보상 칸, 돌파 칸(335), 보라 광고 보상 2배(266),
## 로비로 버튼이 함께 보인다.
## 오늘의 도전 판 (340 §6, show_daily): 혼자 줄 자리에 트로피 + "오늘의 도전 · N웨이브"와 "최고 기록!" 도장,
## 돌파 칸 자리에 오늘 규칙·순위 안내 (오늘의 도전은 돌파 보상이 없다).

signal retry_pressed
signal lobby_pressed
signal double_pressed
## 213 §6: 받은 카드·상자 아이템 보기
signal open_items_pressed

## 줄 칸·보상 칸 색 (스킨에 곱한다, 69 §3)
const ROW := Color("f0d9b5")
const ROW_ICONS: Array[String] = ["wave", "enemy", "fast"]
const ROW_KEYS: Array[String] = ["RESULT_ROW_WAVE", "RESULT_ROW_KILLS", "RESULT_ROW_FAST"]
## 335 §3-2: 다시 하기를 더 크게 (전: 로비로·다시 하기 370씩)
const LOBBY_W := 240.0
const RETRY_W := 520.0
const RETRY_X := 320.0
## 단독 실행(보상 문맥 없음): 다시 하기 하나를 가운데
const RETRY_W_ALONE := 370.0
const RETRY_X_ALONE := 265.0
## 창 (335 §3-2: 돌파 칸만큼 키움 — 전 (90, 335) 900×1250)
const PANEL_POS := Vector2(90, 248)
const PANEL_SIZE := Vector2(900, 1424)
## 돌파 칸 (335 §3-2): 보상 칸 아래
const MILESTONE_Y := 812.0
const MILESTONE_H := 170.0
## 칸 스킨의 아래 턱을 뺀 글자 높이 (보상 칸과 같게 24)
const MILESTONE_INNER := 146.0
const MILESTONE_X := 92.0
const MILESTONE_W := 668.0
## 로비로·다시 하기: 아이콘 64 + 글자 32 가 칸 높이(128)에 들어간다 (195 §1)
const BTN_ICON := 64
const BTN_FONT := 32
## 보상 줄 (195 §2): 아이콘 x, 두 줄의 y
const REWARD_ICON_X := 40.0
## 32px 그림의 두 배 (픽셀이 고르게)
const REWARD_ICON := 64.0
const REWARD_LINE_Y: Array[float] = [6.0, 74.0, 146.0]
## 줄 높이 (글자 38의 최소 높이 69)
const REWARD_LINE_H := 70.0
## 보상 칸 높이 (세 줄, 213 §6)
const REWARD_ROW_H := 240.0
## 213 §6: 칸이 한 줄(90, 열기 버튼 스킨 최소 높이 82 포함) 늘어난 만큼 아래 버튼을 내린다
const DOUBLE_Y := 994.0
## 동료 이름 줄: 그림 64 + 틈 16 + 이름(이 폭까지), 창 가운데 (272 §4-5)
const PARTNER_MAX_W := 680.0
const TEAM_ICON := 64.0
const TEAM_GAP := 16.0
const BTN_Y := 1154.0
const OPEN_W := 190.0
const OPEN_H := 82.0
## "최고 기록!" 도장 (340 §6): 맨 위 줄 오른쪽, 리본 아래. 살짝 기울인다
const STAMP_POS := Vector2(650, 98)
const STAMP_SIZE := Vector2(220, 78)
const STAMP_TILT := -7.0
const STAMP_RED := Color("d83a2e")

var team_icon: TextureRect
var team_label: Label
## 협동 판 동료 닉네임 (272 §4-5). 모르면 숨기고 team_label
var partner_tag: NameTag
var reason_label: Label
var stat_rows: Array[Panel] = []
var stat_icons: Array[TextureRect] = []
var stat_names: Array[Label] = []
var stat_values: Array[Label] = []
var reward_row: Panel
## 기다림·실패 글자 한 줄 (정해진 보상은 아래 아이콘 두 줄, 195 §2)
var reward_label: Label
var reward_gold_icon: TextureRect
var reward_gold_label: Label
var reward_xp_icon: TextureRect
var reward_xp_label: Label
## 셋째 줄: 카드 N장 (+ 첫 승리 상자), 열기 (213 §6)
var reward_cards_icon: TextureRect
var reward_cards_label: Label
var open_items_button: Button
## 확정 전 보상 줄 옆 작은 로딩 (224 §7-1), 광고 2배 서버 답 기다림 (224 §8)
var reward_spinner: BusySpinner
var double_spinner: BusySpinner
var double_button: Button
## 돌파 칸 (335 §3-2): 받은 줄(제목·합)과 다음 줄. 받은 것이 없으면 제목·합 자리에 다음 단계를 쓴다
var milestone_row: Panel
var milestone_title: Label
var milestone_sum: Label
var milestone_next: Label
var retry_button: Button
var lobby_button: Button
## 오늘의 도전 (show_daily): {wave, best, mods}. 보통 판은 {}
var daily := {}
var daily_label: Label
var best_stamp: Panel
var daily_row: Panel
var daily_rules: Label
var daily_hint: Label


func _init() -> void:
	super()
	open_sfx = &""  # 자기 소리 (256 §5: 승리·패배 / 슬롯 돌림)
	build_panel(PANEL_POS, PANEL_SIZE, "")
	close_button.visible = false
	ribbon.position.y = -40
	set_ribbon(640, 120, 64, "btn_red")
	team_icon = UiKit.icon_rect(panel, Vector2(290, 110), Vector2(64, 64), "mode_friend")
	team_label = UiKit.label(panel, Vector2(370, 106), Vector2(400, 72), 36)
	partner_tag = NameTag.make(panel, Vector2(370, 106), Vector2(PARTNER_MAX_W, 72), 36, false, HORIZONTAL_ALIGNMENT_LEFT)
	partner_tag.visible = false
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
	reward_row = _row(Vector2(60, 560), Vector2(780, REWARD_ROW_H))
	# 두 줄(골드·경험치)이 칸 높이 안에 들게 38 (1.1배, 105 §2)
	reward_label = UiKit.label(reward_row, Vector2(20, (REWARD_ROW_H - 128) / 2.0), Vector2(740, 128), 38, HORIZONTAL_ALIGNMENT_CENTER)
	# 195 §2: 골드·패스 경험치 줄 — 아이콘 64 + 글자, 줄 가운데 맞춤
	for i in 2:
		var y := REWARD_LINE_Y[i]
		var ic := UiKit.icon_rect(reward_row, Vector2(REWARD_ICON_X, y + (REWARD_LINE_H - REWARD_ICON) / 2.0), Vector2(REWARD_ICON, REWARD_ICON), "cur_gold" if i == 0 else "tab_pass")
		var lb := UiKit.label(reward_row, Vector2(REWARD_ICON_X + REWARD_ICON + 14, y), Vector2(780 - REWARD_ICON_X - REWARD_ICON - 14 - 20, REWARD_LINE_H), 38)
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if i == 0:
			reward_gold_icon = ic
			reward_gold_label = lb
		else:
			reward_xp_icon = ic
			reward_xp_label = lb
	var cy := REWARD_LINE_Y[2]
	reward_cards_icon = UiKit.icon_rect(reward_row, Vector2(REWARD_ICON_X, cy + (REWARD_LINE_H - REWARD_ICON) / 2.0), Vector2(REWARD_ICON, REWARD_ICON), "card")
	var cx := REWARD_ICON_X + REWARD_ICON + 14
	reward_cards_label = UiKit.label(reward_row, Vector2(cx, cy), Vector2(780 - 20 - OPEN_W - 10 - cx, REWARD_LINE_H), 38)
	reward_cards_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	open_items_button = UiKit.button(reward_row, Vector2(780 - 20 - OPEN_W, cy + (REWARD_LINE_H - OPEN_H) / 2.0), Vector2(OPEN_W, OPEN_H), tr("OPEN_ITEMS"), 32, "", &"PrimaryButton")
	open_items_button.pressed.connect(func() -> void: open_items_pressed.emit())
	reward_spinner = BusySpinner.new(BusySpinner.SMALL)
	reward_spinner.position = Vector2(780 - 20 - BusySpinner.SMALL, REWARD_LINE_Y[0] + (REWARD_LINE_H - BusySpinner.SMALL) / 2.0)
	reward_row.add_child(reward_spinner)
	milestone_row = _row(Vector2(60, MILESTONE_Y), Vector2(780, MILESTONE_H))
	UiKit.icon_rect(milestone_row, Vector2(18, (MILESTONE_INNER - 56) / 2.0), Vector2(56, 56), "wave")
	milestone_title = UiKit.label(milestone_row, Vector2(MILESTONE_X, 6), Vector2(MILESTONE_W, 50), 34)
	milestone_sum = UiKit.label(milestone_row, Vector2(MILESTONE_X, 54), Vector2(MILESTONE_W, 44), 30)
	milestone_next = UiKit.label(milestone_row, Vector2(MILESTONE_X, 98), Vector2(MILESTONE_W, 40), 26)
	milestone_next.add_theme_color_override("font_color", UiTheme.DIM_INK)
	for l: Label in [milestone_title, milestone_sum, milestone_next]:
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_build_daily()
	double_button = UiKit.button(panel, Vector2(60, DOUBLE_Y), Vector2(780, 130), tr("DOUBLE_AD"), 40, "ad", &"PurpleButton")
	double_button.pressed.connect(func() -> void: double_pressed.emit())
	double_spinner = BusySpinner.new(BusySpinner.SMALL)
	double_spinner.position = Vector2(780 - 30 - BusySpinner.SMALL, (130 - BusySpinner.SMALL) / 2.0)
	double_button.add_child(double_spinner)
	lobby_button = UiKit.button(panel, Vector2(60, BTN_Y), Vector2(LOBBY_W, 160), tr("TO_LOBBY"), BTN_FONT, "home", &"", UiButton.ICON_TOP)
	lobby_button.pressed.connect(func() -> void:
		visible = false
		lobby_pressed.emit())
	retry_button = UiKit.button(panel, Vector2(RETRY_X, BTN_Y), Vector2(RETRY_W, 160), tr("RETRY"), BTN_FONT, "retry", &"PrimaryButton", UiButton.ICON_TOP)
	# 글자 높이에 밀려 아이콘이 32로 줄지 않게 64로 고정 (195 §1)
	for b: UiButton in [lobby_button, retry_button]:
		b.icon_px = BTN_ICON
	retry_button.pressed.connect(func() -> void:
		visible = false
		retry_pressed.emit())
	show_reward(null)


## 오늘의 도전 줄·도장·규칙 칸 (340 §6). 보통 판에서는 숨는다
func _build_daily() -> void:
	daily_label = UiKit.label(panel, Vector2(370, 106), Vector2(600, 72), 36)
	daily_label.visible = false
	best_stamp = Panel.new()
	best_stamp.position = STAMP_POS
	best_stamp.size = STAMP_SIZE
	best_stamp.pivot_offset = STAMP_SIZE / 2.0
	best_stamp.rotation_degrees = STAMP_TILT
	best_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.97, 0.9, 0.85)
	sb.border_color = STAMP_RED
	sb.set_border_width_all(6)
	sb.set_corner_radius_all(16)
	best_stamp.add_theme_stylebox_override("panel", sb)
	panel.add_child(best_stamp)
	var stamp_text := UiKit.label(best_stamp, Vector2(8, 0), STAMP_SIZE - Vector2(16, 0), 34, HORIZONTAL_ALIGNMENT_CENTER)
	stamp_text.name = "StampText"
	stamp_text.text = tr("DAILY_BEST")
	stamp_text.add_theme_color_override("font_color", STAMP_RED)
	UiKit.fit(stamp_text, 34)
	best_stamp.visible = false
	daily_row = _row(Vector2(60, MILESTONE_Y), Vector2(780, MILESTONE_H))
	var trophy := UiKit.icon_rect(daily_row, Vector2(18, (MILESTONE_INNER - 56) / 2.0), Vector2(56, 56), DailyModel.TROPHY)
	trophy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	daily_rules = UiKit.label(daily_row, Vector2(MILESTONE_X, 22), Vector2(MILESTONE_W, 50), 30)
	daily_hint = UiKit.label(daily_row, Vector2(MILESTONE_X, 76), Vector2(MILESTONE_W, 44), 26)
	daily_hint.add_theme_color_override("font_color", UiTheme.DIM_INK)
	daily_row.visible = false


## 오늘의 도전 판 결과 (340 §6). show_outcome 뒤에 부른다 (show_outcome이 보통 판으로 되돌린다).
## wave = 닿은 웨이브, best = 그날 알던 내 최고보다 좋다, mods = 오늘 수정자
func show_daily(wave: int, best: bool, mods: Array) -> void:
	daily = {"wave": wave, "best": best, "mods": mods}
	team_label.visible = false
	partner_tag.visible = false
	team_icon.texture = UiKit.icon(DailyModel.TROPHY)
	daily_label.visible = true
	daily_label.text = tr("DAILY_RESULT_LINE").format({"w": wave})
	best_stamp.visible = best
	# 도장이 있으면 그 왼쪽 칸 가운데, 없으면 창 가운데
	var left := 30.0
	var right := STAMP_POS.x - 10.0 if best else panel.size.x - 30.0
	var room := right - left - TEAM_ICON - TEAM_GAP
	daily_label.set_meta(&"box_w", room)
	UiKit.fit(daily_label, 36)
	var font := daily_label.get_theme_font(&"font")
	var tw := minf(room, ceilf(font.get_string_size(daily_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		daily_label.get_theme_font_size(&"font_size")).x))
	var x := floorf(left + (right - left - (TEAM_ICON + TEAM_GAP + tw)) / 2.0)
	team_icon.position.x = x
	daily_label.position.x = x + TEAM_ICON + TEAM_GAP
	daily_rules.text = DailyModel.rules_line(mods)
	daily_hint.text = tr("DAILY_RANK_HINT")
	UiKit.fit(daily_rules, 30)
	UiKit.fit(daily_hint, 26)
	milestone_row.visible = false
	daily_row.visible = true


## 크림 줄 칸 (글자는 진한 남색)
func _row(pos: Vector2, sz: Vector2) -> Panel:
	var r := UiKit.panel(panel, pos, sz, UiTheme.WINDOW)
	var sb := UiTheme.kit_box("panel_cream", ROW)
	if sb is StyleBoxTexture:
		sb.modulate_color = ROW
	r.add_theme_stylebox_override("panel", sb)
	return r


func _show_partner(nick: Dictionary) -> void:
	var known := not Nickname.parse(nick).is_empty()
	partner_tag.visible = known
	team_label.visible = not known
	team_icon.position.x = 290
	if not known:
		return
	partner_tag.set_nick(nick)
	var x := floorf((panel.size.x - (TEAM_ICON + TEAM_GAP + partner_tag.content_w)) / 2.0)
	team_icon.position.x = x
	partner_tag.position.x = x + TEAM_ICON + TEAM_GAP


## solo = 혼자 하기 판 (로봇 하나). 판 기록은 사람별로 나뉘지 않아 둘이 함께 센 수를 보인다 (69 §1)
## partner = 협동 판 동료 닉네임 (272 §4-5). 있으면 "둘이 함께" 대신 동료 이름 + #번호
## no_units = 혼자 판을 유닛 없이 졌다 → 까닭 줄 대신 할 일 (336 §4)
func show_outcome(state: MatchState, kills: int, solo: bool = false, partner: Dictionary = {}, no_units: bool = false) -> void:
	var O := SimConst.Outcome
	var win := state.outcome == O.WIN
	set_ribbon(640, 120, 64, "btn_red" if win else "btn_grey")
	set_title(tr("RESULT_WIN") if win else tr("RESULT_LOSE"))
	team_icon.texture = UiKit.icon("mode_solo" if solo else "mode_friend")
	team_label.text = tr("RESULT_TEAM_SOLO" if solo else "RESULT_TEAM_COOP")
	_show_partner({} if solo else partner)
	_show_reason(state)
	if no_units:
		reason_label.text = tr("RESULT_NO_UNITS")
	UiKit.fit(reason_label, 36)
	var vals := [state.wave.number, kills, state.fast_boss_kills]
	for i in 3:
		stat_names[i].text = tr(ROW_KEYS[i])
		stat_values[i].text = str(vals[i])
	# 보통 판으로 되돌린다 (오늘의 도전이면 show_daily가 다시 켠다)
	daily = {}
	daily_label.visible = false
	best_stamp.visible = false
	daily_row.visible = false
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
	retry_button.size.x = RETRY_W if m != null else RETRY_W_ALONE
	_show_milestone(m)
	lobby_button.disabled = waiting
	retry_button.disabled = waiting
	if m == null:
		return
	# 224 §7-1: 확정 전에도 기기 추정 숫자를 보인다 (옆에 작은 로딩). 보류·실패만 글자 한 줄
	var decided := not m.failed and not m.held
	reward_label.visible = not decided
	for c: Control in [reward_gold_icon, reward_gold_label, reward_xp_icon, reward_xp_label]:
		c.visible = decided
	reward_spinner.visible = decided and m.pending
	double_spinner.visible = m.double_busy
	var items: Array = m.reward.get("items", []) if decided else []
	# 추정은 items가 없고 cards(장수)만 있다
	var cards := card_total(items) if not items.is_empty() else int(m.reward.get("cards", 0))
	# 266 §3-3: 2배로 더 받은 카드도 합한 장수로 (골드 줄과 같게)
	if decided:
		cards += m.extra_cards()
	var card_line: bool = decided and (cards > 0 or (m.reward.get("first_win", false) and m.pending))
	for c: Control in [reward_cards_icon, reward_cards_label, open_items_button]:
		c.visible = card_line
	open_items_button.disabled = m.pending or (items.is_empty() and m.extra_items.is_empty())
	if m.held:
		reward_label.text = tr("REWARD_HELD")
	elif m.failed:
		reward_label.text = tr("REWARD_FAILED")
	else:
		var gold: int = m.reward["gold"] + m.extra_gold()
		# 189 §2-1: 하루 첫 판 보너스가 들었으면 따로 알린다 (옛 서버 답은 bonus_xp 없음 = 0)
		var bonus: int = m.reward.get("bonus_xp", 0)
		var xp_line := tr("REWARD_XP_FIRST").format({"n": m.reward["xp"], "b": bonus}) if bonus > 0 \
				else tr("REWARD_XP").format({"n": m.reward["xp"]})
		reward_gold_label.text = tr("REWARD_GOLD").format({"n": gold})
		reward_xp_label.text = xp_line
		UiKit.fit(reward_gold_label, 38)
		UiKit.fit(reward_xp_label, 38)  # 첫 판 줄이 길면 줄인다 (107 §1)
		if card_line:
			var key := "REWARD_CARDS_FIRST_WIN" if m.reward.get("first_win", false) else "REWARD_CARDS"
			reward_cards_label.text = tr(key).format({"n": cards})
			UiKit.fit(reward_cards_label, 38)
	UiKit.fit_wrap(reward_label, 38, 128)
	double_button.disabled = waiting or not m.can_double() or not m.ad_usable
	# 받음 → 오늘 끝(하루 횟수 다 씀, 상점·웨이퍼 창과 같은 글자, 266 §3-3) → 광고 없음 → 보상 2배
	var done_today := not m.doubled and m.ads_left == 0
	double_button.text = tr("DOUBLED") if m.doubled else tr("AD_DONE_TODAY") if done_today \
			else tr("DOUBLE_AD") if m.ad_usable else tr("AD_UNAVAILABLE_SHORT")
	(double_button as UiButton).icon_tex = UiKit.icon("ad") if m.doubled or (m.ad_usable and not done_today) else null


## 돌파 칸 (335 §3-2). 받은 단계가 있으면 제목(주황)·합·다음 줄, 없으면 다음 단계를 제목·합 자리에, 모두 받았으면 한 줄
func _show_milestone(m: ResultRewardModel) -> void:
	# 오늘의 도전은 돌파 보상이 없다 (340 §4) — 그 자리는 규칙·순위 안내 칸
	daily_row.visible = not daily.is_empty()
	milestone_row.visible = daily.is_empty() and m != null and m.meta != null and not MatchRewards.milestones(m.meta).is_empty()
	if not milestone_row.visible:
		return
	var earned := m.earned_steps()
	var next := m.next_step()
	var next_text := ""
	var next_sum := ""
	if not next.is_empty():
		next_text = tr("MILESTONE_NEXT").format({"w": int(next["wave"]), "n": maxi(1, int(next["wave"]) - m.cleared)})
		next_sum = LobbyModel.milestone_sum_text(MatchRewards.milestone_summary([next]))
	var two := earned.is_empty() and not next.is_empty()
	milestone_title.position.y = 22.0 if two else 6.0 if not earned.is_empty() else (MILESTONE_INNER - 50) / 2.0
	milestone_sum.position.y = 76.0 if two else 54.0
	milestone_sum.visible = not earned.is_empty() or two
	milestone_next.visible = not earned.is_empty() and not next.is_empty()
	milestone_title.add_theme_color_override("font_color", UiTheme.WARN_INK if not earned.is_empty() else UiTheme.INK)
	if not earned.is_empty():
		var waves: PackedStringArray = []
		for step: Dictionary in earned:
			waves.append(str(int(step["wave"])))
		milestone_title.text = tr("MILESTONE_GOT").format({"w": "·".join(waves)})
		milestone_sum.text = LobbyModel.milestone_sum_text(MatchRewards.milestone_summary(earned), true)
		milestone_next.text = next_text + " · " + next_sum
	elif two:
		milestone_title.text = next_text
		milestone_sum.text = next_sum
	else:
		milestone_title.text = tr("MILESTONE_ALL_DONE")
	UiKit.fit(milestone_title, 34)
	UiKit.fit(milestone_sum, 30)
	UiKit.fit(milestone_next, 26)


## 받은 판 카드 장수 (213 §6). 돌파 보상 항목(335 꼬리표)은 세지 않는다
static func card_total(items: Array) -> int:
	var n := 0
	for it in items:
		if it.get("kind") == "cards" and not it.has(MatchRewards.MILESTONE):
			n += int(it["amount"])
	return n


## 결과 화면은 바깥을 눌러도 닫히지 않는다.
func _gui_input(event: InputEvent) -> void:
	if Pointer.is_button(event):
		accept_event()
