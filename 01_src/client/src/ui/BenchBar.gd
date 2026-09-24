class_name BenchBar
extends Control
## 보관함 5칸 (구현사항 09 §6). 활성 구역 플레이어의 보관함을 보여 준다.

const SLOT := 170.0
const GAP := 30.0
const MARGIN := 55.0
const TOP := 10.0

var _panels: Array[Panel] = []
var _icons: Array[TextureRect] = []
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
		_panels.append(UiKit.panel(self, pos, Vector2(SLOT, SLOT), Color(0.15, 0.16, 0.2)))
		var t := TextureRect.new()
		t.position = pos + Vector2(12, 12)
		t.size = Vector2(SLOT - 24, SLOT - 24)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_icons.append(t)
	_frame = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = ViewPalette.SELECT
	sb.set_border_width_all(8)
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
		var c := Color(0.15, 0.16, 0.2)
		if u != null:
			c = ViewPalette.grade_color(u.def.grade).darkened(0.5)
		UiKit.set_panel_color(_panels[i], c)


func icon_texture(i: int) -> Texture2D:
	return _icons[i].texture


## 화면(부모) 좌표 → 칸 번호. 칸 밖이면 -1.
func slot_at(pos: Vector2) -> int:
	var local := pos - position
	for i in _panels.size():
		if Rect2(_panels[i].position, _panels[i].size).has_point(local):
			return i
	return -1


func slot_center(i: int) -> Vector2:
	return position + _panels[i].position + _panels[i].size / 2


func contains(pos: Vector2) -> bool:
	return Rect2(position, size).has_point(pos)
