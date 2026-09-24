class_name MatchmakingOverlay
extends Overlay
## 랜덤 매칭 대기 (구현사항 15 §6): 경과 시간, 취소, 혼자 시작. 닫으면 매칭을 취소한다.

signal matched(local_player: int)
signal solo_requested

var ctx: MetaContext
var elapsed_label: Label
## 매칭 실패 글자 (서버 연결 실패 등, 구현사항 25 §6)
var error_label: Label
var cancel_button: Button
var solo_button: Button
var _active := false
var _elapsed := 0.0


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(Vector2(90, 560), Vector2(900, 700), tr("MATCHING"))
	close_button.visible = false
	elapsed_label = UiKit.label(panel, Vector2(30, 180), Vector2(840, 160), 80, HORIZONTAL_ALIGNMENT_CENTER)
	error_label = UiKit.label(panel, Vector2(30, 360), Vector2(840, 90), 36, HORIZONTAL_ALIGNMENT_CENTER)
	error_label.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cancel_button = UiKit.button(panel, Vector2(60, 480), Vector2(370, 130), tr("CANCEL"), 42)
	solo_button = UiKit.button(panel, Vector2(470, 480), Vector2(370, 130), tr("START_SOLO"), 42)
	cancel_button.pressed.connect(close)
	solo_button.pressed.connect(func() -> void:
		close()
		solo_requested.emit())
	ctx.matchmaker.matched.connect(_on_matched)
	ctx.matchmaker.failed.connect(_on_failed)


func begin() -> void:
	_active = true
	_elapsed = 0.0
	error_label.text = ""
	_show_elapsed()
	open()
	ctx.matchmaker.find_random(ctx.profile.difficulty)


func advance(delta: float) -> void:
	if _active:
		_elapsed += delta
		_show_elapsed()


func _show_elapsed() -> void:
	var s := int(_elapsed)
	elapsed_label.text = "%d:%02d" % [s / 60, s % 60]


func close() -> void:
	if _active:
		_active = false
		ctx.matchmaker.cancel()
	super()


func _on_matched(lp: int) -> void:
	if not _active:
		return
	_active = false
	close()
	matched.emit(lp)


## 매칭이 멈췄다: 오류를 보이고 기다리지 않는다 (취소·혼자 시작은 그대로)
func _on_failed(reason: String) -> void:
	if not _active:
		return
	_active = false
	error_label.text = tr(reason).format(ctx.matchmaker.fail_args)
