class_name UpgradeOverlay
extends Overlay
## 등급 강화 (구현사항 09 §8): 등급 5줄 — 현재 단계/최대, 다음 비용(칩), 보유 칩.
## 위에 칩 뽑기 버튼 (129 §3): 코인을 내고 칩을 뽑는다. 뽑은 결과는 그 아래 한 줄로 잠깐.
## 232 (10v, 193 §4를 바꿈): 등급 카드형 — 줄마다 짙은 등급 색 판, 대표 유닛 얼굴, 흰 등급 이름, 큰 금색 점,
## "데미지 +a% → +b%", 강화 가능 = 노란 젤리 / 칩 부족 = 꺼짐 + 빨간 값 / 최대 = 금색 MAX 도장.

signal upgrade_pressed(grade: int)
signal draw_pressed

## 뽑은 결과 글자가 보이는 시간 (초)
const DRAW_SHOW := 1.4
## 대박 글자 (크림 바탕에서 읽히게 짙은 주황)
const JACKPOT := Color(0.85, 0.35, 0.02)
## 단계 점 (232 §3): 찬 점 = 밝은 금색, 빈 점 = 짙은 남색 + 흰 테두리
const PIP_ON := Color("ffd84a")
const PIP_OFF := Color(Color("0b0e1c"), 0.55)
const PIP_OFF_EDGE := Color(1, 1, 1, 0.45)
## 점 지름·사이·시작 x·점 줄 폭·세로 가운데 (카드 안 좌표)
const PIP := 38.0
const PIP_GAP := 8.0
const PIP_X := 408.0
const PIPS_W := 222.0
const PIP_CY := 40.0
## 카드: 줄 y·간격·크기, 등급 색을 어둡게 하는 정도
const ROW_Y := 270.0
const ROW_STEP := 150.0
const CARD_POS := Vector2(20, 0)
const CARD_SIZE := Vector2(920, 138)
const CARD_DARK := 0.28
const EDGE_DARK := 0.6
## 얼굴 칸: 카드 위에 흰 반투명 (검은 유닛(트랜지스터)도 보이게)
const WELL := Color(1, 1, 1, 0.22)
## 칩 부족 값 글자 (232 §3-2)
const SHORT_COST := Color("ff5a4f")
## 최대 도장 (232 §3-3)
const STAMP := Color("ffcf4a")
const STAMP_EDGE := Color("8a5200")
const STAMP_TILT := -6.0
## 버튼 상태 (button_state)
const BTN_OK := 0
const BTN_SHORT := 1
const BTN_MAX := 2

var chips_pill: Panel
var chip_icon: TextureRect
var chips_label: Label
var draw_button: UiButton
var draw_result: Label
## 등급 이름 글자 (흰 ButtonLabel, 232 §3)
var grade_names: Array[Label] = []
## 등급 카드
var row_plates: Array[Panel] = []
## 얼굴 칸·대표 유닛 얼굴 (232 §3-1) / 등급마다 그 유닛 id (setup 전에는 "")
var face_wells: Array[Panel] = []
var faces: Array[TextureRect] = []
var face_ids: Array[String] = ["", "", "", "", ""]
## 등급마다 단계 점 (grade_upgrade_max개)
var level_pips: Array = []
## "데미지 +a% → +b%"
var effect_labels: Array[Label] = []
## 최대 도장
var max_stamps: Array[Panel] = []
## 등급마다 마지막으로 칠한 [lv, max, 버튼 상태, 값, bp] — refresh가 매 프레임 불려도 같으면 다시 칠하지 않는다 (193 최종 리뷰 I-2)
var _row_state: Array = [[], [], [], [], []]
var _btn_state: Array[int] = [BTN_OK, BTN_OK, BTN_OK, BTN_OK, BTN_OK]
var _buttons: Array[Button] = []
var _draw_tween: Tween
var _last_chips := -1
var _last_draw := [-1, false]


