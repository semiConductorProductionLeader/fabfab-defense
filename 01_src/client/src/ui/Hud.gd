class_name Hud
extends Control
## 상단 HUD (구현사항 09 §6, 19 §2, 57): 아이콘 칩(웨이브·남은 시간·빠른 처치·공동 카운터), 배속 버튼, 메뉴 버튼.

## 57 §2: 이 HUD에서 처음 쓰는 아이콘
const NEW_ICONS: Array[String] = ["wave", "clock", "fast", "menu"]
## 57 §4: 보스 웨이브 시간 칩, 카운터 위험도 막대 색 (보통·주의·위험)
const BOSS_CHIP := Color(0.65, 0.1625, 0.1625)  # ViewPalette.DANGER.darkened(0.35)
const GAUGE_COLORS: Array[Color] = [Color("7be07b"), ViewPalette.WARN, ViewPalette.DANGER]
const CHIP_Y := 10
const CHIP_H := 96

var wave_chip: Panel
var time_chip: Panel
var fast_chip: Panel
var counter_chip: Panel
var wave_label: Label
var time_label: Label
## 빠른 처치 남은 초 글자 크기 (넘치면 줄임, 105 §2)
const FAST_FONT := 30
var fast_label: Label
var counter_label: Label
## 카운터 위험도 막대: 바탕과 채움
var counter_gauge: ColorRect
var counter_fill: ColorRect
var speed_button: Button
var menu_button: Button
## 재접속 대기 줄 (구현사항 11 §9): HUD 바로 아래
var status_label: Label
## HUD 아래 경고 줄무늬 (구현사항 45 §4-1). 텍스처가 없으면 null
var stripe: TextureRect


func _init() -> void:
	position = Vector2.ZERO
	size = Vector2(1080, 130)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.panel(self, Vector2.ZERO, size, UiTheme.PANEL)
	stripe = FactoryDeco.hazard_strip(self, Vector2(0, size.y), size.x)
	wave_chip = _chip(12, 184, "wave")
	wave_label = _chip_label(wave_chip, 36)
	time_chip = _chip(204, 170, "clock")
	time_label = _chip_label(time_chip, 36)
	fast_chip = _chip(382, 150, "speed")
	fast_label = _chip_label(fast_chip, FAST_FONT)
	fast_chip.visible = false
	counter_chip = _chip(540, 240, "enemy")
	counter_label = _chip_label(counter_chip, 32)
	counter_label.position.y -= 8
	var cy := _chip_cy()
	counter_gauge = ColorRect.new()
	counter_gauge.color = Color(0, 0, 0, 0.35)
	counter_gauge.position = Vector2(60, cy + 16)
	counter_gauge.size = Vector2(counter_chip.size.x - 74, 10)
	counter_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter_chip.add_child(counter_gauge)
	counter_fill = ColorRect.new()
	counter_fill.color = GAUGE_COLORS[0]
	counter_fill.size = Vector2(0, counter_gauge.size.y)
	counter_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter_gauge.add_child(counter_fill)
	speed_button = UiKit.button(self, Vector2(788, CHIP_Y), Vector2(150, CHIP_H), "2×", 36, "fast")
	menu_button = UiKit.icon_button(self, Vector2(946, CHIP_Y), Vector2(120, CHIP_H), "menu")
	menu_button.tooltip_text = tr("MENU")
	status_label = UiKit.label(self, Vector2(0, 135), Vector2(1080, 50), 32, HORIZONTAL_ALIGNMENT_CENTER)
	status_label.modulate = ViewPalette.WARN
	status_label.visible = false


## 칩 안 가운데 높이 (칩 기준). 버튼 내용 칸 가운데와 같은 식 (57 §3)
static func _chip_cy() -> float:
	return (8 + CHIP_H - 21) / 2.0


func _chip(x: int, w: int, icon_name: String) -> Panel:
	var p := UiKit.panel(self, Vector2(x, CHIP_Y), Vector2(w, CHIP_H), UiTheme.SLOT)
	UiKit.icon_rect(p, Vector2(12, floorf(_chip_cy() - 20)), Vector2(40, 40), icon_name)
	return p


func _chip_label(chip: Panel, font_size: int) -> Label:
	var l := UiKit.label(chip, Vector2(60, floorf(_chip_cy() - 30)), Vector2(chip.size.x - 70, 60), font_size)
	l.clip_text = true  # 칸 폭 고정 — 넘치면 refresh의 UiKit.fit이 글자를 줄인다
	return l


func refresh(state: MatchState, defs: Defs) -> void:
	wave_label.text = "%d/%d" % [maxi(1, state.wave.number), defs.rules.wave_count]
	UiKit.fit(wave_label, 36)
	time_label.text = tr("TIME_SEC").format({"n": HudModel.seconds_left(state, defs)})
	UiKit.fit(time_label, 36)
	# 보스 웨이브는 빨간 칩 + 흰 글자 (57 §4)
	UiKit.set_panel_color(time_chip, BOSS_CHIP if state.wave.is_boss else UiTheme.SLOT)
	var fast := HudModel.fast_kill_seconds_left(state, defs)
	fast_chip.visible = fast >= 0
	if fast >= 0:
		fast_label.text = tr("TIME_SEC").format({"n": fast})
		UiKit.fit(fast_label, FAST_FONT)
	var n := state.enemies.size()
	counter_label.text = "%d/%d" % [n, state.counter_limit]
	var level := HudModel.counter_level(state)
	# 크림 칩 위: 보통은 테마 INK, 주의·위험은 진한 주황·빨강 (63 §4-4)
	if level == 0:
		counter_label.remove_theme_color_override("font_color")
	else:
		counter_label.add_theme_color_override("font_color", [UiTheme.WARN_INK, UiTheme.DANGER_INK][level - 1])
	var ratio := 0.0 if state.counter_limit <= 0 else minf(1.0, float(n) / state.counter_limit)
	counter_fill.size.x = floorf(counter_gauge.size.x * ratio)
	counter_fill.color = GAUGE_COLORS[level]
	speed_button.text = "%d×" % state.speed


## 끊긴 동료의 재접속 대기 남은 초. 음수면 줄을 숨긴다
func set_reconnect_seconds(n: int) -> void:
	status_label.visible = n >= 0
	if n >= 0:
		status_label.text = tr("RECONNECT_WAIT").format({"n": n})
