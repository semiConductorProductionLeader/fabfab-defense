class_name UpgradeOverlay
extends Overlay
## 등급 강화 (구현사항 09 §8): 등급 5줄 — 현재 단계/최대, 다음 비용(칩), 보유 칩. 최대거나 칩 부족이면 비활성.
## 위에 칩 뽑기 버튼 (129 §3): 코인을 내고 칩을 뽑는다. 뽑은 결과는 그 아래 한 줄로 잠깐.
## 193 §4: 보유 칩 옆 칩 그림, 등급 줄마다 둥근 판, 단계는 점(찬 점 = 등급 색) + 작은 "lv/max".

signal upgrade_pressed(grade: int)
signal draw_pressed

## 뽑은 결과 글자가 보이는 시간 (초)
const DRAW_SHOW := 1.4
## 대박 글자 (크림 바탕에서 읽히게 짙은 주황)
const JACKPOT := Color(0.85, 0.35, 0.02)
## 빈 단계 점
const PIP_OFF := Color(UiTheme.INK, 0.15)
## 단계 점: 지름·사이·시작 x·점 줄 폭 (193 §4)
const PIP := 36.0
const PIP_GAP := 12.0
const PIP_X := 290.0
const PIPS_W := 228.0

var chips_label: Label
var chip_icon: TextureRect
var draw_button: UiButton
var draw_result: Label
## 등급 이름 글자 (69 §4 외곽선)
var grade_names: Array[Label] = []
## 등급 줄 판
var row_plates: Array[Panel] = []
## 등급마다 단계 점 (grade_upgrade_max개)
var level_pips: Array = []
## 작은 "lv/max"
var level_texts: Array[Label] = []
## 등급마다 마지막으로 칠한 [lv, max] — refresh가 매 프레임 불려도 같으면 다시 칠하지 않는다 (최종 리뷰 I-2)
var _pip_state: Array = [[], [], [], [], []]
var _buttons: Array[Button] = []
var _draw_tween: Tween


func _init() -> void:
	super()
	build_panel(Vector2(60, 360), Vector2(960, 1040), tr("UPGRADE"))
	chip_icon = UiKit.icon_rect(panel, Vector2(30, 117), Vector2(56, 56), "chip")
	chips_label = UiKit.label(panel, Vector2(96, 110), Vector2(374, 70), 36)
	draw_button = UiKit.button(panel, Vector2(480, 100), Vector2(450, 90), "", 32, "coin", &"PrimaryButton")
	draw_button.pressed.connect(func() -> void: draw_pressed.emit())
	draw_result = UiKit.label(panel, Vector2(30, 190), Vector2(900, 70), 34, HORIZONTAL_ALIGNMENT_CENTER)
	draw_result.visible = false
	for g in 5:
		var y := 280 + g * 145
		row_plates.append(_round(Vector2(20, y - 4), Vector2(920, 128), Color(UiTheme.INK, 0.06), 20))
		level_pips.append([])
		# 단계 글자와 띄우도록 250칸에 맞춘다 (107 §1)
		var name := UiKit.label(panel, Vector2(30, y), Vector2(250, 120), 36)
		name.text = tr("GRADE_%d" % g)
		UiKit.fit(name, 36)
		UiKit.grade_text(name, g)
		grade_names.append(name)
		var lt := UiKit.label(panel, Vector2(530, y), Vector2(64, 120), 30, HORIZONTAL_ALIGNMENT_CENTER)
		lt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lt.add_theme_color_override("font_color", UiTheme.DIM_INK)
		level_texts.append(lt)
		var b := UiKit.button(panel, Vector2(600, y + 10), Vector2(330, 100), "", 32, "chip")
		b.pressed.connect(func() -> void: upgrade_pressed.emit(g))
		_buttons.append(b)


func open() -> void:
	draw_result.visible = false
	super.open()


func refresh(state: MatchState, defs: Defs, zone: int) -> void:
	var p := state.players[zone]
	var mx := defs.rules.grade_upgrade_max
	chips_label.text = tr("CHIPS").format({"n": p.chips})
	var dc := ChipSystem.cost(defs, p)
	draw_button.text = tr("CHIP_DRAW").format({"n": dc})
	draw_button.disabled = p.coins < dc
	for g in 5:
		var lv: int = p.grade_levels[g]
		if _pip_state[g] != [lv, mx]:
			_pip_state[g] = [lv, mx]
			level_texts[g].text = "%d/%d" % [lv, mx]
			UiKit.fit(level_texts[g], 30)
			_set_pips(g, lv, mx)
		if lv >= mx:
			_buttons[g].text = tr("UPGRADE_MAX")
			_buttons[g].disabled = true
		else:
			var cost: int = defs.rules.grade_upgrade_chip_costs[g][lv]
			_buttons[g].text = tr("UPGRADE_COST").format({"n": cost})
			_buttons[g].disabled = p.chips < cost


## 뽑은 칩 수를 잠깐 보여 준다. 표의 가장 큰 칸이면 "대박" (129 §3)
func show_draw(chips: int, best: bool) -> void:
	draw_result.text = tr("CHIP_JACKPOT" if best else "CHIP_DRAWN").format({"n": chips})
	if best:
		draw_result.add_theme_color_override("font_color", JACKPOT)
	else:
		draw_result.remove_theme_color_override("font_color")
	draw_result.add_theme_font_size_override("font_size", 40 if best else 34)
	draw_result.visible = true
	draw_result.modulate.a = 1.0
	if _draw_tween != null:
		_draw_tween.kill()
	_draw_tween = create_tween()
	_draw_tween.tween_interval(DRAW_SHOW * 0.6)
	_draw_tween.tween_property(draw_result, "modulate:a", 0.0, DRAW_SHOW * 0.4)
	_draw_tween.tween_callback(func() -> void: draw_result.visible = false)


## 점 개수를 max에 맞추고(모자라면 만들고 남으면 지움) 찬 점을 칠한다. 점이 많으면 지름을 줄여 같은 폭에
func _set_pips(g: int, lv: int, mx: int) -> void:
	var pips: Array = level_pips[g]
	while pips.size() < mx:
		pips.append(_round(Vector2.ZERO, Vector2(PIP, PIP), PIP_OFF, int(PIP / 2)))
	while pips.size() > mx:
		(pips.pop_back() as Panel).queue_free()
	var d := minf(PIP, (PIPS_W - PIP_GAP * (mx - 1)) / maxf(1.0, mx))
	var plate := row_plates[g]
	var cy := plate.position.y + plate.size.y / 2.0
	for i in pips.size():
		var pip: Panel = pips[i]
		pip.position = Vector2(PIP_X + i * (d + PIP_GAP), cy - d / 2.0)
		pip.size = Vector2(d, d)
		var sb := pip.get_theme_stylebox(&"panel") as StyleBoxFlat
		var on := i < lv
		sb.bg_color = ViewPalette.grade_color(g) if on else PIP_OFF
		sb.set_border_width_all(3 if on else 0)
		sb.set_corner_radius_all(int(d / 2))


func pip_color(g: int, i: int) -> Color:
	return ((level_pips[g][i] as Panel).get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color


func _round(pos: Vector2, sz: Vector2, color: Color, radius: int) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = UiTheme.INK
	sb.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", sb)
	panel.add_child(p)
	return p


func upgrade_button(g: int) -> Button:
	return _buttons[g]