func _init() -> void:
	super()
	build_panel(Vector2(60, 360), Vector2(960, 1040), tr("UPGRADE"))
	chips_pill = MetalPill.make(panel, Vector2(56, 104), Vector2(400, 84), MetalPill.BG, 80.0)
	chip_icon = MetalPill.icon(chips_pill, "chip", 96, 24)
	chips_label = MetalPill.label(chips_pill, Vector2(84, 0), Vector2(300, 84), 40)
	draw_button = UiKit.button(panel, Vector2(490, 100), Vector2(440, 92), "", 32, "coin", &"PrimaryButton")
	draw_button.pressed.connect(func() -> void: draw_pressed.emit())
	draw_result = UiKit.label(panel, Vector2(30, 196), Vector2(900, 64), 34, HORIZONTAL_ALIGNMENT_CENTER)
	draw_result.visible = false
	for g in 5:
		_build_row(g)


func _build_row(g: int) -> void:
	var gc := ViewPalette.grade_color(g)
	var card := Panel.new()
	card.position = CARD_POS + Vector2(0, ROW_Y + g * ROW_STEP)
	card.size = CARD_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _flat(gc.darkened(CARD_DARK), 22)
	sb.border_color = gc.darkened(EDGE_DARK)
	sb.set_border_width_all(4)
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_offset = Vector2(0, 5)
	sb.shadow_size = 1
	card.add_theme_stylebox_override("panel", sb)
	panel.add_child(card)
	row_plates.append(card)
	var well := _round(card, Vector2(12, 17), Vector2(104, 104), WELL, 18)
	face_wells.append(well)
	var face := TextureRect.new()
	face.position = Vector2(4, 4)
	face.size = Vector2(96, 96)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(face)
	faces.append(face)
	var name := _white(card, Vector2(132, 8), Vector2(262, 64), 38)
	name.text = tr("GRADE_%d" % g)
	UiKit.fit(name, 38)
	grade_names.append(name)
	level_pips.append([])
	var eff := _white(card, Vector2(132, 72), Vector2(510, 56), 30)
	effect_labels.append(eff)
	var b := UiKit.button(card, Vector2(660, 19), Vector2(244, 100), "", 40, "chip")
	b.pressed.connect(func() -> void: upgrade_pressed.emit(g))
	_buttons.append(b)
	max_stamps.append(_stamp(card))


## 금색 MAX 도장 (232 §3-3): 살짝 기울인 금색 판 + 흰 굵은 "MAX"
func _stamp(card: Panel) -> Panel:
	var s := Panel.new()
	s.position = Vector2(668, 22)
	s.size = Vector2(228, 94)
	s.pivot_offset = s.size / 2.0
	s.rotation_degrees = STAMP_TILT
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _flat(STAMP, 18)
	sb.border_color = STAMP_EDGE
	sb.set_border_width_all(5)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_offset = Vector2(0, 5)
	sb.shadow_size = 1
	s.add_theme_stylebox_override("panel", sb)
	card.add_child(s)
	var gloss := _round(s, Vector2(16, 11), Vector2(196, 6), Color(1, 1, 1, 0.35), 3)
	gloss.name = "Gloss"
	var l := _white(s, Vector2(0, 0), s.size, 44, HORIZONTAL_ALIGNMENT_CENTER)
	l.text = tr("UPGRADE_MAX_STAMP")
	UiKit.fit(l, 44)
	s.visible = false
	return s


## 대표 유닛 얼굴 (232 §3-1): 등급마다 units.json의 첫 유닛
func setup(vd: ViewData, defs: Defs) -> void:
	for g in 5:
		face_ids[g] = ""
	for d in defs.units:
		if d.grade >= 0 and d.grade < 5 and face_ids[d.grade] == "":
			face_ids[d.grade] = d.id
	for g in 5:
		faces[g].texture = vd.unit_texture(face_ids[g]) if vd != null and face_ids[g] != "" else null


func open() -> void:
	draw_result.visible = false
	super.open()


