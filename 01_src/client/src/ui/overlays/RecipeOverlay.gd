class_name RecipeOverlay
extends Overlay
## 조합 레시피북 (구현사항 09 §8): 결과 등급 탭, 레시피마다 결과 + 재료(가진 것은 재료 등급 바탕, 없는 것은 어두운 회색 + 흐린 그림, 107 §2) + 조합 버튼.
## 쌓인 창 (127): 재료 칸을 누르면 그 재료의 레시피 창이 위에 쌓여 뜨고 거기서 그 재료만 조합한다. 쌓인 창의 재료도 또 누를 수 있다.
## 하위 재료로 만들 수 있는 재료 칸은 초록 "조합" 띠 (127 §3).

signal combine_pressed(recipe_index: int)

const GRADES := [2, 3, 4]
const ROW_H := 150.0
const MISSING := Color(0.4, 0.4, 0.45)
const MISSING_ICON_ALPHA := 0.35
const BUTTON_X := 800.0
## 줄 목록(스크롤)의 위·아래 (패널 안)
const LIST_Y := 210.0
const LIST_BOTTOM := 30.0
## 재료 칸 크기·간격: 3칸 (레어·유니크) / 4칸 (전설) — 전설 줄도 버튼과 겹치지 않게 (125 §4)
const MAT_CELL := {3: 120.0, 4: 110.0}
const MAT_STEP := {3: 150.0, 4: 130.0}
const MAT_X := 250.0
const BAND_H := 30.0
## 쌓인 창 (127 §2): 레시피북 패널 안 위치·크기
const SUB_SIZE := Vector2(960, 600)
const SUB_Y := 330.0
const SUB_CELL := 140.0
const SUB_MAT_X := 250.0
const SUB_MAT_STEP := 170.0

var grade := 2
var _vd: ViewData
var _tabs: Array[Button] = []
var _rows_root: Control
## 줄 목록 스크롤 (309: 한 등급 8줄이 창을 넘음)
var scroll: TouchScroll
## 누른(DOWN) 재료 칸 — 같은 칸에서 떼고 그새 스크롤하지 않았으면 레시피 창을 쌓는다
var _pressed_mat := ""
var _defs: Defs
## recipe_index → {button, result: Panel, mats: [Panel], bands: [Control], grades: [int]}
var _rows := {}
## 쌓인 창: 레시피 번호 (아래 → 위)
var _stack: Array[int] = []
## 쌓인 창을 연 레시피북 줄의 레시피 (길 글자 처음), 없으면 −1
var _root := -1
var _sub_root: Control
var _sub_panel: Panel
## 맨 위 쌓인 창 {path: Label, button: Button, mats: [Panel], bands: [Control], grades: [int]}
var _sub := {}


func _init() -> void:
	super()
	build_panel(Vector2(30, 180), Vector2(1020, 1300), tr("RECIPE"))
	for i in GRADES.size():
		var b := UiKit.button(panel, Vector2(30 + i * 250, 110), Vector2(240, 80), tr("GRADE_%d" % GRADES[i]), 32)
		b.pressed.connect(select_grade.bind(GRADES[i]))
		_tabs.append(b)
	# 줄이 창보다 많으면 (유니크 8줄, 309) 끌어서 내린다. 재료 칸 누름은 스크롤이 아닐 때만
	scroll = TouchScroll.new()
	scroll.position = Vector2(0, LIST_Y)
	scroll.size = Vector2(panel.size.x, panel.size.y - LIST_Y - LIST_BOTTOM)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_started.connect(func() -> void: _pressed_mat = "")
	panel.add_child(scroll)
	_rows_root = Control.new()
	_rows_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_rows_root)
	# 쌓인 창: 레시피북 패널을 덮는 어둡게 깔기 + 가운데 패널. 깔기(패널 밖)를 누르면 한 층 닫힌다
	_sub_root = ColorRect.new()
	(_sub_root as ColorRect).color = Color(0, 0, 0, 0.45)
	_sub_root.size = panel.size
	_sub_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_sub_root.visible = false
	_sub_root.gui_input.connect(_on_sub_root_input)
	panel.add_child(_sub_root)
	_sub_panel = UiKit.panel(_sub_root, Vector2((panel.size.x - SUB_SIZE.x) / 2.0, SUB_Y), SUB_SIZE, UiTheme.WINDOW)
	_sub_panel.mouse_filter = Control.MOUSE_FILTER_STOP


