class_name UnitsTab
extends Control
## 유닛 탭 (구현사항 15 §5): 하위 탭 유닛 | 설비. 칸을 누르면 상세 오버레이.

signal unit_pressed(unit_id: String)
signal facility_pressed(id: String)

const CELL := Vector2(240, 300)
## 카드 막대 (카드 안 좌표)
const BAR_POS := Vector2(14, 244)
const BAR := Vector2(212, 40)
const BAR_GREEN := Color("5ad65a")
const BAR_BLUE := Color("56a4e6")

var ctx: MetaContext
var sub := 0
var sub_buttons: Array[Button] = []
var unit_list: ScrollContainer
var facility_list: ScrollContainer
## unit id → Button
var unit_buttons := {}
## unit id → Label (Lv n), 카드 막대 채움, 막대 위 글자 (107 §3: 클래시로얄식 카드, 이름은 상세에서)
var level_labels := {}
var card_bars := {}
var card_texts := {}
var facility_buttons := {}
var facility_labels := {}


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	size = Vector2(1080, 1580)
	for i in 2:
		var b := UiKit.button(self, Vector2(40 + i * 510, 20), Vector2(490, 100), tr(["SUB_UNITS", "SUB_FACILITIES"][i]), 40)
		b.toggle_mode = true
		b.pressed.connect(show_sub.bind(i))
		sub_buttons.append(b)
	unit_list = _scroll()
	facility_list = _scroll()
	_build_units()
	_build_facilities()
	show_sub(0)


func _scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.position = Vector2(0, 140)
	s.size = Vector2(1080, 1440)
	s.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0.0)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(s)
	return s


func _build_units() -> void:
	var content := Control.new()
	unit_list.add_child(content)
	var y := 10
	for g in ctx.defs.units_by_grade.size():
		var h := UiKit.label(content, Vector2(40, y), Vector2(1000, 60), 38)
		h.text = tr("GRADE_%d" % g)
		UiKit.grade_text(h, g)
		y += 70
		var units: Array = ctx.defs.units_by_grade[g]
		for i in units.size():
			var u: UnitDef = units[i]
			var pos := Vector2(40 + (i % 4) * (CELL.x + 10), y + (i / 4) * (CELL.y + 10))
			var b := UiKit.button(content, pos, CELL, "", 28)
			UiKit.grade_card(b, u.grade)
			b.pressed.connect(func() -> void: unit_pressed.emit(u.id))
			var icon := TextureRect.new()
			icon.position = Vector2(25, 4)
			icon.size = Vector2(190, 190)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.texture = ctx.vd.unit_texture(u.id)
			b.add_child(icon)
			level_labels[u.id] = UiKit.label(b, Vector2(0, 190), Vector2(CELL.x, 52), 34, HORIZONTAL_ALIGNMENT_CENTER)
			var back := ColorRect.new()
			back.position = BAR_POS
			back.size = BAR
			back.color = Color(UiTheme.OUTLINE, 0.6)
			back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(back)
			var fill := ColorRect.new()
			fill.size = Vector2(0, BAR.y)
			fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			back.add_child(fill)
			card_bars[u.id] = fill
			var ct := UiKit.label(back, Vector2(0, -6), Vector2(BAR.x, BAR.y + 12), 26, HORIZONTAL_ALIGNMENT_CENTER)
			ct.theme = UiTheme.shared()  # 크림 탭 안이지만 어두운 막대 위: 흰 글자 + 외곽선
			card_texts[u.id] = ct
			unit_buttons[u.id] = b
		y += ceili(units.size() / 4.0) * (CELL.y + 10) + 20
	content.custom_minimum_size = Vector2(1080, y)


func _build_facilities() -> void:
	var content := Control.new()
	facility_list.add_child(content)
	var y := 10
	for f in ctx.meta.raw["facilities"]:
		var id: String = f["id"]
		var b := UiKit.button(content, Vector2(40, y), Vector2(1000, 160), "", 36)
		b.pressed.connect(func() -> void: facility_pressed.emit(id))
		var l := UiKit.label(b, Vector2(30, 10), Vector2(940, 140), 36)
		facility_buttons[id] = b
		facility_labels[id] = l
		y += 180
	content.custom_minimum_size = Vector2(1080, y)


func show_sub(i: int) -> void:
	sub = i
	unit_list.visible = i == 0
	facility_list.visible = i == 1
	for j in sub_buttons.size():
		sub_buttons[j].set_pressed_no_signal(j == i)
	refresh()


func refresh() -> void:
	for r in LobbyModel.unit_rows(ctx.profile, ctx.meta, ctx.defs):
		var id: String = r["unit_id"]
		level_labels[id].text = "Lv %d" % r["level"]
		var need: int = r["need"]
		var fill: ColorRect = card_bars[id]
		var t: Label = card_texts[id]
		if need == 0:
			fill.size.x = BAR.x
			t.text = tr("UPGRADE_MAX")
		else:
			fill.size.x = floorf(BAR.x * minf(1.0, float(r["owned"]) / need))
			t.text = "%d/%d" % [r["owned"], need]
		fill.color = BAR_GREEN if r["can_upgrade"] else BAR_BLUE
		UiKit.fit(t, 26)
	for f in ctx.meta.raw["facilities"]:
		facility_labels[f["id"]].text = FacilityDetailOverlay.summary(ctx.profile, f)
