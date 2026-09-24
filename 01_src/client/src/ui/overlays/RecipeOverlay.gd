class_name RecipeOverlay
extends Overlay
## 조합 레시피북 (구현사항 09 §8): 결과 등급 탭, 레시피마다 결과 + 재료(가진 것은 초록, 없는 것은 회색) + 조합 버튼.

signal combine_pressed(recipe_index: int)

const GRADES := [2, 3, 4]
const ROW_H := 150.0
const OWNED := Color(0.45, 0.9, 0.5)
const MISSING := Color(0.4, 0.4, 0.45)

var grade := 2
var _vd: ViewData
var _tabs: Array[Button] = []
var _rows_root: Control
## recipe_index → {button, mats: [Panel]}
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
	var rows := RecipeBookModel.rows(state, defs, zone, grade)
	if _rows.is_empty():
		for i in rows.size():
			_build_row(i, rows[i], defs)
	for r in rows:
		var entry: Dictionary = _rows[r["recipe_index"]]
		var mats: Array = r["materials"]
		for j in mats.size():
			UiKit.set_panel_color(entry["mats"][j], OWNED if mats[j]["owned"] else MISSING)
		entry["button"].disabled = not r["can_combine"]


func combine_button(recipe_index: int) -> Button:
	return _rows[recipe_index]["button"] if _rows.has(recipe_index) else null


func _build_row(i: int, r: Dictionary, defs: Defs) -> void:
	var y := i * ROW_H
	var res: String = r["result"]
	_unit_cell(Vector2(30, y), res, ViewPalette.grade_color(defs.unit_by_id[res].grade))
	UiKit.label(_rows_root, Vector2(30, y + 110), Vector2(200, 36), 24, HORIZONTAL_ALIGNMENT_CENTER).text = _vd.name_of("units", res) if _vd else res
	var mats: Array[Panel] = []
	var mat_list: Array = r["materials"]
	for j in mat_list.size():
		mats.append(_unit_cell(Vector2(250 + j * 150, y + 10), mat_list[j]["id"], MISSING, 120.0))
	var b := UiKit.button(_rows_root, Vector2(800, y + 20), Vector2(180, 90), tr("RECIPE"), 32)
	b.pressed.connect(func() -> void: combine_pressed.emit(r["recipe_index"]))
	_rows[r["recipe_index"]] = {"button": b, "mats": mats}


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
