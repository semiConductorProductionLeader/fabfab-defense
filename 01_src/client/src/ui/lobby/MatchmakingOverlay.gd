class_name MatchmakingOverlay
extends Overlay
## 랜덤 매칭 대기 (구현사항 15 §6): 경과 시간, 취소, 혼자 시작. 닫으면 매칭을 취소한다.
## 195 §3: 시간 위에 찾는 중 마스코트(랜덤 매칭 그림)가 위아래로 흔들린다 (advance로 움직여 테스트가 본다).
## 272 §4-5: 시간 아래 "내 이름 …" 작은 줄. 성사되면 FOUND_SEC 동안 "동료를 찾았어요!" + 동료 이름을 보인 뒤 판을 연다.

signal matched(local_player: int)
signal solo_requested

## 마스코트 그림: 위치·크기, 흔들림 폭·주기(초)
const ICON_Y := 118.0
const ICON_SIZE := 128.0
const BOB_AMP := 8.0
const BOB_PERIOD := 1.2
## 매칭 성사 판 길이 (272 §4-5). 두 기기가 같은 만큼 늦게 열어 락스텝에는 차이가 없다
const FOUND_SEC := 1.2

var ctx: MetaContext
var search_icon: TextureRect
var elapsed_label: Label
## 매칭 실패 글자 (서버 연결 실패 등, 구현사항 25 §6)
var error_label: Label
var cancel_button: Button
var solo_button: Button
## 내 닉네임 줄 (272 §4-5)
var my_name_label: Label
## 성사 판: 동료 이름 (큰 글)
var found_tag: NameTag
## 성사 판 남은 초 (−1 = 아님), 넘길 자리
var _found_left := -1.0
var _found_lp := 0
var _active := false
var _elapsed := 0.0
## 플레이 기록 (262 §3): 기다림을 아직 적지 않았나, 시작 시각 (ms)
var _wait_open := false
var _wait_started := 0


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 530), Vector2(900, 760), tr("MATCHING"))
	close_button.visible = false
	search_icon = UiKit.icon_rect(panel, Vector2((900 - ICON_SIZE) / 2.0, ICON_Y), Vector2(ICON_SIZE, ICON_SIZE), "mode_random")
	elapsed_label = UiKit.label(panel, Vector2(30, 262), Vector2(840, 110), 60, HORIZONTAL_ALIGNMENT_CENTER)
	elapsed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	my_name_label = UiKit.label(panel, Vector2(30, 368), Vector2(840, 50), 28, HORIZONTAL_ALIGNMENT_CENTER)
	my_name_label.add_theme_color_override("font_color", UiTheme.DIM_INK)
	found_tag = NameTag.make(panel, Vector2(30, 290), Vector2(840, 120), 56, false)
	found_tag.visible = false
	error_label = UiKit.label(panel, Vector2(30, 425), Vector2(840, 90), 36, HORIZONTAL_ALIGNMENT_CENTER)
	error_label.add_theme_color_override("font_color", UiTheme.DANGER_INK)
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cancel_button = UiKit.button(panel, Vector2(60, 540), Vector2(370, 130), tr("CANCEL"), 42)
	solo_button = UiKit.button(panel, Vector2(470, 540), Vector2(370, 130), tr("START_SOLO"), 42)
	cancel_button.pressed.connect(close)
	solo_button.pressed.connect(func() -> void:
		_end_wait("solo")
		close()
		solo_requested.emit())
	ctx.matchmaker.matched.connect(_on_matched)
	ctx.matchmaker.failed.connect(_on_failed)


func begin() -> void:
	_active = true
	_elapsed = 0.0
	_show_found(false)
	search_icon.position.y = ICON_Y
	error_label.text = ""
	my_name_label.text = my_name_text(ctx)
	_show_elapsed()
	open()
	_wait_open = true
	_wait_started = Time.get_ticks_msec()
	ctx.matchmaker.find_random(ctx.profile.difficulty)


## "내 이름 반짝이는 구리 #4821" (닉네임이 없으면 "")
static func my_name_text(p_ctx: MetaContext) -> String:
	var t := Nickname.full_text(p_ctx.profile.nickname)
	return "" if t == "" else tr_static("MY_NAME").format({"name": t})


static func tr_static(key: String) -> String:
	return TranslationServer.translate(key)


func advance(delta: float) -> void:
	if _found_left >= 0.0:
		_found_left -= delta
		if _found_left < 0.0:
			_finish_found()
		return
	if _active:
		_elapsed += delta
		_show_elapsed()
		search_icon.position.y = ICON_Y - sin(_elapsed * TAU / BOB_PERIOD) * BOB_AMP


func _show_elapsed() -> void:
	var s := int(_elapsed)
	elapsed_label.text = "%d:%02d" % [s / 60, s % 60]


## 기다림이 끝났다: 한 번만 적는다 (matched · cancel · solo · fail)
func _end_wait(result: String) -> void:
	if not _wait_open:
		return
	_wait_open = false
	ctx.telemetry.track("match_wait", "random", result, Time.get_ticks_msec() - _wait_started)


func close() -> void:
	if _found_left >= 0.0:
		return  # 성사 판은 닫지 않는다: 판은 이미 열렸다 (서버가 상대에게도 판을 보냈다)
	_end_wait("cancel")
	if _active:
		_active = false
		ctx.matchmaker.cancel()
	super()


func _on_matched(lp: int) -> void:
	if not _active:
		return
	_active = false
	_end_wait("matched")
	_found_lp = lp
	_found_left = FOUND_SEC
	_show_found(true)
	found_tag.set_nick(ctx.matchmaker.partner_name(lp), tr("PARTNER"))


## 성사 판이 끝났다: 창을 닫고 판을 연다
func _finish_found() -> void:
	_found_left = -1.0
	_show_found(false)
	close()
	matched.emit(_found_lp)


func is_found() -> bool:
	return _found_left >= 0.0


func _show_found(on: bool) -> void:
	set_title(tr("MATCH_FOUND" if on else "MATCHING"))
	search_icon.texture = UiKit.icon("partner" if on else "mode_random")
	search_icon.position.y = ICON_Y
	found_tag.visible = on
	for c: Control in [elapsed_label, my_name_label, error_label, cancel_button, solo_button]:
		c.visible = not on


## 매칭이 멈췄다: 오류를 보이고 기다리지 않는다 (취소·혼자 시작은 그대로)
func _on_failed(reason: String) -> void:
	if not _active:
		return
	_active = false
	_end_wait("fail")
	error_label.text = tr(reason).format(ctx.matchmaker.fail_args)