func setup(vd: ViewData) -> void:
	_vd = vd


func open() -> void:
	_stack.clear()
	_rebuild_sub()
	super.open()


## 쌓인 창이 있으면 한 층만 닫는다 (X·뒤로 가기, 127 §2). 없으면 레시피북을 닫는다
func close() -> void:
	if not _stack.is_empty():
		pop_recipe()
		return
	super.close()


## 쌓인 창까지 한 번에 닫는다 (다시 연결 등으로 창을 모두 닫을 때)
func dismiss() -> void:
	_stack.clear()
	_rebuild_sub()
	super.close()


## 숨겨지면(판 결과·새 판) 쌓인 창을 비운다 (127 §2)
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible and not _stack.is_empty():
		_stack.clear()
		_rebuild_sub()


func select_grade(g: int) -> void:
	grade = g
	for i in GRADES.size():
		_tabs[i].disabled = GRADES[i] == g
	for c in _rows_root.get_children():
		c.queue_free()
		_rows_root.remove_child(c)
	_rows.clear()
	scroll.scroll_vertical = 0


## 열려 있는 동안 매 프레임 부른다. 줄이 없으면 만들고, 보유 표시·버튼 상태를 갱신한다.
func refresh(state: MatchState, defs: Defs, zone: int) -> void:
	_defs = defs
	var rows := RecipeBookModel.rows(state, defs, zone, grade)
	if _rows.is_empty():
		for i in rows.size():
			_build_row(i, rows[i], defs)
		_rows_root.custom_minimum_size = Vector2(panel.size.x, rows.size() * ROW_H)
	for r in rows:
		var entry: Dictionary = _rows[r["recipe_index"]]
		_show_materials(entry, r["materials"])
		_show_button(entry["button"], r)
	if not _stack.is_empty():
		if _sub.is_empty():
			_rebuild_sub()
		var top := RecipeBookModel.row(state.players[zone], defs, defs.recipes[_stack.back()], state.wave.number)
		_show_materials(_sub, top["materials"])
		_show_button(_sub["button"], top)


## 조합 버튼: 잠긴 전설 레시피면 꺼진 채 "13웨이브부터" (303 §7), 아니면 "조합" (재료·칸이 되면 켜짐)
func _show_button(b: Button, r: Dictionary) -> void:
	b.disabled = not r["can_combine"]
	var t := tr("RECIPE_LOCKED").format({"n": r["unlock_wave"]}) if r["locked"] else tr("RECIPE")
	if b.text != t:
		b.text = t


## 잠긴 줄의 버튼 글자 (테스트)
func button_text(recipe_index: int) -> String:
	return _rows[recipe_index]["button"].text if _rows.has(recipe_index) else ""


func _show_materials(entry: Dictionary, mats: Array) -> void:
	for j in mats.size():
		var st: int = mats[j]["state"]
		_set_material(entry["mats"][j], entry["grades"][j], st != 0)
		entry["bands"][j].visible = st == 2


func combine_button(recipe_index: int) -> Button:
	return _rows[recipe_index]["button"] if _rows.has(recipe_index) else null


# ── 쌓인 창 (127 §2) ────────────────────────────────

func push_recipe(recipe_index: int) -> void:
	_stack.append(recipe_index)
	_rebuild_sub()


func pop_recipe() -> void:
	if _stack.is_empty():
		return
	_stack.pop_back()
	_rebuild_sub()


func stack_depth() -> int:
	return _stack.size()


func stack_top() -> int:
	return _stack.back() if not _stack.is_empty() else -1


func sub_material_cell(j: int) -> Panel:
	return _sub["mats"][j] if not _sub.is_empty() else null


func sub_combine_button() -> Button:
	return _sub.get("button")


func sub_path_label() -> Label:
	return _sub.get("path")


