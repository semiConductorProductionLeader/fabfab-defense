class_name Hud
extends Control
## 상단 HUD (구현사항 09 §6): 웨이브, 남은 시간, 빠른 처치, 공동 카운터, 배속 버튼.

var wave_label: Label
var time_label: Label
var fast_label: Label
var counter_label: Label
var speed_button: Button
## 재접속 대기 줄 (구현사항 11 §9): HUD 바로 아래
var status_label: Label


func _init() -> void:
	position = Vector2.ZERO
	size = Vector2(1080, 130)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.panel(self, Vector2.ZERO, size, Color(0.05, 0.06, 0.08, 0.95))
	wave_label = UiKit.label(self, Vector2(24, 20), Vector2(220, 90), 44)
	time_label = UiKit.label(self, Vector2(250, 20), Vector2(150, 90), 40)
	fast_label = UiKit.label(self, Vector2(400, 20), Vector2(260, 90), 30)
	UiKit.icon_rect(self, Vector2(660, 35), Vector2(60, 60), "enemy")
	counter_label = UiKit.label(self, Vector2(725, 20), Vector2(180, 90), 40)
	speed_button = UiKit.button(self, Vector2(915, 20), Vector2(145, 90), "2×", 40)
	status_label = UiKit.label(self, Vector2(0, 135), Vector2(1080, 50), 32, HORIZONTAL_ALIGNMENT_CENTER)
	status_label.modulate = ViewPalette.WARN
	status_label.visible = false


func refresh(state: MatchState, defs: Defs) -> void:
	wave_label.text = "W %d/%d" % [maxi(1, state.wave.number), defs.rules.wave_count]
	time_label.text = tr("TIME_SEC").format({"n": HudModel.seconds_left(state, defs)})
	time_label.modulate = ViewPalette.DANGER if state.wave.is_boss else Color.WHITE
	var fast := HudModel.fast_kill_seconds_left(state, defs)
	fast_label.visible = fast >= 0
	if fast >= 0:
		fast_label.text = tr("FAST_SEC").format({"n": fast})
	counter_label.text = "%d/%d" % [state.enemies.size(), state.counter_limit]
	counter_label.modulate = [Color.WHITE, ViewPalette.WARN, ViewPalette.DANGER][HudModel.counter_level(state)]
	speed_button.text = "%d×" % state.speed


## 끊긴 동료의 재접속 대기 남은 초. 음수면 줄을 숨긴다
func set_reconnect_seconds(n: int) -> void:
	status_label.visible = n >= 0
	if n >= 0:
		status_label.text = tr("RECONNECT_WAIT").format({"n": n})
