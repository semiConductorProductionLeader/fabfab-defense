class_name RecipeOverlay
extends Overlay
## 조합 레시피북 (구현사항 09 §8): 결과 등급 탭, 레시피마다 결과 + 재료(가진 것은 재료 등급 바탕, 없는 것은 어두운 회색 + 흐린 그림, 107 §2) + 조합 버튼.
## 한 번에 조합 (125 §4): 하위 레시피로 만들어 쓸 재료는 등급 바탕 + 초록 "조합" 띠, 버튼은 초록 "한 번에". 재료 칸을 누르면 그 재료 레시피 탭으로.

signal combine_pressed(recipe_index: int)

const GRADES := [2, 3, 4]
const ROW_H := 150.0
const MISSING := Color(0.4, 0.4, 0.45)
const MISSING_ICON_ALPHA := 0.35
const BUTTON_X := 800.0
## 재료 칸 크기·간격: 3칸 (레어·유니크) / 4칸 (전설) — 전설 줄도 버튼과 겹치지 않게 (125 §4)
const MAT_CELL := {3: 120.0, 4: 110.0}
const MAT_STEP := {3: 150.0, 4: 130.0}
const MAT_X := 250.0
const BAND_H := 30.0

var grade := 2
var _vd: ViewData
var _tabs: Array[Button] = []
var _rows_root: Control
var _defs: Defs
## recipe_index → {button, result: Panel, mats: [Panel], bands: [Control], grades: [int], deep: bool}
var _rows := {}


func _init() -> void:
	super()
	build_panel(Vector2(30, 180), Vector2(1020, 1300), tr("RECIPE"))
	for i in GRADES.size():
		var b := UiKit.button(panel, Vector2(30 + i * 250, 110), Vector2(240, 80), tr("GRADE_%d" % GRADES[i]), 32)
		b.pressed.connect(select_grade.bind(GRADES[i]))
		_tabs.append(b)
	_rows_root = Control.new()
	_rows_root.position = Vector2(0, 210)
	_rows_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_rows_root)


func setup(vd: ViewData) -> void:
	_vd = vd


func select_grade(g: int) -> void:
	grade = g
	for i in GRADES.size():
		_tabs[i].disabled = GRADES[i] == g
	for c in _rows_root.get_children():
		c.queue_free()
		_rows_root.remove_child(c)
	_rows.clear()


## 열려 있는 동안 매 프레임 부른다. 줄이 없으면 만들고, 보유 표시·버튼 상태를 갱신한다.
func refresh(state: MatchState, defs: Defs, zone: int) -> void:
	_defs = defs
	var rows := RecipeBookModel.rows(state, defs, zone, grade)
	if _rows.is_empty():
		for i in rows.size():
			_build_row(i, rows[i], defs)
	for r in rows:
		var entry: Dictionary = _rows[r["recipe_index"]]
		var mats: Array = r["materials"]
		for j in mats.size():
			var st: int = mats[j]["state"]
			_set_material(entry["mats"][j], entry["grades"][j], st != 0)
			entry["bands"][j].visible = st == 2
		var pl: Label = entry["placed"]
		var n_placed: int = r["placed_used"]
		pl.visible = r["can_combine"] and n_placed > 0
		if pl.visible and entry["placed_n"] != n_placed:
			entry["placed_n"] = n_placed
			pl.text = tr("RECIPE_PLACED").format({"n": n_placed})
			UiKit.fit(pl, 20)
		var b: Button = entry["button"]
		b.disabled = not r["can_combine"]
		if entry["deep"] != r["deep"]:
			entry["deep"] = r["deep"]
			b.text = tr("RECIPE_DEEP") if r["deep"] else tr("RECIPE")
			b.theme_type_variation = &"PrimaryButton" if r["deep"] else &""


func combine_button(recipe_index: int) -> Button:
	return _rows[recipe_index]["button"] if _rows.has(recipe_index) else null


func _build_row(i: int, r: Dictionary, defs: Defs) -> void:
	var y := i * ROW_H
	var res: String = r["result"]
	var result := _unit_cell(Vector2(30, y), res, MISSING)
	UiKit.grade_panel(result, defs.unit_by_id[res].grade)
	var name_label := UiKit.label(_rows_root, Vector2(30, y + 110), Vector2(200, 36), 24, HORIZONTAL_ALIGNMENT_CENTER)
	name_label.text = _vd.name_of("units", res) if _vd else res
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
		var c := _unit_cell(Vector2(MAT_X + j * step, y + 10 + (120.0 - cell) / 2.0), id, MISSING, cell)
		c.get_child(0).modulate.a = MISSING_ICON_ALPHA
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		c.gui_input.connect(_on_material_input.bind(id))
		mats.append(c)
		bands.append(_craft_band(c, cell))
		grades.append(defs.unit_by_id[id].grade)
	var b := UiKit.button(_rows_root, Vector2(BUTTON_X, y + 20), Vector2(180, 90), tr("RECIPE"), 32)
	b.pressed.connect(func() -> void: combine_pressed.emit(r["recipe_index"]))
	# 쓸 배치 유닛 수 (하위 재료 포함, 리뷰 I1): 판 위 유닛이 빠진다는 것을 미리 보인다
	var placed := UiKit.label(_rows_root, Vector2(BUTTON_X, y + 114), Vector2(180, 30), 20, HORIZONTAL_ALIGNMENT_CENTER)
	placed.add_theme_color_override("font_color", UiTheme.DIM_INK)
	placed.visible = false
	_rows[r["recipe_index"]] = {"button": b, "result": result, "mats": mats, "bands": bands, "grades": grades,
		"deep": false, "placed": placed, "placed_n": -1}


func placed_label(recipe_index: int) -> Label:
	return _rows[recipe_index]["placed"] if _rows.has(recipe_index) else null


## 칸 아래쪽 초록 "조합" 띠 (만들어 쓸 재료)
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


## 재료 칸 누름 → 그 재료를 만드는 레시피의 등급 탭 (없으면 그대로)
func _on_material_input(ev: InputEvent, id: String) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if _defs == null:
		return
	for rd in _defs.recipes:
		if rd.result == id:
			select_grade(_defs.unit_by_id[id].grade)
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


func _unit_cell(pos: Vector2, id: String, color: Color, cell: float = 110.0) -> Panel:
	var p := UiKit.panel(_rows_root, pos, Vector2(cell, cell), color)
	var t := TextureRect.new()
	t.texture = _vd.unit_texture(id) if _vd else null
	t.position = Vector2(8, 8)
	t.size = Vector2(cell - 16, cell - 16)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(t)
	return p
