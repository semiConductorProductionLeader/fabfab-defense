class_name LobbyScreen
extends Control
## 로비 (구현사항 15 §4·§5): 상단 재화 줄 + 설정, 탭 내용, 하단 탭 4개, 로비 오버레이.

## mode = "solo" | "random" | "friend" | "tutorial"(95)
signal play_requested(mode: String, local_player: int)
## 언어가 바뀌어 화면을 다시 만들어야 한다
signal rebuild_requested
## 뒤로 가기 → 끝내기 확인에서 확인
signal quit_requested
## 앱을 다시 켜고 진행 중인 판으로 돌아옴 (27 §6): Rejoiner.rejoined 결과
signal rejoined(result: Dictionary)
## 계정을 지웠다 (240 §3-4): 앱이 타이틀로 간다
signal account_deleted
## 로그아웃했다 (252 §3-4): 앱이 타이틀로 간다 (시작 로그인 판)
signal logged_out

enum { TAB_SHOP, TAB_UNITS, TAB_BATTLE, TAB_PASS }
const SCREEN := Vector2(1080, 1920)
const TAB_KEYS := ["TAB_SHOP", "TAB_UNITS", "TAB_BATTLE", "TAB_PASS"]
## 탭 아이콘 (61 §4). 9k부터 글자 없이 아이콘만 (157)
const TAB_ICONS := ["tab_shop", "tab_units", "tab_battle", "tab_pass"]
## 안 고른 탭 / 고른 탭 아이콘 크기 (32 정수배, 157 §2-1)
const TAB_ICON_PX := 128
const TAB_ICON_SELECTED_PX := 160
## 고른 탭 아이콘 윗변이 버튼 윗변보다 올라가는 px
const TAB_ICON_LIFT := 24
## 탭을 바꿀 때 새 탭 아이콘 튕김 (TRANS_BACK EASE_OUT)
const TAB_BOUNCE_FROM := 0.8
const TAB_BOUNCE_TIME := 0.22
## 7n에서 새로 만든 아이콘 (61 §2)
## 위 재화 줄 (199 §2): 띠 없이 떠 있는 묶음(아이콘 + 알약) 넷 + 톱니. 자리는 top_bar 안
const GROUP_W := [240, 236, 200, 252]
const GROUP_X0 := 8.0
const GROUP_GAP := 8.0
## 묶음(누름 버튼) 위 끝·높이
const GROUP_Y := 20.0
const GROUP_H := 100.0
## 알약: 묶음 왼쪽에서 PILL_X부터, 위 PILL_Y, 높이 PILL_H
const PILL_X := 44.0
const PILL_Y := 36.0
const PILL_H := 68.0
const PILL_BG := Color("1c2541", 0.88)
const PILL_EDGE := Color("0b0e1c")
const PILL_SHADOW := Color(0, 0, 0, 0.35)
## 아이콘 96 (32의 3배), 알약 안 (−PILL_X, −14) → 왼쪽·위아래로 튀어나옴
const CUR_ICON := 96
## 글자: 알약 안 x, 오른쪽 여백 (+ 있으면 PLUS_PAD), 크기
const CUR_LABEL_X := 54.0
const CUR_PAD := 18.0
const PLUS_PAD := 36.0
const CUR_FONT := 32
## 누르는 동안 알약 크기 (젤리 눌림 느낌)
const PRESS_SCALE := 0.94
const SETTINGS_POS := Vector2(968, 20)
const SETTINGS_SIZE := Vector2(104, 100)
## "+" 젤리 초록 (159 §2-2 면 색), 턱, 크기, 막대
const PLUS_SIZE := 40.0
const PLUS_BAR_LEN := 18.0
const PLUS_BAR_W := 6.0
const PLUS_COLOR := Color("8fd91d")
const PLUS_LIP := Color("4f7d0e")
## "+"가 붙는 재화 → 누르면 가는 곳 (다이아 = 상점 다이아 칸, 웨이퍼 = 웨이퍼 창)
const PLUS_KINDS := ["diamonds", "wafers"]
## 다이아 묶음 바로 지급 피드백 (205 §5): 알약 튐, "+N" 떠오름, 숫자 올림
const GAIN_TIME := 1.0
const GAIN_POP := 0.3
const GAIN_POP_SCALE := 1.15
const GAIN_RISE := 36.0
const GAIN_COUNT := 0.5
const GAIN_FADE_FROM := 0.4
const GAIN_COLOR := Color("7fe8ff")
## 골드 +N (224 §7-2)
const GOLD_GAIN_COLOR := Color("ffd84a")
const GAIN_SIZE := Vector2(200, 50)
const NEW_ICONS := ["gear", "tab_shop", "tab_units", "tab_battle", "tab_pass", "mode_solo", "mode_random", "mode_friend"]

var ctx: MetaContext
var auto_process := true
var tab := TAB_BATTLE
var currency_labels: Array[Label] = []
var currency_icons: Array[TextureRect] = []
## 위 줄 (199 §2): 안전 영역 위 여백만큼 내려간다 (§6)
var top_bar: Control
## 205 §5: 다이아 묶음을 사면 다이아 알약 아래에서 떠오르는 "+N" / 시각 (-1 = 없음) / 올라가는 숫자
var diamond_gain_label: Label
var _gain_t := -1.0
var _gain_from := 0
var _gain_to := 0
## 떠오르는 재화 (224 §7-2: 판 보상 골드도). diamond_gain_label을 같이 쓴다
var _gain_kind := "diamonds"
## 재화 알약 (199 §2-1)
var currency_chips: Array[Panel] = []
## 웨이퍼 칩을 덮는 투명 버튼: 누르면 웨이퍼 창 (149 §6)
var wafer_chip_button: Button
## 다이아 칩 → 상점 다이아 칸, 칩 오른쪽 아래 "+" 표 (191 §2-2)
var diamond_chip_button: Button
var diamond_plus: Panel
var wafer_plus: Panel
## 재화 → "+" 표 (199 §2-3)
var plus_badges: Dictionary = {}
## "+" 막대 두 개 (가로·세로, 원 가운데)
var diamond_plus_bars: Array[ColorRect] = []
var _wafer_tick := 0.0
var settings_button: Button
var tab_buttons: Array[Button] = []
## 탭 버튼 자식 아이콘 (157 §2-2): 고른 탭은 크게, 버튼 위로 나옴
var tab_icons: Array[TextureRect] = []
var _tab_bounce: Tween
var tabs: Array[Control] = []
var battle_tab: BattleTab
var units_tab: UnitsTab
var shop_tab: ShopTab
var pass_tab: PassTab
var overlay_root: Control
var matchmaking: MatchmakingOverlay
var friend_room: FriendRoomOverlay
var unit_detail: UnitDetailOverlay
var facility_detail: FacilityDetailOverlay
var settings: SettingsOverlay
## 이름 바꾸기 (272 §4-5), 설정 위
var nickname_overlay: NicknameOverlay
## 처음 이름 정하기 (274 §3). 직접 고르기 창(nickname_overlay)이 이 위에 뜬다
var nickname_intro: NicknameIntroOverlay
var licenses: LicenseOverlay
## 메시지 함·패치노트 (179 §4)
var mail_overlay: MailOverlay
var patch_notes: PatchNotesOverlay
## 출석 창 (217 §5)
var attendance: AttendanceOverlay
## 알림 받을까요? (343 §3)
var notify_ask: NotifyAskOverlay
## 계정 연결 권유 (338 §3)
var link_nudge: LinkNudgeOverlay
## 웨이브 돌파 보상 창 (335 §3-3)
var milestones: MilestoneOverlay
## 오늘의 도전 창 (340 §6). 충전 창이 이 위에 뜬다
var daily_overlay: DailyOverlay
## 이 로비에서 daily_info를 이미 물었다 (로비를 열 때 한 번, 342 §6-1)
var _daily_asked := false
var box_result: BoxResultOverlay
var probability: ProbabilityOverlay
var confirm: ConfirmOverlay
## 프리미엄 혜택 창 (185 §4-4)
var pass_benefits: PassBenefitsOverlay
## 웨이퍼 충전 창 (119 §4)
var wafer_overlay: WaferOverlay
## 진행 중인 게임 [돌아가기] [버리기] (27 §6)
var resume_dialog: ConfirmOverlay
var reconnect: ReconnectOverlay
var toast: Toast
## 공통 로딩 (224 §8): 결제 확인·구매 복원
var busy: BusyOverlay
## 튜토리얼 시작 안내: 같이 하기를 가리킨다 (95 §2)
var guide_view: GuideView
var _rejoiner: Rejoiner
var _rejoin_deadline := 0
var _bg: TextureRect
## 김·반짝이 (45 §3-3)
var ambient: AmbientLayer
var _tab_bar_panel: Panel
## 상점·유닛·패스 탭 뒤 반투명 카드 (43 §3-2). 전투 탭에서는 숨김
var tab_card: Panel