## 맨 위 레시피로 창 내용을 다시 만든다 (쌓기·닫기 때만)
func _rebuild_sub() -> void:
	for c in _sub_panel.get_children():
		_sub_panel.remove_child(c)
		c.queue_free()
	_sub = {}
	_sub_root.visible = not _stack.is_empty()
	if _stack.is_empty() or _defs == null:
		return
	var recipe := _defs.recipes[_stack.back()]
	var path := UiKit.label(_sub_panel, Vector2(30, 24), Vector2(SUB_SIZE.x - 170, 56), 30)
	var names: Array[String] = []
	# 길: 처음 누른 재료가 있던 레시피북 줄의 결과부터
	if _root >= 0:
		names.append(_name(_defs.recipes[_root].result))
	for idx in _stack:
		names.append(_name(_defs.recipes[idx].result))
	path.text = " › ".join(names)
	UiKit.fit(path, 30)
	var x := UiKit.icon_button(_sub_panel, Vector2(SUB_SIZE.x - 120, 10), Vector2(100, 100), "close", &"RedButton")
	x.tooltip_text = tr("CLOSE")
	x.pressed.connect(pop_recipe)
	var res := _unit_cell(_sub_panel, Vector2(40, 130), recipe.result, MISSING, SUB_CELL)
	UiKit.grade_panel(res, _defs.unit_by_id[recipe.result].grade)
	var nl := UiKit.label(_sub_panel, Vector2(20, 280), Vector2(180, 40), 24, HORIZONTAL_ALIGNMENT_CENTER)
	nl.text = _name(recipe.result)
	UiKit.fit(nl, 24)
	var mats: Array[Panel] = []
	var bands: Array[Control] = []
	var grades: Array[int] = []
	for j in recipe.ingredients.size():
		var id: String = recipe.ingredients[j]
		var c := _unit_cell(_sub_panel, Vector2(SUB_MAT_X + j * SUB_MAT_STEP, 130), id, MISSING, SUB_CELL)
		c.get_child(0).modulate.a = MISSING_ICON_ALPHA
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.gui_input.connect(_on_material_input.bind(id, -1))
		var ml := UiKit.label(_sub_panel, Vector2(SUB_MAT_X + j * SUB_MAT_STEP - 15, 280), Vector2(SUB_CELL + 30, 40), 22, HORIZONTAL_ALIGNMENT_CENTER)
		ml.text = _name(id)
		UiKit.fit(ml, 22)
		mats.append(c)
		bands.append(_craft_band(c, SUB_CELL))
		grades.append(_defs.unit_by_id[id].grade)
	var b := UiKit.button(_sub_panel, Vector2((SUB_SIZE.x - 320) / 2.0, 420), Vector2(320, 120), tr("RECIPE"), 36)
	var idx: int = _stack.back()
	b.disabled = true
	b.pressed.connect(func() -> void:
		combine_pressed.emit(idx)
		pop_recipe())
	_sub = {"path": path, "button": b, "mats": mats, "bands": bands, "grades": grades}


func _name(id: String) -> String:
	return _vd.name_of("units", id) if _vd else id


func _on_sub_root_input(ev: InputEvent) -> void:
	if Pointer.press(ev) == Pointer.UP and not _sub_panel.get_rect().has_point(ev.position):
		pop_recipe()
	if Pointer.is_button(ev):
		_sub_root.accept_event()


# ── 레시피북 줄 ────────────────────────────────

