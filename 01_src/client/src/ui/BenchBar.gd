class_name BenchBar
extends Control
## 보관함 칸 (구현사항 09 §6, 59 §4). 활성 구역 플레이어의 보관함을 보여 준다.
## 빈 칸은 짙은 강철 트레이 + 부품 소켓(BenchSocket), 칸 번호 없음 (203 §6, 191 §3-2를 바꿈). 유닛 칸은 아래에 등급 막대.
## 칸 수는 두 플레이어 중 큰 보관함 (웨이퍼 이송 로봇, 151 §5). 5칸 넘으면 폭 1080에 맞춰 줄이고, 보관함이 작은 플레이어면 남는 칸을 숨긴다.

## 1920 화면에서 y (긴 화면이면 MatchScreen이 판이 길어진 만큼 내린다, 203 §12)
const Y := 1365.0
const SLOT := 170.0
const GAP := 30.0
const MARGIN := 55.0
const TOP := 10.0
## 5칸 넘을 때 배치 (151 §5)
const WIDE_MARGIN := 30.0
const WIDE_GAP := 14.0
## 선택 테두리 모서리 둥글기 — 스킨 모서리와 맞춤 (59 §4)
const SELECT_RADIUS := 20
## 빈 칸 소켓 여백 (191 §3-2 홈 여백 그대로), 빈 칸 트레이 색 (203 §6, 전 크림 UiTheme.SLOT)
const WELL_INSET := 18.0
const TRAY := Color("46557a")

var _panels: Array[Panel] = []
var _icons: Array[TextureRect] = []
## 빈 칸 소켓 (203 §6)
var _sockets: Array[BenchSocket] = []
var _grade_bars: Array[ColorRect] = []
## 탭으로 고른 칸 (-1이면 없음, 구현사항 21 §3)
var selected_index := -1
var _frame: Panel


func _init() -> void:
	position = Vector2(0, Y)
	size = Vector2(1080, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 칸을 (다시) 만든다. 판을 새로 시작할 때마다 부른다
func build(n: int) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_panels.clear()
	_icons.clear()
	_sockets.clear()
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
		_panels.append(UiKit.panel(self, pos, Vector2(slot, slot), TRAY))
		var sock := BenchSocket.new()
		sock.k = k
		# 칸 스킨 아래 턱을 뺀 윗면 안쪽
		sock.position = pos + Vector2(WELL_INSET, WELL_INSET) * k
		sock.size = Vector2(slot - 2 * WELL_INSET * k, slot - UiTheme.SKIN_MARGIN_BOTTOM - 2 * WELL_INSET * k + 8)
		add_child(sock)
		_sockets.append(sock)
		var t := TextureRect.new()
		t.position = pos + Vector2(12, 12) * k
		t.size = Vector2(slot - 24 * k, slot - 24 * k)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		_icons.append(t)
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
			_sockets[i].visible = false
			_grade_bars[i].visible = false
			if selected_index == i:
				set_selected(-1)
			continue
		var u: UnitState = p.bench[i]
		_icons[i].texture = vd.unit_texture(u.def.id) if u != null else null
		_sockets[i].visible = u == null
		_grade_bars[i].visible = u != null
		var c := TRAY
		if u != null:
			c = ViewPalette.grade_color(u.def.grade).darkened(0.5)
			_grade_bars[i].color = ViewPalette.grade_color(u.def.grade)
		UiKit.set_panel_color(_panels[i], c)


func icon_texture(i: int) -> Texture2D:
	return _icons[i].texture


func socket(i: int) -> BenchSocket:
	return _sockets[i]


## 칸 바탕 곱하기 색 (빈 칸 TRAY, 유닛 칸 등급 색 어둡게)
func slot_color(i: int) -> Color:
	var sb := _panels[i].get_theme_stylebox("panel")
	return sb.modulate_color if sb is StyleBoxTexture else sb.bg_color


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
