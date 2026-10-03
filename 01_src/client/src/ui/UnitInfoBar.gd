class_name UnitInfoBar
extends Control
## 상단 유닛 정보 띠 (구현사항 153 §2, 155 §2): 유닛을 고르면 HUD 바로 아래에 보인다. 모달이 아니라 게임을 가리지 않는다.
## 그림(등급 바탕) · 이름 + 등급 칩 + 타입 칩 · 스탯 3개 · 켜진 스킬 아이콘(최대 4, 누르면 아래로 설명) · 판매 버튼(내 유닛) 또는 "동료 유닛".

signal sell_pressed(zone: int, location: int)

## 끝 y 340: 첫 배치 칸(BOARD_TOP + TILE_H = 348)을 덮지 않는다
const RECT := Rect2(0, 130, 1080, 210)
const MAX_SKILLS := 4
const COL_X := 212.0
const COL_W := 200.0
const NAME_MAX_W := 330.0
const CHIP_H := 56.0  # 젤리 등급 칩: 9-patch 위아래 합 50보다 커야 한다 (159 §5)
const CHIP_Y := 12.0
## 젤리 칩 아래 입술 두께 — 글자 칸은 칩 높이에서 이만큼 뺀다
const CHIP_LIP := 20.0
const SKILL_Y := 122.0
const SKILL_SIZE := 80.0  # 작은 폰(13 mini)에서도 누르기 쉽게 60 → 80 (155 바뀜 1)
const SKILL_STEP := 94.0
## 설명 창: 띠 바로 아래로 펼친다 (155 §2)
const DETAIL_RECT := Rect2(0, 210, 1080, 150)

var unit: UnitState
## Cmd.SELL 위치 값 (타일 번호 또는 Cmd.bench_location)
var location := 0
var name_label: Label
var grade_chip: Panel
var grade_chip_label: Label
var type_chip: Panel
var type_chip_label: Label
var stat_labels: Array[Label] = []
## 보이는 스킬 아이콘의 스킬 id (앞에서부터)
var skill_ids: Array[String] = []
var skill_buttons: Array[Button] = []
var skill_frame: Panel
var hint_label: Label
var sell_button: Button
var partner_label: Label
var detail_panel: Panel
var detail_close: Button
var detail_name: Label
var detail_trigger: Label
var detail_desc: Label
## 열린 설명의 스킬 칸 (-1 = 닫힘)
var detail_index := -1
var _box: Panel
var _portrait: TextureRect
var _skill_icons: Array[TextureRect] = []
var _detail_icon: TextureRect
var _can_sell := false
var _last_skills := -1
var _last_damage := ""
var _last_interval := ""
var _state: MatchState
var _defs: Defs
## 설명을 채운 때의 등급 강화 레벨 (바뀌면 다시 채운다, 최종 리뷰 I1)
var _detail_level := -1
var _vd: ViewData


func _init() -> void:
	position = RECT.position
	size = RECT.size
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var bg := UiKit.panel(self, Vector2.ZERO, RECT.size, UiTheme.WINDOW)
	_box = UiKit.panel(bg, Vector2(16, 14), Vector2(178, 178), UiTheme.SLOT)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(9, 9)
	_portrait.size = Vector2(160, 160)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_portrait)
	name_label = UiKit.label(bg, Vector2(COL_X, 10), Vector2(NAME_MAX_W, 56), 38)
	grade_chip = UiKit.panel(bg, Vector2(COL_X, CHIP_Y), Vector2(100, CHIP_H), UiTheme.PANEL)
	grade_chip_label = _chip_label(grade_chip)
	type_chip = UiKit.panel(bg, Vector2(COL_X, CHIP_Y), Vector2(100, CHIP_H), UiTheme.PANEL)
	type_chip_label = _chip_label(type_chip)
	var stat_icons := ["sword", "range", "clock"]
	for i in 3:
		UiKit.icon_rect(bg, Vector2(COL_X + i * COL_W, 66), Vector2(44, 44), stat_icons[i])
		stat_labels.append(UiKit.label(bg, Vector2(COL_X + 50 + i * COL_W, 60), Vector2(COL_W - 56, 56), 32))
	skill_frame = Panel.new()
	var fsb := StyleBoxFlat.new()
	fsb.draw_center = false
	fsb.set_border_width_all(5)
	fsb.border_color = UiTheme.ACCENT
	fsb.set_corner_radius_all(6)
	skill_frame.add_theme_stylebox_override("panel", fsb)
	skill_frame.size = Vector2(SKILL_SIZE + 12, SKILL_SIZE + 12)
	skill_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_frame.visible = false
	for i in MAX_SKILLS:
		var b := Button.new()
		Sfx.hook_button(b)  # 256 §5
		b.position = Vector2(COL_X + i * SKILL_STEP, SKILL_Y)
		b.size = Vector2(SKILL_SIZE, SKILL_SIZE)
		b.focus_mode = Control.FOCUS_NONE
		bg.add_child(b)
		var icon := UiKit.icon_rect(b, Vector2(13, 2), Vector2(54, 54), "sword")  # 젤리 입술(아래 22) 위 윗면 가운데
		b.pressed.connect(_on_skill.bind(i))
		skill_buttons.append(b)
		_skill_icons.append(icon)
	bg.add_child(skill_frame)
	hint_label = UiKit.label(bg, Vector2(COL_X, SKILL_Y + 14), Vector2(360, 52), 24)
	hint_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	hint_label.text = tr("SKILL_TAP_HINT")
	sell_button = UiKit.button(bg, Vector2(838, 102), Vector2(226, 92), "", 30, "coin")
	sell_button.pressed.connect(func() -> void:
		if unit != null:
			sell_pressed.emit(unit.owner, location))
	partner_label = UiKit.label(bg, Vector2(818, 112), Vector2(246, 70), 28, HORIZONTAL_ALIGNMENT_CENTER)
	_build_detail()