func _init(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	size = SCREEN
	theme = UiTheme.shared()
	_bg = UiTheme.art_background(UiTheme.LOBBY_BG, SCREEN)
	add_child(_bg)
	ambient = AmbientLayer.new(AmbientLayer.LOBBY, SCREEN)
	add_child(ambient)
	_build_top_bar()
	_build_tabs()
	_build_tab_bar()
	overlay_root = Control.new()
	overlay_root.size = SCREEN
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_root)
	matchmaking = MatchmakingOverlay.new()
	matchmaking.setup(ctx)
	friend_room = FriendRoomOverlay.new()
	friend_room.setup(ctx)
	unit_detail = UnitDetailOverlay.new()
	unit_detail.setup(ctx)
	facility_detail = FacilityDetailOverlay.new()
	facility_detail.setup(ctx)
	settings = SettingsOverlay.new()
	settings.setup(ctx)
	nickname_overlay = NicknameOverlay.new()
	nickname_overlay.setup(ctx)
	nickname_intro = NicknameIntroOverlay.new()
	nickname_intro.setup(ctx)
	licenses = LicenseOverlay.new()
	licenses.setup()
	mail_overlay = MailOverlay.new()
	mail_overlay.setup(ctx)
	patch_notes = PatchNotesOverlay.new()
	patch_notes.setup()
	attendance = AttendanceOverlay.new()
	attendance.setup(ctx)
	notify_ask = NotifyAskOverlay.new()
	notify_ask.setup()
	link_nudge = LinkNudgeOverlay.new()
	link_nudge.setup(ctx.social.providers() if ctx.can_link() else [])
	milestones = MilestoneOverlay.new()
	milestones.setup(ctx)
	daily_overlay = DailyOverlay.new()
	daily_overlay.setup(ctx)
	box_result = BoxResultOverlay.new()
	box_result.setup(ctx)
	probability = ProbabilityOverlay.new()
	probability.setup(ctx)
	confirm = ConfirmOverlay.new()
	wafer_overlay = WaferOverlay.new()
	wafer_overlay.setup(ctx)
	resume_dialog = ConfirmOverlay.new()
	resume_dialog.ok_button.text = tr("RESUME_BACK")
	resume_dialog.cancel_button.text = tr("RESUME_DISCARD")
	resume_dialog.cancel_button.pressed.connect(func() -> void: ctx.resume.clear())
	reconnect = ReconnectOverlay.new()
	reconnect.leave_pressed.connect(_on_reconnect_leave)
	toast = Toast.new(Vector2(140, 1560))
	busy = BusyOverlay.new()
	busy.auto_process = false
	guide_view = GuideView.new()
	guide_view.size = SCREEN
	guide_view.clear_fill()
	guide_view.skip_pressed.connect(func() -> void: confirm.ask(tr("TUTORIAL_SKIP_CONFIRM"), _skip_tutorial))
	overlay_root.add_child(guide_view)
	shop_tab.setup(ctx, self)
	pass_benefits = PassBenefitsOverlay.new()
	pass_benefits.setup(ctx, self)
	pass_tab.setup(ctx, self)
	for n: Control in [matchmaking, friend_room, unit_detail, facility_detail, settings, nickname_intro, nickname_overlay, licenses, mail_overlay, patch_notes, attendance, notify_ask, link_nudge, milestones, daily_overlay, box_result,
			probability, wafer_overlay, pass_benefits, confirm, resume_dialog, reconnect, busy, toast]:
		overlay_root.add_child(n)
	units_tab.unit_pressed.connect(unit_detail.show_unit)
	unit_detail.notice.connect(func(t: String) -> void: toast.show_text(t))
	units_tab.facility_pressed.connect(facility_detail.show_facility)
	units_tab.relics_drawn.connect(func(items: Array) -> void: box_result.show_items(items, "RELIC_RESULT"))
	settings_button.pressed.connect(settings.open)
	wafer_chip_button.pressed.connect(open_wafers)
	diamond_chip_button.pressed.connect(open_diamond_shop)
	settings.license_requested.connect(licenses.open)
	settings.nickname_requested.connect(nickname_overlay.open)
	nickname_overlay.saved.connect(settings.refresh)
	nickname_overlay.save_failed.connect(_on_nick_save_failed)
	settings.patch_notes_requested.connect(patch_notes.open)
	settings.restore_requested.connect(func() -> void:
		if ctx.restore_purchases():
			busy.show_busy(tr("BUSY_RESTORE"), Callable(), busy.hide_busy))
	settings.link_requested.connect(_link_account)
	link_nudge.link_requested.connect(_link_account)
	notify_ask.answered.connect(_on_notify_answered)
	settings.notice.connect(func(t: String) -> void: toast.show_text(t))
	settings.delete_account_requested.connect(_ask_delete_account)
	settings.logout_requested.connect(_ask_logout)
	settings.coupon_requested.connect(_redeem_coupon)
	battle_tab.mail_pressed.connect(mail_overlay.open)
	battle_tab.notes_pressed.connect(patch_notes.open)
	battle_tab.attendance_pressed.connect(attendance.open)
	battle_tab.milestone_pressed.connect(milestones.open)
	ctx.profile_changed.connect(battle_tab.refresh_milestone)
	# 오늘의 도전 (340 §6): 버튼 보이기·상태 글자, 창 → 판 (무료가 없고 웨이퍼가 모자라면 충전 창), 못 받으면 토스트
	battle_tab.daily_pressed.connect(daily_overlay.open)
	ctx.profile_changed.connect(battle_tab.refresh_daily)
	ctx.daily_changed.connect(battle_tab.refresh_daily)
	ctx.profile_changed.connect(query_daily)
	ctx.daily_changed.connect(_on_daily_changed)
	daily_overlay.go_pressed.connect(func() -> void:
		ctx.resume.clear()  # 다른 판을 열면 돌아갈 판 정보는 버린다 (open_mode와 같게)
		play_requested.emit("daily", 0))
	daily_overlay.wafers_needed.connect(open_wafers)
	daily_overlay.failed.connect(func(_code: String) -> void: toast.show_text(tr("DAILY_LOAD_FAILED")))
	battle_tab.nickname_pressed.connect(nickname_overlay.open)
	nickname_overlay.saved.connect(battle_tab.refresh_nickname)
	ctx.profile_changed.connect(battle_tab.refresh_nickname)
	nickname_intro.pick_requested.connect(nickname_overlay.open_with)
	nickname_overlay.saved.connect(nickname_intro.on_picked_saved)
	nickname_intro.saved.connect(battle_tab.refresh_nickname)
	nickname_intro.saved.connect(settings.refresh)
	nickname_intro.save_failed.connect(_on_nick_save_failed)
	attendance.rewarded.connect(func(items: Array) -> void:
		box_result.show_items(BoxOpener.merge(items, ctx.defs), "ATTENDANCE_REWARD", "", true))
	mail_overlay.rewarded.connect(func(items: Array) -> void: box_result.show_items(BoxOpener.merge(items, ctx.defs), "MAIL_REWARD", "", true))
	ctx.mail_changed.connect(func() -> void: battle_tab.set_mail_count(ctx.mails.size()))
	settings.locale_changed.connect(func() -> void: rebuild_requested.emit())
	ctx.matchmaker.failed.connect(_on_match_failed)
	matchmaking.matched.connect(func(lp: int) -> void: play_requested.emit("random", lp))
	matchmaking.solo_requested.connect(func() -> void: play_requested.emit("solo", 0))
	friend_room.matched.connect(func(lp: int) -> void: play_requested.emit("friend", lp))
	ctx.profile_changed.connect(refresh)
	# 서버 프로필이 늦게 오면 (처음 접속 때 닉네임이 채워짐) 열린 설정의 내 이름 줄도 (272 §4-5)
	ctx.profile_changed.connect(func() -> void:
		if settings.visible:
			settings.refresh())
	ctx.purchase_finished.connect(_on_purchase_finished)
	ctx.purchase_verifying.connect(_on_purchase_verifying)
	ctx.restore_finished.connect(_on_restore_finished)
	ctx.ad_loading.connect(_on_ad_loading)
	ctx.request_failed.connect(_on_request_failed)
	select_tab(TAB_BATTLE)


