class_name BenchBar
extends Control
## 보관함 칸 (구현사항 09 §6, 59 §4). 활성 구역 플레이어의 보관함을 보여 준다.
## 빈 칸은 움푹한 홈 + 작은 흐린 칸 번호 (191 §3-2), 유닛 칸은 아래에 등급 막대.
## 칸 수는 두 플레이어 중 큰 보관함 (웨이퍼 이송 로봇, 151 §5). 5칸 넘으면 폭 1080에 맞춰 줄이고, 보관함이 작은 플레이어면 남는 칸을 숨긴다.

const SLOT := 170.0
const GAP := 30.0
const MARGIN := 55.0
const TOP := 10.0
## 5칸 넘을 때 배치 (151 §5)
const WIDE_MARGIN := 30.0
const WIDE_GAP := 14.0
## 선택 테두리 모서리 둥글기 — 스킨 모서리와 맞춤 (59 §4)
const SELECT_RADIUS := 20
## 빈 칸 홈 여백·번호 글자 (191 §3-2, 전 번호 56)
const WELL_INSET := 18.0
const NUMBER_FONT := 40
const WELL_ALPHA := 0.12

var _panels: Array[Panel] = []
var _icons: Array[TextureRect] = []
var _numbers: Array[Label] = []
## 빈 칸 홈 (191 §3-2)
var _wells: Array[Panel] = []
var _grade_bars: Array[ColorRect] = []
## 탭으로 고른 칸 (-1이면 없음, 구현사항 21 §3)
var selected_index := -1
var _frame: Panel


func _init() -> void:
	position = Vector2(0, 1365)
	size = Vector2(1080, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 칸을 (다시) 만든다. 판을 새로 시작할 때마다 부른다
func build(n: int) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_panels.clear()
	_icons.clear()
	_numbers.clear()
	_wells.clear()
	_grade_bars.clear()
	selected_index = -1
	var slot := SLOT
	var gap := GAP
	var margin := MARGIN
	if n > 5:
		margin = WIDE_MARGIN
		gap = WIDE_GAP
		slot = floorf((size.x - 2 * WIDE_MARGIN - WIDE_GAP * (n - 1)) / n)
	var k := slot / SLOT
	for i in n:
		var pos := Vector2(margin + i * (slot + gap), TOP)
		_panels.append(UiKit.panel(self, pos, Vector2(slot, slot), UiTheme.SLOT))
		var well := Panel.new()
		var wsb := StyleBoxFlat.new()
		wsb.bg_color = Color(UiTheme.INK, WELL_ALPHA)  # 크림 칸 위 옅은 그늘
		wsb.set_corner_radius_all(roundi(16 * k))
		well.add_theme_stylebox_override("panel", wsb)
		# 칸 스킨 아래 턱을 뺀 윗면 안쪽
		well.position = pos + Vector2(WELL_INSET, WELL_INSET) * k
		well.size = Vector2(slot - 2 * WELL_INSET * k, slot - UiTheme.SKIN_MARGIN_BOTTOM - 2 * WELL_INSET * k + 8)
		well.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(well)
		_wells.append(well)
		var t := TextureRect.new()
		t.position = pos + Vector2(12, 12) * k
		t.size = Vector2(slot - 24 * k, slot - 24 * k)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_icons.append(t)
		var num := UiKit.label(self, pos, Vector2(slot, slot - UiTheme.SKIN_MARGIN_BOTTOM + 8), roundi(NUMBER_FONT * k), HORIZONTAL_ALIGNMENT_CENTER)
		num.text = str(i + 1)
		num.modulate = Color(UiTheme.TEXT_DIM, 0.35)
		_numbers.append(num)
		var bar := ColorRect.new()
		bar.position = pos + Vector2(24 * k, slot - UiTheme.SKIN_MARGIN_BOTTOM - 16)
		bar.size = Vector2(slot - 48 * k, 10)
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
	_frame.size = Vector2(slot, slot)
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
		var shown := i < p.bench.size()
		_panels[i].visible = shown
		_icons[i].visible = shown
		if not shown:
			_numbers[i].visible = false
			_wells[i].visible = false
			_grade_bars[i].visible = false
			if selected_index == i:
				set_selected(-1)
			continue
		var u: UnitState = p.bench[i]
		_icons[i].texture = vd.unit_texture(u.def.id) if u != null else null
		_numbers[i].visible = u == null
		_wells[i].visible = u == null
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


func well(i: int) -> Panel:
	return _wells[i]


func grade_bar(i: int) -> ColorRect:
	return _grade_bars[i]


func selection_frame() -> Panel:
	return _frame


func slot_count() -> int:
	return _panels.size()


func slot_visible(i: int) -> bool:
	return _panels[i].visible


## 화면(부모) 좌표 → 칸 번호. 칸 밖이나 숨긴 칸이면 -1.
func slot_at(pos: Vector2) -> int:
	var local := pos - position
	for i in _panels.size():
		if _panels[i].visible and Rect2(_panels[i].position, _panels[i].size).has_point(local):
			return i
	return -1


## 칸 사각형 (화면(부모) 좌표, 89 §3 안내 대상)
func slot_rect(i: int) -> Rect2:
	return Rect2(position + _panels[i].position, _panels[i].size)


func slot_center(i: int) -> Vector2:
	return position + _panels[i].position + _panels[i].size / 2


func contains(pos: Vector2) -> bool:
	return Rect2(position, size).has_point(pos)