func refresh(state: MatchState, defs: Defs, zone: int) -> void:
	var p := state.players[zone]
	var mx := defs.rules.grade_upgrade_max
	var bp := defs.rules.grade_upgrade_bp
	if p.chips != _last_chips:
		_last_chips = p.chips
		chips_label.text = tr("CHIPS").format({"n": p.chips})
		UiKit.fit(chips_label, 40)
	var dc := ChipSystem.cost(defs, p)
	var dd := p.coins < dc
	if _last_draw != [dc, dd]:
		_last_draw = [dc, dd]
		draw_button.text = tr("CHIP_DRAW").format({"n": dc})
		draw_button.disabled = dd
	for g in 5:
		var lv: int = p.grade_levels[g]
		var cost := 0
		var st := BTN_MAX
		if lv < mx:
			cost = defs.rules.grade_upgrade_chip_costs[g][lv]
			st = BTN_SHORT if p.chips < cost else BTN_OK
		var key := [lv, mx, st, cost, bp]
		if _row_state[g] == key:
			continue
		var changed_lv: bool = _row_state[g].is_empty() or _row_state[g][0] != lv or _row_state[g][1] != mx
		_row_state[g] = key
		if changed_lv:
			_set_pips(g, lv, mx)
		effect_labels[g].text = effect_text(lv, mx, bp)
		UiKit.fit(effect_labels[g], 30)
		_set_button(g, st, cost)


## "데미지 +a% → +b%", 최대면 "데미지 +a%" (232 §3)
static func effect_text(lv: int, mx: int, bp: int) -> String:
	if lv >= mx:
		return TranslationServer.translate("UPGRADE_EFFECT_MAX").format({"a": effect_pct(lv, bp)})
	return TranslationServer.translate("UPGRADE_EFFECT").format({"a": effect_pct(lv, bp), "b": effect_pct(lv + 1, bp)})


## 단계 lv의 데미지 보너스 % (bp가 100의 배수가 아니면 소수 한 자리)
static func effect_pct(lv: int, bp: int) -> String:
	var x := lv * bp
	if x % 100 == 0:
		return str(x / 100)
	return "%.1f" % (x / 100.0)


func _set_button(g: int, st: int, cost: int) -> void:
	_btn_state[g] = st
	var b := _buttons[g] as UiButton
	var maxed := st == BTN_MAX
	b.visible = not maxed
	b.disabled = st != BTN_OK
	max_stamps[g].visible = maxed
	if maxed:
		b.text = ""
		b.text_tint = Color.TRANSPARENT
		return
	b.text = str(cost)
	b.text_tint = SHORT_COST if st == BTN_SHORT else Color.TRANSPARENT
	if st == BTN_OK and not b.has_theme_stylebox_override(&"normal"):
		var y := UiTheme.kit_box("btn_yellow", UiTheme.ACCENT)
		b.add_theme_stylebox_override(&"normal", y)
		b.add_theme_stylebox_override(&"hover", y)


## 버튼 모양 (BTN_OK / BTN_SHORT / BTN_MAX)
func button_state(g: int) -> int:
	return _btn_state[g]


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
	var card := row_plates[g]
	while pips.size() < mx:
		pips.append(_round(card, Vector2.ZERO, Vector2(PIP, PIP), PIP_OFF, int(PIP / 2)))
	while pips.size() > mx:
		(pips.pop_back() as Panel).queue_free()
	var d := minf(PIP, (PIPS_W - PIP_GAP * (mx - 1)) / maxf(1.0, mx))
	for i in pips.size():
		var pip: Panel = pips[i]
		pip.position = Vector2(PIP_X + i * (d + PIP_GAP), PIP_CY - d / 2.0)
		pip.size = Vector2(d, d)
		var sb := pip.get_theme_stylebox(&"panel") as StyleBoxFlat
		var on := i < lv
		sb.bg_color = PIP_ON if on else PIP_OFF
		sb.border_color = UiTheme.INK if on else PIP_OFF_EDGE
		sb.set_border_width_all(4 if on else 3)
		sb.set_corner_radius_all(int(d / 2))


func pip_color(g: int, i: int) -> Color:
	return ((level_pips[g][i] as Panel).get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color


## 흰 굵은 글자 + 외곽선·그림자 (짙은 등급 판 위, 159 §4 ButtonLabel)
func _white(parent: Control, pos: Vector2, sz: Vector2, font_size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UiKit.label(parent, pos, sz, font_size, align)
	l.theme = UiTheme.shared()
	l.theme_type_variation = &"ButtonLabel"
	return l


func _flat(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	return sb


func _round(parent: Control, pos: Vector2, sz: Vector2, color: Color, radius: int) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _flat(color, radius)
	sb.border_color = UiTheme.INK
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func upgrade_button(g: int) -> Button:
	return _buttons[g]