## 구글·애플 로그인 연결 (181 §5). 다른 계정에 붙어 있으면 그 계정으로 바꿀지 묻는다.
## 기록 login link_<제공자> · 결과 낱말 · 누름부터 ms (338 §3-2 — 설정·권유 창 같음)
func _link_account(provider: String) -> void:
	var t0 := Time.get_ticks_msec()
	ctx.link_social(provider, func(res: Dictionary) -> void:
		ctx.telemetry.track("login", "link_" + provider, App.login_word(res), maxi(0, Time.get_ticks_msec() - t0))
		if res["ok"]:
			toast.show_text(tr("ACCOUNT_LINK_OK"))
		elif res["code"] == "LINKED_ELSEWHERE":
			var ticket: String = res["ticket"]
			confirm.ask(tr("ACCOUNT_SWITCH_CONFIRM"), func() -> void:
				ctx.switch_account(ticket, func(ok: bool) -> void:
					toast.show_text(tr("ACCOUNT_SWITCH_OK" if ok else "ACCOUNT_LINK_FAIL"))))
		elif res["code"] != "CANCELLED" and res["code"] != "BUSY":
			toast.show_text(tr("ACCOUNT_LINK_FAIL")))


## 계정 삭제 (240 §3-4): 두 번 확인 → 로딩 → 성공이면 account_deleted, 실패면 알림
func _ask_delete_account() -> void:
	confirm.ask(tr("ACCOUNT_DELETE_CONFIRM"), func() -> void:
		confirm.ask(tr("ACCOUNT_DELETE_CONFIRM2"), _delete_account))


func _delete_account() -> void:
	busy.show_busy(tr("BUSY_DELETE"))
	ctx.delete_account(func(res: Dictionary) -> void:
		busy.hide_busy()
		if res["ok"]:
			settings.close()
			account_deleted.emit()
		else:
			toast.show_text(tr("ACCOUNT_DELETE_FAIL")))


## 쿠폰 (280 §5-2): 버튼을 막고 → 서버 → 결과 토스트 → 버튼을 푼다 (성공이면 칸을 비운다)
func _redeem_coupon(code: String) -> void:
	settings.set_coupon_busy(true)
	ctx.redeem_coupon(code, func(ok: bool, res: Dictionary) -> void:
		settings.coupon_finished(ok)
		toast.show_text(tr(coupon_message(ok, str(res.get("code", ""))))))


## 쿠폰 답 → 토스트 글 키 (280 §5-2 표)
static func coupon_message(ok: bool, code: String) -> String:
	if ok:
		return "COUPON_OK"
	match code:
		"NOT_FOUND":
			return "COUPON_NOT_FOUND"
		"NOT_STARTED", "EXPIRED", "DISABLED":
			return "COUPON_EXPIRED"
		"USED":
			return "COUPON_USED"
		"LIMIT":
			return "COUPON_LIMIT"
		"TOO_MANY":
			return "COUPON_TOO_MANY"
		"EMPTY":
			return "COUPON_EMPTY"
	return "COUPON_FAIL"


## 로그아웃 (252 §3-4): 확인 한 번 → 서버를 기다리지 않고 바로. 성공이면 logged_out, 실패(BUSY 등)면 알림
func _ask_logout() -> void:
	confirm.ask(tr("LOGOUT_CONFIRM"), func() -> void:
		ctx.logout(func(res: Dictionary) -> void:
			if res["ok"]:
				settings.close()
				logged_out.emit()
			else:
				toast.show_text(tr("LOGOUT_FAIL"))))


