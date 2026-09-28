class_name Hud
extends Control
## 상단 HUD (구현사항 09 §6, 19 §2, 57): 아이콘 칩(웨이브·남은 시간·빠른 처치·공동 카운터), 배속 버튼, 메뉴 버튼.
## 203 §3 (10h): 칩은 남색 금속판 알약(MetalPill), 큰 아이콘이 왼쪽으로 튀어나오고 흰 굵은 글자.

## 57 §2: 이 HUD에서 처음 쓰는 아이콘
const NEW_ICONS: Array[String] = ["wave", "clock", "fast", "menu"]
## 57 §4: 보스 웨이브 시간 칩, 카운터 위험도 막대 색 (보통·주의·위험)
const BOSS_CHIP := Color(0.65, 0.1625, 0.1625)  # ViewPalette.DANGER.darkened(0.35)
const GAUGE_COLORS: Array[Color] = [Color("7be07b"), ViewPalette.WARN, ViewPalette.DANGER]
const CHIP_Y := 10
const CHIP_H := 96
## 203 §3: 알약 자리·아이콘·글자 칸 (알약 기준)
const PILL_Y := 16.0
const PILL_H := 72.0
const ICON_PX := 72
const ICON_OUT := 24.0
const LABEL_X := 50.0
const LABEL_PAD := 14.0
const FONT := 32
## 묶음(아이콘 + 알약) x·폭: 웨이브·시간·빠른 처치·카운터
const GROUPS := [[8, 194], [208, 188], [402, 168], [576, 234]]
## 카운터 알약: 글자 칸 높이(위로 올림), 막대 y·높이·오른쪽 여백
const COUNTER_LABEL_H := 56.0
const GAUGE_Y := 52.0
const GAUGE_H := 8.0
const GAUGE_RIGHT := 20.0

var wave_chip: Panel
var time_chip: Panel
var fast_chip: Panel
var counter_chip: Panel
var wave_label: Label
var time_label: Label
## 빠른 처치 남은 초 글자 크기 (넘치면 줄임, 105 §2)
const FAST_FONT := 32
var fast_label: Label
## HUD 바탕 (위로 TOP_BLEED만큼 화면 밖·안전 영역 여백까지)
var bg_panel: Panel
## 안전 영역 위 여백(노치)을 덮는 높이. 여백보다 넉넉히 (가장 긴 기기 여백 ~150 가상 px)
const TOP_BLEED := 400.0
var counter_label: Label
## 카운터 위험도 막대: 바탕과 채움
var counter_gauge: ColorRect
var counter_fill: ColorRect
var speed_button: Button
var menu_button: Button
## 재접속 대기 줄 (구현사항 11 §9): HUD 바로 아래
var status_label: Label
## 바탕 회로기판 무늬 (텍스처가 없으면 null)
var pcb: TextureRect
## HUD 아래 경고 줄무늬 (구현사항 45 §4-1). 텍스처가 없으면 null
var stripe: TextureRect


