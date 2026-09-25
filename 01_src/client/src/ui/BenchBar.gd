class_name BenchBar
extends Control
## 보관함 5칸 (구현사항 09 §6, 59 §4). 활성 구역 플레이어의 보관함을 보여 준다.
## 빈 칸은 흐린 칸 번호, 유닛 칸은 아래에 등급 막대.

const SLOT := 170.0
const GAP := 30.0
const MARGIN := 55.0
const TOP := 10.0
## 선택 테두리 모서리 둥글기 — 스킨 모서리와 맞춤 (59 §4)
const SELECT_RADIUS := 20

var _panels: Array[Panel] = []
var _icons: Array[TextureRect] = []
var _numbers: Array[Label] = []
var _grade_bars: Array[ColorRect] = []
## 탭으로 고른 칸 (-1이면 없음, 구현사항 21 §3)
var selected_index := -1
var _frame: Panel


func _init() -> void:
	position = Vector2(0, 1365)
	size = Vector2(1080, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func build(n: int) -> void:
	for i in n:
		var pos := Vector2(MARGIN + i * (SLOT + GAP), TOP)
		_panels.append(UiKit.panel(self, pos, Vector2(SLOT, SLOT), UiTheme.SLOT))
		var t := TextureRect.new()
		t.position = pos + Vector2(12, 12)
		t.size = Vector2(SLOT - 24, SLOT - 24)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_icons.append(t)
		var num := UiKit.label(self, pos, Vector2(SLOT, SLOT - UiTheme.SKIN_MARGIN_BOTTOM + 8), 56, HORIZONTAL_ALIGNMENT_CENTER)
		num.text = str(i + 1)
		num.modulate = Color(UiTheme.TEXT_DIM, 0.45)
		_numbers.append(num)
		var bar := ColorRect.new()
		bar.position = pos + Vector2(24, SLOT - UiTheme.SKIN_MARGIN_BOTTOM - 16)
		bar.size = Vector2(SLOT - 48, 10)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = false
		add_child(bar)
		_grade_bars.append(bar)
	_frame = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = ViewPalette.SELECT
	sb.set_border_width_all(8)
	sb.set_corner_radius_all(SELECT_RADIUS)
	_frame.add_theme_stylebox_override("panel", sb)
	_frame.size = Vector2(SLOT, SLOT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	add_child(_frame)


func set_selected(i: int) -> void:
	selected_index = i if i >= 0 and i < _panels.size() else -1
	_frame.visible = selected_index >= 0
	if selected_index >= 0:
		_frame.position = _panels[selected_index].position


func refresh(p: PlayerState, vd: ViewData) -> void:
	for i in _icons.size():
		var u: UnitState = p.bench[i] if i < p.bench.size() else null
		_icons[i].texture = vd.unit_texture(u.def.id) if u != null else null
		_numbers[i].visible = u == null
		_grade_bars[i].visible = u != null
		var c := UiTheme.SLOT
		if u != null:
			c = ViewPalette.grade_color(u.def.grade).darkened(0.5)
			_grade_bars[i].color = ViewPalette.grade_color(u.def.grade)
		UiKit.set_panel_color(_panels[i], c)


func icon_texture(i: int) -> Texture2D:
	return _icons[i].texture


func number_label(i: int) -> Label:
	return _numbers[i]


func grade_bar(i: int) -> ColorRect:
	return _grade_bars[i]


func selection_frame() -> Panel:
	return _frame


## 화면(부모) 좌표 → 칸 번호. 칸 밖이면 -1.
func slot_at(pos: Vector2) -> int:
	var local := pos - position
	for i in _panels.size():
		if Rect2(_panels[i].position, _panels[i].size).has_point(local):
			return i
	return -1


## 칸 사각형 (화면(부모) 좌표, 89 §3 안내 대상)
func slot_rect(i: int) -> Rect2:
	return Rect2(position + _panels[i].position, _panels[i].size)


func slot_center(i: int) -> Vector2:
	return position + _panels[i].position + _panels[i].size / 2


func contains(pos: Vector2) -> bool:
	return Rect2(position, size).has_point(pos)
