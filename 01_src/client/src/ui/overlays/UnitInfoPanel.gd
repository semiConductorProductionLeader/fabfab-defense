class_name UnitInfoPanel
extends Overlay
## 유닛 정보 (구현사항 09 §8): 이름, 등급, 공격 타입, 현재 피해, 사거리, 공격 간격, 스킬, 판매.

signal sell_pressed(zone: int, location: int)

var unit: UnitState
var zone := 0
## Cmd.SELL 위치 값 (타일 번호 또는 Cmd.bench_location)
var location := 0
var grade_label: Label
var stats_label: Label
var skills_label: Label
var sell_button: Button
var _icon: TextureRect


func _init() -> void:
	super()
	build_panel(Vector2(90, 560), Vector2(900, 760), "")
	_icon = TextureRect.new()
	_icon.position = Vector2(30, 120)
	_icon.size = Vector2(200, 200)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_icon)
	grade_label = UiKit.label(panel, Vector2(260, 120), Vector2(600, 60), 34)
	stats_label = UiKit.label(panel, Vector2(260, 190), Vector2(600, 180), 32)
	stats_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	skills_label = UiKit.label(panel, Vector2(30, 390), Vector2(840, 220), 30)
	skills_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	skills_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sell_button = UiKit.button(panel, Vector2(560, 640), Vector2(310, 100), "", 34, "coin")
	sell_button.pressed.connect(func() -> void:
		sell_pressed.emit(zone, location)
		close())


func show_unit(u: UnitState, loc: int, can_sell: bool, state: MatchState, defs: Defs, vd: ViewData) -> void:
	unit = u
	zone = u.owner
	location = loc
	var d := u.def
	set_title(vd.name_of("units", d.id))
	_icon.texture = vd.unit_texture(d.id)
	grade_label.text = "%s · %s" % [tr("GRADE_%d" % d.grade), tr("ATK_%d" % d.attack_type)]
	UiKit.grade_text(grade_label, d.grade)
	var lines: Array[String] = []
	lines.append(tr("INFO_DAMAGE").format({"n": CombatSystem.unit_damage(state, defs, u)}))
	lines.append(tr("INFO_RANGE").format({"n": String.num(d.attack_range / float(SimConst.TILE), 1)}))
	lines.append(tr("INFO_INTERVAL").format({"n": String.num(CombatSystem.attack_interval(state, u) / float(SimConst.TICKS_PER_SEC), 2)}))
	stats_label.text = "\n".join(lines)
	var names: Array[String] = []
	# 주인의 레벨로 켜진 스킬만 (143 §4)
	for i in CombatSystem.active_skill_count(state, u):
		names.append(vd.name_of("skills", d.all_skills[i].id))
	skills_label.text = "%s: %s" % [tr("INFO_SKILLS"), ", ".join(names)] if names.size() > 0 else ""
	sell_button.text = tr("SELL").format({"n": d.sell_price})
	sell_button.visible = can_sell
	open()