func _build_top_bar() -> void:
	top_bar = Control.new()
	top_bar.size = Vector2(SCREEN.x, 140)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bar)
	var x := GROUP_X0
	for i in LobbyModel.CURRENCIES.size():
		var kind: String = LobbyModel.CURRENCIES[i]
		var w: float = GROUP_W[i]
		var chip := _pill(Vector2(x + PILL_X, PILL_Y), Vector2(w - PILL_X, PILL_H))
		currency_chips.append(chip)
		var icon := TextureRect.new()
		var path := LobbyModel.currency_icon(kind)
		icon.texture = load(path) if ResourceLoader.exists(path) else null
		icon.position = Vector2(-PILL_X, floorf((PILL_H - CUR_ICON) / 2.0))
		icon.size = Vector2(CUR_ICON, CUR_ICON)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(icon)
		currency_icons.append(icon)
		var lb := UiKit.label(chip, Vector2(CUR_LABEL_X, 0), Vector2(_label_w(i), PILL_H), CUR_FONT, HORIZONTAL_ALIGNMENT_RIGHT)
		lb.theme = UiTheme.shared()
		lb.theme_type_variation = &"ButtonLabel"  # 흰 글자 + 굵은 외곽선 + 그림자 (159 §4)
		currency_labels.append(lb)
		if kind in PLUS_KINDS:
			var b := _chip_button(Rect2(x, GROUP_Y, w, GROUP_H), chip)
			var badge := _plus_badge(chip)
			plus_badges[kind] = badge
			if kind == "wafers":
				wafer_chip_button = b
				wafer_plus = badge
			else:
				diamond_chip_button = b
				diamond_plus = badge
		x += w + GROUP_GAP
	settings_button = UiKit.icon_button(top_bar, SETTINGS_POS, SETTINGS_SIZE, "gear")
	settings_button.tooltip_text = tr("SETTINGS_SHORT")
	var dchip := currency_chips[LobbyModel.CURRENCIES.find("diamonds")]
	diamond_gain_label = UiKit.label(top_bar, _gain_home(dchip), GAIN_SIZE, 32, HORIZONTAL_ALIGNMENT_RIGHT)
	diamond_gain_label.theme = UiTheme.shared()
	diamond_gain_label.theme_type_variation = &"ButtonLabel"
	diamond_gain_label.add_theme_color_override("font_color", GAIN_COLOR)
	diamond_gain_label.z_index = 2  # 탭 카드 위에 (위 줄은 탭보다 먼저 만든다)
	diamond_gain_label.visible = false


## "+N" 글자 처음 자리: 다이아 알약 오른쪽 안, 알약 아래 끝 (205 §5)
static func _gain_home(chip: Panel) -> Vector2:
	return Vector2(chip.position.x + chip.size.x - PLUS_PAD - GAIN_SIZE.x, chip.position.y + chip.size.y - 10)


## 다이아 묶음 바로 지급 (205 §5): 결과 창 대신 알약 튐·"+N"·숫자 올림. 시간은 step()
func diamond_gain(n: int) -> void:
	currency_gain("diamonds", n)


## 재화 알약 +N 연출 (205 §5, 224 §7-2): kind = gold·diamonds. 프로필은 이미 바뀌었다 (올라가는 숫자는 n 전부터)
func currency_gain(kind: String, n: int) -> void:
	var i := LobbyModel.CURRENCIES.find(kind)
	if i < 0 or n <= 0:
		return
	if _gain_t >= 0.0 and _gain_kind != kind:
		currency_chips[LobbyModel.CURRENCIES.find(_gain_kind)].scale = Vector2.ONE
	Sfx.play(&"reward_get")  # 256 §5
	_gain_kind = kind
	_gain_to = _amount(kind)
	_gain_from = maxi(0, _gain_to - n)
	_gain_t = 0.0
	diamond_gain_label.text = "+%d" % n
	diamond_gain_label.add_theme_color_override("font_color", GAIN_COLOR if kind == "diamonds" else GOLD_GAIN_COLOR)
	diamond_gain_label.visible = true
	_apply_gain()


func _amount(kind: String) -> int:
	match kind:
		"gold":
			return ctx.profile.gold
		"cores":
			return ctx.profile.cores
		_:
			return ctx.profile.diamonds


func _apply_gain() -> void:
	var i := LobbyModel.CURRENCIES.find(_gain_kind)
	var chip := currency_chips[i]
	var key := "CUR_" + _gain_kind.to_upper()
	if _gain_t < 0.0:
		return
	if _gain_t >= GAIN_TIME:
		_gain_t = -1.0
		diamond_gain_label.visible = false
		chip.scale = Vector2.ONE
		_set_currency(i, tr(key), _amount(_gain_kind))
		return
	var k := _gain_t / GAIN_POP
	var sc := 1.0 + (GAIN_POP_SCALE - 1.0) * sin(k * PI) if k < 1.0 else 1.0
	chip.scale = Vector2(sc, sc)
	var u := _gain_t / GAIN_TIME
	diamond_gain_label.position = _gain_home(chip) - Vector2(0, GAIN_RISE * u)
	diamond_gain_label.modulate.a = 1.0 if u < GAIN_FADE_FROM else 1.0 - (u - GAIN_FADE_FROM) / (1.0 - GAIN_FADE_FROM)
	var c := minf(1.0, _gain_t / GAIN_COUNT)
	_set_currency(i, tr(key), _gain_from + roundi((_gain_to - _gain_from) * c))


## 글자 칸 폭: 알약 폭 − 글자 x − 오른쪽 여백 ("+" 있으면 넓게, 199 §2-1)
func _label_w(i: int) -> float:
	var pad := PLUS_PAD if LobbyModel.CURRENCIES[i] in PLUS_KINDS else CUR_PAD
	return GROUP_W[i] - PILL_X - CUR_LABEL_X - pad