func _build_row(i: int, r: Dictionary, defs: Defs) -> void:
	var y := i * ROW_H
	var res: String = r["result"]
	var result := _unit_cell(_rows_root, Vector2(30, y), res, MISSING)
	UiKit.grade_panel(result, defs.unit_by_id[res].grade)
	var name_label := UiKit.label(_rows_root, Vector2(30, y + 110), Vector2(200, 36), 24, HORIZONTAL_ALIGNMENT_CENTER)
	name_label.text = _name(res)
	UiKit.fit(name_label, 24)
	var mats: Array[Panel] = []
	var bands: Array[Control] = []
	var grades: Array[int] = []
	var mat_list: Array = r["materials"]
	var n := mat_list.size()
	var cell: float = MAT_CELL.get(n, 110.0)
	var step: float = MAT_STEP.get(n, 130.0)
	for j in n:
		var id: String = mat_list[j]["id"]
		var c := _unit_cell(_rows_root, Vector2(MAT_X + j * step, y + 10 + (120.0 - cell) / 2.0), id, MISSING, cell)
		c.get_child(0).modulate.a = MISSING_ICON_ALPHA
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.gui_input.connect(_on_material_input.bind(id, r["recipe_index"]))
		mats.append(c)
		bands.append(_craft_band(c, cell))
		grades.append(defs.unit_by_id[id].grade)
	var b := UiKit.button(_rows_root, Vector2(BUTTON_X, y + 20), Vector2(180, 90), tr("RECIPE"), 32)
	b.pressed.connect(func() -> void: combine_pressed.emit(r["recipe_index"]))
	_rows[r["recipe_index"]] = {"button": b, "result": result, "mats": mats, "bands": bands, "grades": grades}


## 칸 아래쪽 초록 "조합" 띠 (하위 재료로 만들 수 있는 재료)
func _craft_band(cell: Panel, size: float) -> Control:
	var band := ColorRect.new()
	band.color = UiTheme.GOOD_INK
	band.position = Vector2(0, size - BAND_H)
	band.size = Vector2(size, BAND_H)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.visible = false
	cell.add_child(band)
	var l := UiKit.label(band, Vector2.ZERO, band.size, 20, HORIZONTAL_ALIGNMENT_CENTER)
	l.text = tr("RECIPE_MAKE")
	l.add_theme_color_override("font_color", Color.WHITE)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.fit(l, 20)
	return band


func craft_band(recipe_index: int, j: int) -> Control:
	return _rows[recipe_index]["bands"][j] if _rows.has(recipe_index) else null


## 재료 칸 누름 → 그 재료의 레시피 창을 쌓는다 (레시피 없는 커먼·언커먼은 그대로)
## from_row = 누른 칸이 있던 레시피북 줄의 레시피 (쌓인 창 안의 칸이면 −1) — 길 글자의 처음
## 누르고 같은 칸에서 뗄 때 (끌어서 스크롤했으면 아님)
func _on_material_input(ev: InputEvent, id: String, from_row: int) -> void:
	var p := Pointer.press(ev)
	if p == Pointer.DOWN:
		_pressed_mat = "%s/%d" % [id, from_row]
		return
	if p != Pointer.UP or _pressed_mat != "%s/%d" % [id, from_row]:
		return
	_pressed_mat = ""
	if _defs == null:
		return
	for rd in _defs.recipes:
		if rd.result == id:
			if from_row >= 0:
				_stack.clear()
				_root = from_row
			push_recipe(rd.index)
			return


func result_cell(recipe_index: int) -> Panel:
	return _rows[recipe_index]["result"] if _rows.has(recipe_index) else null


func material_cell(recipe_index: int, j: int) -> Panel:
	return _rows[recipe_index]["mats"][j] if _rows.has(recipe_index) else null


## 가진 재료 = 재료 등급 바탕, 없는 재료 = 어두운 회색 + 흐린 그림. 바뀔 때만 스타일을 바꾼다
func _set_material(p: Panel, g: int, owned: bool) -> void:
	var is_grade := p.get_theme_stylebox("panel").resource_name.begins_with("grade_")
	if owned and not is_grade:
		UiKit.grade_panel(p, g)
	elif not owned and is_grade:
		UiKit.set_panel_color(p, MISSING)
	p.get_child(0).modulate.a = 1.0 if owned else MISSING_ICON_ALPHA


func _unit_cell(parent: Control, pos: Vector2, id: String, color: Color, cell: float = 110.0) -> Panel:
	var p := UiKit.panel(parent, pos, Vector2(cell, cell), color)
	var t := TextureRect.new()
	t.texture = _vd.unit_texture(id) if _vd else null
	t.position = Vector2(8, 8)
	t.size = Vector2(cell - 16, cell - 16)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(t)
	return p
