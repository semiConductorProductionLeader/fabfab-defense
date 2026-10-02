class_name MatchmakingOverlay
extends Overlay
## 랜덤 매칭 대기 (구현사항 15 §6): 경과 시간, 취소, 혼자 시작. 닫으면 매칭을 취소한다.
## 195 §3: 시간 위에 찾는 중 마스코트(랜덤 매칭 그림)가 위아래로 흔들린다 (advance로 움직여 테스트가 본다).

signal matched(local_player: int)
signal solo_requested

## 마스코트 그림: 위치·크기, 흔들림 폭·주기(초)
const ICON_Y := 118.0
const ICON_SIZE := 128.0
const BOB_AMP := 8.0
const BOB_PERIOD := 1.2

var ctx: MetaContext
var search_icon: TextureRect
var elapsed_label: Label
## 매칭 실패 글자 (서버 연결 실패 등, 구현사항 25 §6)
var error_label: Label
var cancel_button: Button
var solo_button: Button
var _active := false
var _elapsed := 0.0
## 플레이 기록 (262 §3): 기다림을 아직 적지 않았나, 시작 시각 (ms)
var _wait_open := false
var _wait_started := 0


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 560), Vector2(900, 700), tr("MATCHING"))
	close_button.visible = false
	search_icon = UiKit.icon_rect(panel, Vector2((900 - ICON_SIZE) / 2.0, ICON_Y), Vector2(ICON_SIZE, ICON_SIZE), "mode_random")
	elapsed_label = UiKit.label(panel, Vector2(30, 270), Vector2(840, 110), 60, HORIZONTAL_ALIGNMENT_CENTER)
	elapsed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	error_label = UiKit.label(panel, Vector2(30, 382), Vector2(840, 90), 36, HORIZONTAL_ALIGNMENT_CENTER)
	error_label.add_theme_color_override("font_color", UiTheme.DANGER_INK)
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cancel_button = UiKit.button(panel, Vector2(60, 480), Vector2(370, 130), tr("CANCEL"), 42)
	solo_button = UiKit.button(panel, Vector2(470, 480), Vector2(370, 130), tr("START_SOLO"), 42)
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
	search_icon.position.y = ICON_Y
	error_label.text = ""
	_show_elapsed()
	open()
	_wait_open = true
	_wait_started = Time.get_ticks_msec()
	ctx.matchmaker.find_random(ctx.profile.difficulty)


func advance(delta: float) -> void:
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
	close()
	matched.emit(lp)


## 매칭이 멈췄다: 오류를 보이고 기다리지 않는다 (취소·혼자 시작은 그대로)
func _on_failed(reason: String) -> void:
	if not _active:
		return
	_active = false
	_end_wait("fail")
	error_label.text = tr(reason).format(ctx.matchmaker.fail_args)
