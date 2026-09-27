class_name BenchBar
extends Control
## 보관함 칸 (구현사항 09 §6, 59 §4). 활성 구역 플레이어의 보관함을 보여 준다.
## 빈 칸은 짙은 강철 트레이 + 부품 소켓(BenchSocket), 칸 번호 없음 (203 §6, 191 §3-2를 바꿈). 유닛 칸은 아래에 등급 막대.
## 칸 수는 두 플레이어 중 큰 보관함 (웨이퍼 이송 로봇, 151 §5). 보관함이 작은 플레이어면 남는 칸을 숨긴다.
## 칸 크기는 늘 같고, 5칸을 넘으면 가로로 스크롤한다 (226 §3 — 전: 폭 1080에 맞춰 줄임). 칸들은 content 안에서 −scroll_x만큼 밀린다.

## 1920 화면에서 y (긴 화면이면 MatchScreen이 판이 길어진 만큼 내린다, 203 §12)
const Y := 1365.0
const SLOT := 170.0
const GAP := 30.0
const MARGIN := 55.0
const TOP := 10.0
## 스크롤 표시 줄 (226 §3): 칸 아래 얇은 줄, 보이는 범위는 밝은 막대
const TRACK_Y := 183.0
const TRACK_H := 8.0
const TRACK_COLOR := Color(0, 0, 0, 0.15)
const THUMB_COLOR := Color(0.16, 0.2, 0.3, 0.85)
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
## 칸을 담아 가로로 미는 노드 (226 §3)
var content: Control
var scroll_x := 0.0
var _track: ColorRect
var _thumb: ColorRect


func _init() -> void:
	position = Vector2(0, Y)
	size = Vector2(1080, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	_track = ColorRect.new()
	_track.color = TRACK_COLOR
	_track.position = Vector2(MARGIN, TRACK_Y)
	_track.size = Vector2(size.x - 2 * MARGIN, TRACK_H)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_track)
	_thumb = ColorRect.new()
	_thumb.color = THUMB_COLOR
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.add_child(_thumb)


## 칸을 (다시) 만든다. 판을 새로 시작할 때마다 부른다
func build(n: int) -> void:
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	_panels.clear()
	_icons.clear()
	_sockets.clear()
	_grade_bars.clear()
	selected_index = -1
	var slot := SLOT
	var k := 1.0
	for i in n:
		var pos := Vector2(MARGIN + i * (slot + GAP), TOP)
		_panels.append(UiKit.panel(content, pos, Vector2(slot, slot), TRAY))
		var sock := BenchSocket.new()
		sock.k = k
		# 칸 스킨 아래 턱을 뺀 윗면 안쪽
		sock.position = pos + Vector2(WELL_INSET, WELL_INSET) * k
		sock.size = Vector2(slot - 2 * WELL_INSET * k, slot - UiTheme.SKIN_MARGIN_BOTTOM - 2 * WELL_INSET * k + 8)
		content.add_child(sock)
		_sockets.append(sock)
		var t := TextureRect.new()
		t.position = pos + Vector2(12, 12) * k
		t.size = Vector2(slot - 24 * k, slot - 24 * k)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(t)
		_icons.append(t)
		var bar := ColorRect.new()
		bar.position = pos + Vector2(24 * k, slot - UiTheme.SKIN_MARGIN_BOTTOM - 16)
		bar.size = Vector2(slot - 48 * k, 10)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = false
		content.add_child(bar)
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
	content.add_child(_frame)
	scroll_to(0.0)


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
	scroll_to(scroll_x)  # 칸 수가 바뀌면 범위 안으로 (226 §3)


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


## 보이는 칸 수 (숨긴 칸 빼고)
func shown_count() -> int:
	var n := 0
	for pnl in _panels:
		if pnl.visible:
			n += 1
	return n


## 스크롤 끝 (보이는 칸이 막대 폭보다 넓은 만큼, 226 §3)
func max_scroll() -> float:
	var n := shown_count()
	var w := 2 * MARGIN + n * SLOT + maxi(0, n - 1) * GAP
	return maxf(0.0, w - size.x)


func can_scroll() -> bool:
	return max_scroll() > 0.0


func scroll_to(x: float) -> void:
	scroll_x = clampf(x, 0.0, max_scroll())
	content.position.x = -scroll_x
	var mx := max_scroll()
	_track.visible = mx > 0.0
	if mx > 0.0:
		var tw := _track.size.x
		var total := size.x + mx
		_thumb.size = Vector2(tw * size.x / total, TRACK_H)
		_thumb.position = Vector2(tw * scroll_x / total, 0)


func scroll_by(dx: float) -> void:
	scroll_to(scroll_x + dx)


## 화면(부모) 좌표 → 칸 번호. 칸 밖, 숨긴 칸, 막대 밖으로 밀려 난 곳이면 -1.
func slot_at(pos: Vector2) -> int:
	var in_bar := pos - position
	if in_bar.x < 0.0 or in_bar.x >= size.x:
		return -1
	var local := in_bar + Vector2(scroll_x, 0)
	for i in _panels.size():
		if _panels[i].visible and Rect2(_panels[i].position, _panels[i].size).has_point(local):
			return i
	return -1


## 칸 사각형 (화면(부모) 좌표, 89 §3 안내 대상)
func slot_rect(i: int) -> Rect2:
	return Rect2(position + content.position + _panels[i].position, _panels[i].size)


func slot_center(i: int) -> Vector2:
	return position + content.position + _panels[i].position + _panels[i].size / 2


func contains(pos: Vector2) -> bool:
	return Rect2(position, size).has_point(pos)
