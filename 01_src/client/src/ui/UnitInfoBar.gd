class_name UnitInfoBar
extends Control
## 상단 유닛 정보 띠 (구현사항 153 §2): 유닛을 고르면 HUD 바로 아래에 보인다. 모달이 아니라 게임을 가리지 않는다.
## 그림(등급 바탕) · 이름 · 등급·공격 타입 · 스탯 3개 · 켜진 스킬(최대 3) · 판매 버튼(내 유닛) 또는 "동료 유닛".

signal sell_pressed(zone: int, location: int)

## 끝 y 340: 첫 배치 칸(BOARD_TOP + TILE_H = 348)을 덮지 않는다
const RECT := Rect2(0, 130, 1080, 210)
const MAX_SKILLS := 3
const COL_X := 212.0
const COL_W := 200.0

var unit: UnitState
## Cmd.SELL 위치 값 (타일 번호 또는 Cmd.bench_location)
var location := 0
var name_label: Label
var grade_label: Label
var stat_labels: Array[Label] = []
var skill_names: Array[String] = []
var sell_button: Button
var partner_label: Label
var _box: Panel
var _portrait: TextureRect
var _skill_icons: Array[TextureRect] = []
var _skill_labels: Array[Label] = []
var _can_sell := false
var _last_skills := -1
var _last_damage := ""
var _last_interval := ""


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
	name_label = UiKit.label(bg, Vector2(COL_X, 10), Vector2(600, 52), 36)
	grade_label = UiKit.label(bg, Vector2(COL_X, 58), Vector2(600, 40), 28)
	var stat_icons := ["sword", "range", "clock"]
	for i in 3:
		UiKit.icon_rect(bg, Vector2(COL_X + i * COL_W, 104), Vector2(40, 40), stat_icons[i])
		stat_labels.append(UiKit.label(bg, Vector2(COL_X + 46 + i * COL_W, 98), Vector2(COL_W - 52, 52), 30))
	for i in MAX_SKILLS:
		_skill_icons.append(UiKit.icon_rect(bg, Vector2(COL_X + i * COL_W, 152), Vector2(40, 40), "sword"))
		_skill_labels.append(UiKit.label(bg, Vector2(COL_X + 46 + i * COL_W, 146), Vector2(COL_W - 52, 52), 24))
	sell_button = UiKit.button(bg, Vector2(838, 102), Vector2(226, 92), "", 30, "coin")
	sell_button.pressed.connect(func() -> void:
		if unit != null:
			sell_pressed.emit(unit.owner, location))
	partner_label = UiKit.label(bg, Vector2(818, 112), Vector2(246, 70), 28, HORIZONTAL_ALIGNMENT_CENTER)


func show_unit(u: UnitState, loc: int, can_sell: bool, state: MatchState, defs: Defs, vd: ViewData) -> void:
	unit = u
	location = loc
	_can_sell = can_sell
	visible = true
	_fill_fixed(vd)
	_last_skills = -1
	_last_damage = ""
	_last_interval = ""
	refresh(state, defs, vd)


func hide_bar() -> void:
	unit = null
	visible = false


## 유닛이 바뀔 때만: 등급 틀·그림·이름·등급 줄·판매 글자 (최종 리뷰 I1: 매 프레임 새로 만들지 않는다)
func _fill_fixed(vd: ViewData) -> void:
	var d := unit.def
	UiKit.grade_panel(_box, d.grade)
	_portrait.texture = vd.unit_texture(d.id)
	name_label.text = vd.name_of("units", d.id)
	UiKit.fit(name_label, 36)
	grade_label.text = "%s · %s" % [tr("GRADE_%d" % d.grade), tr("ATK_%d" % d.attack_type)]
	UiKit.grade_text(grade_label, d.grade)
	stat_labels[1].text = tr("STAT_RANGE_V").format({"n": String.num(d.attack_range / float(SimConst.TILE), 1)})
	sell_button.visible = _can_sell
	sell_button.text = tr("SELL").format({"n": d.sell_price})
	partner_label.visible = not _can_sell
	partner_label.text = tr("PARTNER_UNIT")


## 매 프레임: 바뀔 수 있는 값(피해·공격 간격·켜진 스킬 수)만, 바뀌었을 때만 고친다
func refresh(state: MatchState, defs: Defs, vd: ViewData) -> void:
	if unit == null:
		return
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
	skill_names.clear()
	for i in MAX_SKILLS:
		var on := i < n
		_skill_icons[i].visible = on
		_skill_labels[i].visible = on
		if on:
			var s := d.all_skills[i]
			_skill_icons[i].texture = UiKit.icon("skill/" + LobbyModel.SKILL_ICONS[s.effect])
			_skill_labels[i].text = vd.name_of("skills", s.id)
			UiKit.fit(_skill_labels[i], 24)
			skill_names.append(_skill_labels[i].text)