func _chip_label(chip: Panel) -> Label:
	var l := UiKit.label(chip, Vector2.ZERO, chip.size, 26, HORIZONTAL_ALIGNMENT_CENTER)
	l.theme = UiTheme.shared()  # 흰 글자 + 외곽선 (칩 바탕 위)
	return l


func _build_detail() -> void:
	detail_panel = UiKit.panel(self, DETAIL_RECT.position, DETAIL_RECT.size, UiTheme.WINDOW)
	detail_panel.visible = false
	# 설명 창 아무 데나 누르면 닫힌다 (155 §2)
	detail_close = Button.new()
	detail_close.size = DETAIL_RECT.size
	detail_close.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		detail_close.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	detail_close.pressed.connect(close_detail)
	detail_panel.add_child(detail_close)
	_detail_icon = UiKit.icon_rect(detail_panel, Vector2(22, 18), Vector2(56, 56), "sword")
	detail_name = UiKit.label(detail_panel, Vector2(92, 12), Vector2(560, 48), 32)
	detail_trigger = UiKit.label(detail_panel, Vector2(660, 12), Vector2(400, 48), 26, HORIZONTAL_ALIGNMENT_RIGHT)
	detail_trigger.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	detail_desc = UiKit.label(detail_panel, Vector2(92, 60), Vector2(968, 80), 28)
	detail_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func show_unit(u: UnitState, loc: int, can_sell: bool, state: MatchState, defs: Defs, vd: ViewData) -> void:
	unit = u
	location = loc
	_can_sell = can_sell
	visible = true
	close_detail()
	_fill_fixed(vd)
	_last_skills = -1
	_last_damage = ""
	_last_interval = ""
	refresh(state, defs, vd)


func hide_bar() -> void:
	close_detail()
	unit = null
	visible = false


## 유닛이 바뀔 때만: 등급 틀·그림·이름·칩·판매 글자 (153 최종 리뷰 I1: 매 프레임 새로 만들지 않는다)
func _fill_fixed(vd: ViewData) -> void:
	var d := unit.def
	UiKit.grade_panel(_box, d.grade)
	_portrait.texture = vd.unit_texture(d.id)
	name_label.text = vd.name_of("units", d.id)
	UiKit.fit(name_label, 38)
	var font := name_label.get_theme_font(&"font")
	var fs := name_label.get_theme_font_size(&"font_size")
	var name_w := minf(NAME_MAX_W, font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	grade_chip.add_theme_stylebox_override("panel", UiTheme.grade_box(d.grade))
	grade_chip_label.text = tr("GRADE_%d" % d.grade)
	_place_chip(grade_chip, grade_chip_label, COL_X + name_w + 14, CHIP_LIP)
	type_chip_label.text = tr("ATK_%d" % d.attack_type)
	_place_chip(type_chip, type_chip_label, grade_chip.position.x + grade_chip.size.x + 8, 0.0)
	stat_labels[1].text = tr("STAT_RANGE_V").format({"n": String.num(d.attack_range / float(SimConst.TILE), 1)})
	sell_button.visible = _can_sell
	sell_button.text = tr("SELL").format({"n": d.sell_price})
	partner_label.visible = not _can_sell
	partner_label.text = tr("PARTNER_UNIT")


## 칩 폭 = 글자 폭 + 28 (최소 84)
func _place_chip(chip: Panel, l: Label, x: float, lip: float) -> void:
	var font := l.get_theme_font(&"font")
	var w := maxf(84.0, font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size(&"font_size")).x + 28.0)
	chip.position.x = x
	chip.size = Vector2(w, CHIP_H)
	l.size = Vector2(w, CHIP_H - lip)
	l.set_meta(&"box_w", w)