func _init() -> void:
	position = Vector2.ZERO
	size = Vector2(1080, 130)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 바탕은 위로 TOP_BLEED 더 칠한다: 노치·상태 표시줄 여백까지 HUD 민트가 이어진다 (203 §13)
	bg_panel = UiKit.panel(self, Vector2(0, -TOP_BLEED), size + Vector2(0, TOP_BLEED), UiTheme.PANEL)
	pcb = FactoryDeco.pcb_fill(bg_panel)
	stripe = FactoryDeco.hazard_strip(self, Vector2(0, size.y), size.x)
	wave_chip = _chip(0, "wave")
	wave_label = _chip_label(wave_chip, FONT)
	time_chip = _chip(1, "clock")
	time_label = _chip_label(time_chip, FONT)
	fast_chip = _chip(2, "speed")
	fast_label = _chip_label(fast_chip, FAST_FONT)
	fast_chip.visible = false
	counter_chip = _chip(3, "enemy")
	counter_label = _chip_label(counter_chip, FONT)
	counter_label.size.y = COUNTER_LABEL_H
	counter_gauge = ColorRect.new()
	counter_gauge.color = Color(0, 0, 0, 0.45)
	counter_gauge.position = Vector2(LABEL_X, GAUGE_Y)
	counter_gauge.size = Vector2(counter_chip.size.x - LABEL_X - GAUGE_RIGHT, GAUGE_H)
	counter_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter_chip.add_child(counter_gauge)
	counter_fill = ColorRect.new()
	counter_fill.color = GAUGE_COLORS[0]
	counter_fill.size = Vector2(0, counter_gauge.size.y)
	counter_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter_gauge.add_child(counter_fill)
	# 배속·메뉴는 누르는 것이라 젤리 버튼 그대로 (203 §3)
	speed_button = UiKit.button(self, Vector2(818, CHIP_Y), Vector2(136, CHIP_H), "1×", 36, "fast")
	menu_button = UiKit.icon_button(self, Vector2(962, CHIP_Y), Vector2(110, CHIP_H), "menu")
	menu_button.tooltip_text = tr("MENU")
	status_label = UiKit.label(self, Vector2(0, 135), Vector2(1080, 50), 32, HORIZONTAL_ALIGNMENT_CENTER)
	status_label.modulate = ViewPalette.WARN
	status_label.visible = false


## 묶음 i의 알약 (203 §3): 아이콘은 알약 왼쪽으로 ICON_OUT 튀어나온다
func _chip(i: int, icon_name: String) -> Panel:
	var g: Array = GROUPS[i]
	var p := MetalPill.make(self, Vector2(g[0] + ICON_OUT, PILL_Y), Vector2(g[1] - ICON_OUT, PILL_H), MetalPill.BG, LABEL_X)
	MetalPill.icon(p, icon_name, ICON_PX, ICON_OUT)
	return p


func _chip_label(chip: Panel, font_size: int) -> Label:
	var l := MetalPill.label(chip, Vector2(LABEL_X, 0), Vector2(chip.size.x - LABEL_X - LABEL_PAD, PILL_H), font_size)
	l.clip_text = true  # 칸 폭 고정 — 넘치면 refresh의 UiKit.fit이 글자를 줄인다
	return l


func refresh(state: MatchState, defs: Defs) -> void:
	wave_label.text = "%d/%d" % [maxi(1, state.wave.number), defs.rules.wave_count]
	UiKit.fit(wave_label, FONT)
	time_label.text = tr("TIME_SEC").format({"n": HudModel.seconds_left(state, defs)})
	UiKit.fit(time_label, FONT)
	# 보스 웨이브는 빨간 알약 + 흰 글자 (57 §4, 203 §3-1)
	MetalPill.set_bg(time_chip, BOSS_CHIP if state.wave.is_boss else MetalPill.BG)
	var fast := HudModel.fast_kill_seconds_left(state, defs)
	fast_chip.visible = fast >= 0
	if fast >= 0:
		fast_label.text = tr("TIME_SEC").format({"n": fast})
		UiKit.fit(fast_label, FAST_FONT)
	var n := state.enemies.size()
	counter_label.text = "%d/%d" % [n, state.counter_limit]
	UiKit.fit(counter_label, FONT)
	var level := HudModel.counter_level(state)
	# 어두운 알약 위: 보통 흰색, 주의·위험은 밝은 주황·빨강 (203 §3-1, 09 §6)
	if level == 0:
		counter_label.remove_theme_color_override("font_color")
	else:
		counter_label.add_theme_color_override("font_color", [ViewPalette.WARN, ViewPalette.DANGER][level - 1])
	var ratio := 0.0 if state.counter_limit <= 0 else minf(1.0, float(n) / state.counter_limit)
	counter_fill.size.x = floorf(counter_gauge.size.x * ratio)
	counter_fill.color = GAUGE_COLORS[level]
	speed_button.text = "%d×" % state.speed


## 끊긴 동료의 재접속 대기 남은 초. 음수면 줄을 숨긴다
func set_reconnect_seconds(n: int) -> void:
	status_label.visible = n >= 0
	if n >= 0:
		status_label.text = tr("RECONNECT_WAIT").format({"n": n})