## 짙은 남색 금속판 알약 + 위 광택 줄 (199 §2-2)
func _pill(pos: Vector2, sz: Vector2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PILL_BG
	sb.border_color = PILL_EDGE
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(roundi(sz.y / 2.0))
	sb.shadow_color = PILL_SHADOW
	sb.shadow_offset = Vector2(0, 6)
	sb.shadow_size = 1
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = sz
	p.pivot_offset = sz / 2.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(p)
	var gloss := Panel.new()
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(1, 1, 1, 0.14)
	gs.set_corner_radius_all(6)
	gloss.add_theme_stylebox_override("panel", gs)
	gloss.position = Vector2(46, 7)
	gloss.size = Vector2(sz.x - 64, 12)
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(gloss)
	return p


## 묶음 위 투명 버튼 (웨이퍼 149, 다이아 191 §2-2). 누르는 동안 알약이 줄어든다 (199 §2-4)
func _chip_button(r: Rect2, chip: Panel) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for st in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.position = r.position
	b.size = r.size
	Sfx.hook_button(b)  # 투명 버튼도 누름 소리 (256 §5)
	b.button_down.connect(func() -> void: chip.scale = Vector2(PRESS_SCALE, PRESS_SCALE))
	b.button_up.connect(func() -> void: chip.scale = Vector2.ONE)
	top_bar.add_child(b)
	return b


## 알약 오른쪽 아래 젤리 초록 "+" (199 §2-3). 알약의 자식이라 눌림 때 같이 줄어든다. 누름은 묶음 버튼이 받는다
func _plus_badge(chip: Panel) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PLUS_COLOR
	sb.border_color = PILL_EDGE
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(roundi(PLUS_SIZE / 2.0))
	sb.shadow_color = PLUS_LIP
	sb.shadow_offset = Vector2(0, 4)
	sb.shadow_size = 1
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(PLUS_SIZE, PLUS_SIZE)
	p.position = chip.size - Vector2(14, 6) - p.size / 2.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shine := Panel.new()
	var ss := StyleBoxFlat.new()
	ss.bg_color = Color(1, 1, 1, 0.7)
	ss.set_corner_radius_all(5)
	shine.add_theme_stylebox_override("panel", ss)
	shine.position = Vector2(7, 6)
	shine.size = Vector2(10, 10)
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(shine)
	# "+"는 글자 대신 막대 두 개 (글꼴 높이로 원 가운데에서 어긋나지 않게, 191 §2-2). 뒤에 먹색 막대를 깔아 외곽선
	var bars: Array[ColorRect] = []
	for pass_i in 2:
		for sz: Vector2 in [Vector2(PLUS_BAR_LEN, PLUS_BAR_W), Vector2(PLUS_BAR_W, PLUS_BAR_LEN)]:
			var bar := ColorRect.new()
			var s2 := sz + (Vector2(4, 4) if pass_i == 0 else Vector2.ZERO)
			bar.color = PILL_EDGE if pass_i == 0 else Color.WHITE
			bar.size = s2
			bar.position = (p.size - s2) / 2.0
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_child(bar)
			if pass_i == 1:
				bars.append(bar)
	if chip == currency_chips[LobbyModel.CURRENCIES.find("diamonds")]:
		diamond_plus_bars = bars
	chip.add_child(p)
	return p


## 다이아 칩 (191 §2-2): 상점 탭 다이아 칸으로
func open_diamond_shop() -> void:
	select_tab(TAB_SHOP)
	shop_tab.scroll_to_section("SHOP_DIAMONDS")


func _build_tabs() -> void:
	tab_card = UiKit.panel(self, Vector2(20, 140), Vector2(1040, 1580), UiTheme.CARD)
	for i in TAB_KEYS.size():
		var c: Control
		if i == TAB_BATTLE:
			battle_tab = BattleTab.new()
			battle_tab.setup(ctx)
			battle_tab.mode_pressed.connect(open_mode)
			c = battle_tab
		elif i == TAB_SHOP:
			shop_tab = ShopTab.new()
			c = shop_tab
		elif i == TAB_UNITS:
			units_tab = UnitsTab.new()
			units_tab.setup(ctx)
			c = units_tab
		else:
			pass_tab = PassTab.new()
			c = pass_tab
		c.position = Vector2(0, 140)
		c.size = Vector2(1080, 1580)
		# 크림 카드 위 탭은 크림 테마 (63 §2, 리뷰 I-1). 전투 탭은 카드 없음. 유닛 탭은 어두운 PCB 판 위라 기본 테마 (163 §3)
		if i == TAB_UNITS:
			c.theme = UiTheme.shared()
		elif i != TAB_BATTLE:
			c.theme = UiTheme.on_cream()
		add_child(c)
		tabs.append(c)


func _build_tab_bar() -> void:
	_tab_bar_panel = UiKit.panel(self, Vector2(0, 1720), Vector2(1080, 200), UiTheme.PANEL)
	for i in TAB_KEYS.size():
		# 글자 없는 보통 버튼 + 자식 아이콘 (UiButton 아이콘은 버튼 안에만 그려서 157 §1)
		var b := UiKit.button(self, Vector2(i * 270 + 5, 1730), Vector2(260, 180), "", 40)
		b.toggle_mode = true
		# 글자가 없으니 이름은 tooltip·화면 읽기 이름으로 (157 §1)
		b.tooltip_text = tr(TAB_KEYS[i])
		b.accessibility_name = tr(TAB_KEYS[i])
		b.pressed.connect(select_tab.bind(i))
		# 누르는 동안 안 고른 탭 아이콘도 눌림 스타일처럼 PRESS_SHIFT 내려감 (157 §2-3, 최종 리뷰 M1)
		b.button_down.connect(func() -> void: _place_tab_icon(i, i == tab, true))
		b.button_up.connect(func() -> void: _place_tab_icon(i, i == tab))
		tab_buttons.append(b)
		var ic := TextureRect.new()
		ic.texture = UiKit.icon(TAB_ICONS[i])
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_SCALE
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		tab_icons.append(ic)
		_place_tab_icon(i, false)


## 157 §2-3: 안 고른 탭은 버튼 가운데, 고른 탭은 크게 버튼 위로 TAB_ICON_LIFT만큼 나옴. 아래 가운데 기준으로 튕긴다
## held: 누르는 중 — 안 고른 탭 아이콘이 PRESS_SHIFT 내려간다
func _place_tab_icon(i: int, selected: bool, held := false) -> void:
	var ic := tab_icons[i]
	var bs := tab_buttons[i].size
	var px := float(TAB_ICON_SELECTED_PX if selected else TAB_ICON_PX)
	ic.size = Vector2(px, px)
	var y := -float(TAB_ICON_LIFT) if selected else floorf((bs.y - px) / 2.0) + (UiTheme.PRESS_SHIFT if held else 0)
	ic.position = Vector2(floorf((bs.x - px) / 2.0), y)
	ic.pivot_offset = Vector2(px / 2.0, px)


## 긴 화면 (구현사항 17 §5a): 탭 줄은 맨 아래, 탭 내용이 늘어난다
## 안전 영역 (199 §6-3): 위 줄·탭 내용은 top만큼 내려가고, 탭 줄은 bottom만큼 올라간다 (판은 아래 끝까지). 배경은 화면 전체
func fit_height(h: float, top: float = 0.0, bottom: float = 0.0) -> void:
	h = maxf(h, SCREEN.y)
	size = Vector2(SCREEN.x, h)
	_bg.size = size
	ambient.fit(size)
	top_bar.position.y = top
	_tab_bar_panel.position.y = h - 200 - bottom
	_tab_bar_panel.size.y = 200 + bottom
	for b in tab_buttons:
		b.position.y = h - 190 - bottom
	var th := h - 340 - top - bottom
	toast.position.y = h - 360 - bottom  # 탭 줄 바로 위 (1920·여백 0이면 전의 1560, 최종 리뷰 m1)
	tab_card.position.y = 140 + top
	tab_card.size.y = th
	for t in tabs:
		t.position.y = 140 + top
		t.size = Vector2(SCREEN.x, th)
	overlay_root.size = size
	guide_view.size = size
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			n.fit_to_parent()


func select_tab(i: int) -> void:
	var changed := i != tab
	tab = i
	tab_card.visible = i != TAB_BATTLE
	# 유닛 탭 뒤는 PCB 회로판, 다른 탭은 크림 판 (163 §3). 바뀔 때만 끼운다
	var board := "pcb_board" if i == TAB_UNITS else "panel_cream"
	if tab_card.get_theme_stylebox("panel").resource_name != board:
		tab_card.add_theme_stylebox_override("panel", UiTheme.pcb_box() if i == TAB_UNITS else UiTheme.panel_box(UiTheme.CARD))
	for j in tabs.size():
		tabs[j].visible = j == i
		tab_buttons[j].set_pressed_no_signal(j == i)
		_place_tab_icon(j, j == i)
	if changed:
		_bounce_tab_icon(i)
	refresh()


## 157 §2-4: 새로 고른 탭 아이콘이 작게 시작해 튕기며 커진다. 전 트윈은 끊고 모든 아이콘을 크기 1로
func _bounce_tab_icon(i: int) -> void:
	if _tab_bounce:
		_tab_bounce.kill()
		_tab_bounce = null
	for ic in tab_icons:
		ic.scale = Vector2.ONE
	if not is_inside_tree():
		return
	var ic := tab_icons[i]
	ic.scale = Vector2.ONE * TAB_BOUNCE_FROM
	_tab_bounce = create_tween()
	_tab_bounce.tween_property(ic, "scale", Vector2.ONE, TAB_BOUNCE_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func refresh() -> void:
	battle_tab.set_attendance_dot(Attendance.can_claim(ctx.profile, ctx.day()))
	var cur := LobbyModel.currency(ctx.profile, ctx.wafer_count())
	for i in cur.size():
		var kind: String = cur[i]["kind"]
		_set_currency(i, tr("CUR_" + kind.to_upper()), cur[i]["amount"], WaferOverlay.count_text(ctx) if kind == "wafers" else "")
	var t := tabs[tab]
	if t.has_method("refresh"):
		t.refresh()


## 결제 흐름 (구현사항 15 §7). 상점·패스 탭이 부른다
func request_purchase(id: String) -> void:
	if ctx.purchase_pending != "" or not Shop.can_buy(ctx.profile, ctx.meta, id, ctx.now()):
		return
	if id == "pass_premium":
		var ps := LobbyModel.pass_summary(ctx.profile, ctx.meta, ctx.now())
		if ps["confirm_needed"]:
			var days: int = ceili(ps["seconds_left"] / 86400.0)
			confirm.ask(tr("PREMIUM_CONFIRM").format({"n": days}), _purchase.bind(id))
			return
	_purchase(id)


## 버튼 → 스토어 결제 창이 뜨기까지(0.5~2초) 빈 화면이 없게 "결제 창 여는 중…" (224 §8 바뀜 1).
## 결제 창 결과가 오면 purchase_verifying("결제 확인 중…")이 글을 바꾸거나 purchase_finished가 닫는다.
## 결제가 바로 끝나는 가짜 결제(FakeIap)도 있으니 먼저 띄우고 부른다
func _purchase(id: String) -> void:
	if not ctx.restoring:
		busy.show_busy(tr("BUSY_STORE_OPEN"), Callable(), busy.hide_busy)
	if not ctx.purchase(id) and busy.is_showing() and not ctx.restoring:
		busy.hide_busy()


## 서버에 닿지 않은 동작 (구현사항 37 §7). 거절(DENIED)은 조용히 받은 프로필로 다시 그린다
## 서버 매칭이 웨이퍼 부족으로 거절 (기기 표시가 늦었을 때): 매칭 창을 닫고 웨이퍼 창, 서버 프로필로 맞춘다
## 서버가 모르는 앱 데이터 버전 (289 §1-2): 받을 새 버전이 있으면 매칭 창을 닫고 강제 업데이트 창 (291 §5-4),
## 모르면 매칭 창의 안내 글 그대로
func _on_match_failed(reason: String) -> void:
	if reason == "UPDATE_REQUIRED":
		if ctx.app_update.require(ctx.os_name):
			for o: Control in [matchmaking, friend_room]:
				if o.visible:
					o.close()
		return
	if reason != "NO_WAFERS":
		return
	for o: Control in [matchmaking, friend_room]:
		if o.visible:
			o.close()
	ctx.refresh_profile()
	open_wafers()


func _on_request_failed(code: String) -> void:
	# 요청이 잦아 서버가 끊었으면 "잠시 후 다시" (287 §6), 아니면 닿지 않음
	toast.show_text(tr("RATE_LIMITED") if code == "RATE_LIMITED" else tr("SERVER_UNREACHABLE"))


## 받은 것이 있으면 결과 창으로 (무작위 설비 부품은 어느 설비인지, 175 리뷰 I-1), 없으면 알림만.
## 받은 것이 모두 다이아면 결과 창 없이 위 줄 다이아 알약으로 보인다 (205 §5)
func _on_purchase_finished(_id: String, granted: bool, items: Array, code: String) -> void:
	if busy.is_showing() and not ctx.restoring:
		busy.hide_busy()
	var msg := purchase_message(granted, code)
	if msg != "":
		toast.show_text(tr(msg))
	if not granted or items.is_empty():
		return
	var dia := LobbyModel.diamonds_only(items)
	if dia > 0:
		diamond_gain(dia)
	else:
		box_result.show_items(BoxOpener.merge(items, ctx.defs), "PURCHASE_DONE")


## 224 §8: 결제 창이 닫히고 서버 확인을 기다린다. 10초 뒤 닫기 (거래는 남아 다음에 다시 보낸다 — 215 §3-2)
func _on_purchase_verifying(_id: String) -> void:
	if not ctx.restoring:
		busy.show_busy(tr("BUSY_PURCHASE"), Callable(), busy.hide_busy)


## 264 §5-2: 광고를 불러오는 동안 기다림 창. 10초 뒤 닫기 = 불러오기 그만 (광고는 실패로 끝난다)
var _ad_busy := false


func _on_ad_loading(on: bool) -> void:
	if on:
		_ad_busy = true
		busy.show_busy(tr("BUSY_AD"), Callable(), _cancel_ad_load)
	elif _ad_busy:
		_ad_busy = false
		busy.hide_busy()


func _cancel_ad_load() -> void:
	_ad_busy = false
	busy.hide_busy()
	ctx.ads.cancel_load()


func _on_restore_finished() -> void:
	busy.hide_busy()
	toast.show_text(tr("RESTORE_DONE"))


## 결제 결과 알림 글자 키 (215 §3-3). "" = 알리지 않음 (스스로 닫음)
static func purchase_message(granted: bool, code: String) -> String:
	if granted:
		return "PURCHASE_DONE"
	match code:
		"CANCELLED":
			return ""
		"PENDING":
			return "PURCHASE_PENDING"
		"UNAVAILABLE":
			return "PURCHASE_UNAVAILABLE"
		"ALREADY_OWNED":
			return "PURCHASE_PENDING_GRANT"
		"VERIFY_UNAVAILABLE":
			return "PURCHASE_LATER"
		"RECEIPT_USED":
			return "PURCHASE_USED"
	return "PURCHASE_FAILED"


## Android 뒤로 가기 (구현사항 17 §5): 맨 위 오버레이를 닫고, 없으면 끝내기 확인
func back() -> void:
	var kids := overlay_root.get_children()
	kids.reverse()
	for n in kids:
		if n is Overlay and n.visible:
			n.close()
			return
	confirm.ask(tr("QUIT_CONFIRM"), func() -> void: quit_requested.emit())


## 튜토리얼 판에서 못 받은 보상을 다시 받는다 (93 §4, 최종 리뷰 I1)
func retry_tutorial_claim() -> void:
	if ctx.profile.settings.get("tutorial_claim", false):
		ctx.claim_tutorial(_on_tutorial_claim)


func _on_tutorial_claim(ok: bool, res: Dictionary) -> void:
	if not ok and res.get("code") != "DENIED":
		return
	ctx.profile.settings["tutorial_claim"] = false
	ctx.save()
	if ok:
		toast.show_text(tr("TUTORIAL_REWARD_GOT"))
		refresh()


## 로비가 열릴 때 (App, 274 §1·§2): 튜토리얼이 끝났고 이 기기에서 처음이면 "이름이 정해졌어요!" 창을 한 번.
## 다른 창(돌아가기 등)이 떠 있으면 이번에는 띄우지 않는다 (다음 로비). 열 때 본 것으로 저장
func offer_nickname_intro() -> void:
	if not ctx.needs_nick_intro():
		return
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			return
	ctx.finish_nick_intro()
	nickname_intro.open()


## 로비가 열릴 때 (App, 179 §4): 새 패치노트를 한 번 연다. 첫 실행은 본 것으로만, 다른 창이 떠 있으면 다음에.
## 이름 정하기 창이 떠 있으면 그 창을 닫을 때 (274 §2)
func offer_patch_notes() -> void:
	var latest := PatchNotes.latest_version()
	if latest == "" or ctx.profile.settings.get("patch_seen", "") == latest:
		return
	if nickname_intro.visible:
		if not nickname_intro.closed.is_connected(offer_patch_notes):
			nickname_intro.closed.connect(offer_patch_notes, CONNECT_ONE_SHOT)
		return
	if not ctx.needs_tutorial():
		for n in overlay_root.get_children():
			if n is Overlay and n.visible:
				return
		patch_notes.open()
	ctx.profile.settings["patch_seen"] = latest
	ctx.save()


## 로비가 열릴 때 (App, 217 §5): 오늘 출석을 받을 수 있으면 출석 창. 튜토리얼 전·다른 창이 떠 있으면 안 열고,
## 패치노트 창(또는 이름 정하기 창, 274 §2)이 떠 있으면 그 창을 닫을 때. 자동으로는 하루 한 번
func offer_attendance() -> void:
	if ctx.needs_tutorial() or not Attendance.can_claim(ctx.profile, ctx.day()) or ctx.attendance_offered_day == ctx.day():
		return
	if nickname_intro.visible:
		if not nickname_intro.closed.is_connected(offer_attendance):
			nickname_intro.closed.connect(offer_attendance, CONNECT_ONE_SHOT)
		return
	if patch_notes.visible:
		if not patch_notes.closed.is_connected(offer_attendance):
			patch_notes.closed.connect(offer_attendance, CONNECT_ONE_SHOT)
		return
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			return
	ctx.attendance_offered_day = ctx.day()
	attendance.open()


## 로비가 열릴 때 (App, 343 §3): 튜토리얼 아닌 판을 처음 끝냈으면 "알림 받을까요?"를 기기마다 한 번. 차례 출석 뒤·계정 연결 권유 앞 —
## 이름·패치노트·출석 창이나 그 밖의 보이는 창이 떠 있으면 그 창을 닫을 때. 열 때 물어본 것으로 저장
func offer_notify_ask() -> void:
	if not is_inside_tree() or notify_ask.visible or not ctx.notify_ask_due():
		return
	for o: Overlay in [nickname_intro, patch_notes, attendance]:
		if o.visible:
			if not o.closed.is_connected(offer_notify_ask):
				o.closed.connect(offer_notify_ask, CONNECT_ONE_SHOT)
			return
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			if not n.closed.is_connected(offer_notify_ask):
				n.closed.connect(offer_notify_ask, CONNECT_ONE_SHOT)
			return
	ctx.mark_notify_asked()
	ctx.telemetry.screen("notify_ask")
	notify_ask.open()


## 알림 받기 → OS 권한 (답이 오면 창을 닫는다 — 그동안 계정 권유·평가 창이 OS 창과 겹치지 않게). 괜찮아요·닫기 → 끔
func _on_notify_answered(yes: bool) -> void:
	ctx.answer_notify_ask(yes, func(_granted: bool) -> void:
		if yes:
			notify_ask.finish())


## 로비가 열릴 때 (App, 338 §3-1): 10웨이브 돌파 계정에 계정 연결을 한 번 권한다. 차례 이름 → 패치노트 → 출석 → 권유 → 평가.
## 서버에 연결 상태를 물어 이미 연결이면 기기 값만 켠다. 답이 실패면 이번엔 넘어간다 (다음 로비에 다시)
func offer_link_nudge() -> void:
	if not ctx.needs_link_nudge():
		return
	ctx.fetch_linked(func(ok: bool, linked: Array) -> void:
		if not ok or not is_inside_tree() or not ctx.needs_link_nudge():
			return
		if not linked.is_empty():
			ctx.finish_link_nudge()
			return
		_open_link_nudge())


## 다른 창(이름·패치노트·출석·우편 등)이 떠 있으면 그 창을 닫을 때 연다. 열 때 본 것으로 저장
func _open_link_nudge() -> void:
	if not is_inside_tree() or link_nudge.visible or not ctx.needs_link_nudge():
		return
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			if not n.closed.is_connected(_open_link_nudge):
				n.closed.connect(_open_link_nudge, CONNECT_ONE_SHOT)
			return
	ctx.finish_link_nudge()
	ctx.telemetry.screen("link_nudge")
	link_nudge.open()


## 로비가 열릴 때 (App, 313 §2-3): 끝난 판이 계기(review_due)를 적어 뒀으면 OS 평가 창을 요청한다. 자동 창 차례의 맨 뒤 —
## 튜토리얼 전은 아니고, 이름·패치노트·출석 창이나 그 밖의 보이는 창(우편함 등)이 떠 있으면 그 창을 닫을 때
func offer_review() -> void:
	if ctx.needs_tutorial() or ctx.review_due() == "":
		return
	for o: Overlay in [nickname_intro, patch_notes, attendance]:
		if o.visible:
			if not o.closed.is_connected(offer_review):
				o.closed.connect(offer_review, CONNECT_ONE_SHOT)
			return
	for n in overlay_root.get_children():
		if n is Overlay and n.visible:
			if not n.closed.is_connected(offer_review):
				n.closed.connect(offer_review, CONNECT_ONE_SHOT)
			return
	ctx.take_review_ask()


## 로비가 열릴 때 (App): 돌아갈 수 있는 판이 있으면 묻는다 (27 §6)
func offer_resume() -> void:
	if ctx.server_url == "":
		return
	var info := ctx.resume.resumable(ctx.server_url)
	if info.is_empty():
		return
	resume_dialog.ask(tr("RESUME_TITLE"), _resume.bind(info))


func _resume(info: Dictionary) -> void:
	_rejoin_deadline = int(info["alive_at"]) + ResumeStore.WAIT_SEC
	_rejoiner = ctx.new_rejoiner()
	_rejoiner.rejoined.connect(func(res: Dictionary) -> void:
		_rejoiner = null
		reconnect.dismiss()
		rejoined.emit(res))
	_rejoiner.failed.connect(func(_code: String) -> void:
		_rejoiner = null
		ctx.resume.clear()
		reconnect.dismiss()
		toast.show_text(tr("REJOIN_FAILED")))
	reconnect.show_seconds(_rejoin_deadline - ctx.now())
	_rejoiner.start(ctx.server_url, info, _rejoin_deadline)


func _on_reconnect_leave() -> void:
	if _rejoiner != null:
		_rejoiner.cancel()
		_rejoiner = null
	ctx.resume.clear()
	reconnect.dismiss()


## 모드 버튼 / 협동 다시 하기. 새 판을 시작하면 돌아갈 판은 버린다 (한 번에 한 판)
func open_mode(mode: String) -> void:
	ctx.resume.clear()
	# 튜토리얼 판은 웨이퍼를 쓰지 않는다. 그 밖은 모자라면 판 대신 충전 창 (119 §4)
	var tutorial := mode == "solo" and ctx.needs_tutorial()
	if not tutorial and not ctx.can_play():
		open_wafers()
		return
	match mode:
		"solo":
			# 튜토리얼 전이면 큰 버튼이 협동 튜토리얼 판 (95 §2, 332 §2)
			play_requested.emit("tutorial" if tutorial else "solo", 0)
		"random":
			matchmaking.begin()
		"friend":
			friend_room.begin()


## 로비를 열 때 오늘의 도전 정보를 한 번 묻는다 (342 §6-1). 버튼이 보일 때만 (서버·열린 계정).
## 실패는 조용히 — 버튼은 두고 오른쪽 글자만 빈다. 튜토리얼을 막 마쳐 버튼이 새로 보이면 그때 (profile_changed)
func query_daily() -> void:
	if _daily_asked or not ctx.daily_visible():
		return
	_daily_asked = true
	ctx.daily_info(Callable(), true)


## 계정이 바뀌어 정보가 비면 (switch_account·새 게스트) 새 계정 것으로 다시 묻는다
func _on_daily_changed() -> void:
	if ctx.daily.is_empty():
		_daily_asked = false
		query_daily()


func open_wafers() -> void:
	wafer_overlay.open_overlay()


## 패스 구매 버튼·최종 보상 판 → 혜택 창 (185 §4-4)
func open_pass_benefits() -> void:
	pass_benefits.open_overlay()


func _process(delta: float) -> void:
	if auto_process:
		step(delta)


## 한 프레임 진행 (테스트가 직접 부른다)
func step(delta: float) -> void:
	if _rejoiner != null:
		_rejoiner.advance(delta)
		if _rejoiner != null:
			reconnect.show_seconds(_rejoin_deadline - ctx.now())
	ctx.matchmaker.advance(delta)
	matchmaking.advance(delta)
	friend_room.advance(delta)
	toast.advance(delta)
	busy.advance(delta)
	daily_overlay.advance(delta)
	ctx.restore_step(delta)
	ambient.advance(delta)
	if _gain_t >= 0.0:
		_gain_t += delta
		_apply_gain()
	if battle_tab.visible:
		battle_tab.advance(delta)
	if units_tab != null and units_tab.is_visible_in_tree():
		units_tab.advance(delta)  # 강화 화살표 흔들림 (205 §2-3)
	# 웨이퍼 칸은 1초마다 (충전이 보이게, 149 §6)
	_wafer_tick += delta
	if _wafer_tick >= 1.0:
		_wafer_tick = 0.0
		var i := LobbyModel.CURRENCIES.find("wafers")
		_set_currency(i, tr("CUR_WAFERS"), ctx.wafer_count(), WaferOverlay.count_text(ctx))
		if wafer_overlay.visible:
			wafer_overlay.refresh()  # 다음 충전 시간은 창에서 본다 (149 리뷰 M-1)
	_update_guide(delta)


## 튜토리얼 전·전투 탭·팝업 없음일 때만 큰 시작 버튼 안내 (95 §2, 332 §2)
func _update_guide(delta: float) -> void:
	var show := ctx.needs_tutorial() and tab == TAB_BATTLE
	if show:
		for n in overlay_root.get_children():
			if n is Overlay and n.visible:
				show = false
				break
	if not show:
		guide_view.hide_step()
		return
	var b := battle_tab.solo_button
	guide_view.show_step(tr("GUIDE_LOBBY_START"), Rect2(b.global_position - global_position, b.size))
	guide_view.advance(delta)


func _skip_tutorial() -> void:
	ctx.finish_guide()
	guide_view.hide_step()
	offer_nickname_intro()  # 건너뛴 사람도 이름은 지금 (274 §1)


## 아이콘이 있으면 숫자만, 없으면 이름도 (61 §3 — 에셋이 빠져도 뜻이 남게). text가 있으면 숫자 대신 (웨이퍼 n/최대)
func _set_currency(i: int, cur_name: String, amount: int, text: String = "") -> void:
	var lb := currency_labels[i]
	var shown := LobbyModel.short_amount(amount) if text == "" else text
	if currency_icons[i].texture:
		lb.text = shown
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lb.position = Vector2(CUR_LABEL_X, 0)
		lb.size = Vector2(_label_w(i), PILL_H)
		UiKit.fit(lb, CUR_FONT)  # 큰 수는 줄여서 칸 안 (105 §2)
	else:
		# 크기를 먼저: 큰 글자로 두 줄을 넣으면 Label이 칸보다 커진 채 남는다 (105 §2)
		lb.add_theme_font_size_override("font_size", UiTheme.fs(16))
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.text = "%s\n%s" % [cur_name, shown]
		lb.position = Vector2(14, 2)
		lb.size = Vector2(currency_chips[i].size.x - 28, PILL_H - 4)


## 닉네임 저장 실패 알림: 5초 안에 또 바꾸면 TOO_SOON (287 §2-3)
func _on_nick_save_failed(code: String) -> void:
	toast.show_text(tr("NICK_TOO_SOON" if code == "TOO_SOON" else "NICK_SAVE_FAIL"))