## 매 프레임: 바뀔 수 있는 값(피해·공격 간격·켜진 스킬 수)만, 바뀌었을 때만 고친다
func refresh(state: MatchState, defs: Defs, vd: ViewData) -> void:
	if unit == null:
		return
	_state = state
	_defs = defs
	_vd = vd
	if detail_index >= 0 and _grade_level() != _detail_level:
		open_detail(detail_index)
	var d := unit.def
	var dmg := "—" if d.attack_type == SimConst.AttackType.SUPPORT else str(CombatSystem.unit_damage(state, defs, unit))
	if dmg != _last_damage:
		_last_damage = dmg
		stat_labels[0].text = dmg
	var secs := CombatSystem.attack_interval(state, unit) / float(SimConst.TICKS_PER_SEC)
	var iv := tr("STAT_INTERVAL_V").format({"n": String.num(secs, 2)})
	if iv != _last_interval:
		_last_interval = iv
		stat_labels[2].text = iv
	var n := mini(MAX_SKILLS, CombatSystem.active_skill_count(state, unit))
	if n == _last_skills:
		return
	_last_skills = n
	skill_ids.clear()
	for i in MAX_SKILLS:
		var on := i < n
		skill_buttons[i].visible = on
		if on:
			var s := d.all_skills[i]
			var kit: String = LobbyModel.SKILL_KITS[s.effect]
			var nb := UiTheme.kit_box(kit, UiTheme.PANEL)
			for st in ["normal", "hover"]:
				skill_buttons[i].add_theme_stylebox_override(st, nb)
			# 누르면 같은 색 눌린 모양 (노란 켜짐 모양이 아니라, 159 §3)
			var down := UiTheme.press_box(nb)
			for st in ["pressed", "hover_pressed"]:
				skill_buttons[i].add_theme_stylebox_override(st, down if down != null else nb)
			_skill_icons[i].texture = UiKit.icon("skill/" + LobbyModel.SKILL_ICONS[s.effect])
			skill_ids.append(s.id)
	if detail_index >= n:
		close_detail()
	_refresh_hint()


func _on_skill(i: int) -> void:
	if detail_index == i:
		close_detail()
		return
	open_detail(i)


## 스킬 설명 (155 §2): 실제 값 = 주인의 영구 강화 + 판 안 등급 강화 (`SkillSystem`과 같은 식, 최종 리뷰 I1)
func open_detail(i: int) -> void:
	if unit == null or _state == null or i >= skill_ids.size():
		return
	var s := unit.def.all_skills[i]
	var b: Array = CombatSystem.meta_bonus(_state, unit)
	var level := _grade_level()
	var proc: int = level * _defs.rules.skill_proc_bp_per_level + b[SimConst.MetaBonus.PROC]
	var power := SkillSystem.power_bp(_state, _defs, unit) - SimConst.BP
	detail_index = i
	_detail_level = level
	_detail_icon.texture = UiKit.icon("skill/" + LobbyModel.SKILL_ICONS[s.effect])
	detail_name.text = _vd.name_of("skills", s.id)
	UiKit.fit(detail_name, 32)
	detail_trigger.text = LobbyModel.skill_trigger_text(s, proc)
	UiKit.fit(detail_trigger, 26)
	detail_desc.text = LobbyModel.skill_desc_text(s, power)
	UiKit.fit_wrap(detail_desc, 28, 80)
	detail_panel.visible = true
	skill_frame.position = skill_buttons[i].position - Vector2(6, 6)
	skill_frame.visible = true
	_refresh_hint()


func _grade_level() -> int:
	return _state.players[unit.owner].grade_levels[unit.def.grade]


func close_detail() -> void:
	detail_index = -1
	if detail_panel != null:
		detail_panel.visible = false
		skill_frame.visible = false
	_refresh_hint()


func _refresh_hint() -> void:
	if hint_label == null:
		return
	hint_label.visible = skill_ids.size() > 0 and detail_index < 0
	hint_label.position.x = COL_X + skill_ids.size() * SKILL_STEP + 8
