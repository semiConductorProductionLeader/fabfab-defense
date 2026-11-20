class_name GuideView
extends Control
## 첫 판 안내 그리기 (구현사항 89 §3): 크림 말풍선 + 꼬리, 대상 둘레 노란 빛 테두리, 흔들리는 화살표.
## 판 조작을 막지 않는다 — "건너뛰기" 버튼만 누름을 받는다.

signal skip_pressed

## 107 §1: 글자 1.3배에 세 줄이 들어가게 760×240 → 840×270
const BUBBLE := Vector2(840, 270)
const FONT := 34
const MARGIN := 40.0
## 대상 ↔ 화살표 끝 / 화살표 길이 / 꼬리
const ARROW_GAP := 60.0
const ARROW := Vector2(68, 60)
## 화살표 테두리(1.18배)가 밖으로 나오는 만큼
const ARROW_EDGE := 8.0
const TAIL := Vector2(48, 44)
const GLOW_PAD := 10.0
const GLOW_WIDTH := 10
const GLOW_PERIOD := 0.8
const BOB := 12.0
const BOB_PERIOD := 1.0
const SKIP := Vector2(190, 58)
## 끌기 손짓 (99 §2): 움직이는 시간 / 쉬는 시간
const DRAG_MOVE := 1.0
const DRAG_REST := 0.4

var bubble: Panel
var label: Label
var skip_button: Button
var glow: Panel
var arrow: Polygon2D
var _arrow_edge: Polygon2D
var tail: Polygon2D
## 배치 안내 끌기 커서·놓을 칸 테두리 (99 §2)
var drag_cursor: Polygon2D
var drag_glow: Panel
var _drag_from := Vector2.ZERO
var _drag_to := Vector2.ZERO
var _drag_t := 0.0
## 대상이 화면 위쪽 절반이면 말풍선이 아래, 꼬리·화살표가 위를 가리킨다
var pointing_up := false
const FILL_ALPHA := 0.12
const SHADOW := 14

var _park := Rect2()
## 아래를 가리키는 화살표가 덮지 않을 사각형들 (이 노드 좌표 — 판 화면의 코인·칩 알약, 344 리뷰).
## 화살표가 여기에 걸치면 대상 안쪽으로 내려 끝이 대상 위 가장자리 안에 들어간다
var avoid: Array[Rect2] = []
var _target := Rect2()
var _arrow_y := 0.0
var _t := 0.0


func _init() -> void:
	size = MatchScreen.SCREEN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	glow = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UiTheme.ACCENT, FILL_ALPHA)
	sb.border_color = UiTheme.ACCENT
	sb.set_border_width_all(GLOW_WIDTH)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(UiTheme.ACCENT, 0.55)
	sb.shadow_size = SHADOW
	glow.add_theme_stylebox_override("panel", sb)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)
	arrow = Polygon2D.new()
	arrow.color = UiTheme.ACCENT
	add_child(arrow)
	# 화살표 테두리: 같은 모양을 조금 크게 뒤에
	_arrow_edge = Polygon2D.new()
	_arrow_edge.color = UiTheme.OUTLINE
	_arrow_edge.show_behind_parent = true
	arrow.add_child(_arrow_edge)
	tail = Polygon2D.new()
	tail.color = UiTheme.WINDOW
	add_child(tail)
	drag_glow = Panel.new()
	var dg := StyleBoxFlat.new()
	dg.bg_color = Color(UiTheme.ACCENT, 0.0)
	dg.border_color = UiTheme.ACCENT
	dg.set_border_width_all(8)
	dg.set_corner_radius_all(14)
	drag_glow.add_theme_stylebox_override("panel", dg)
	drag_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_glow.visible = false
	add_child(drag_glow)
	bubble = UiKit.panel(self, Vector2.ZERO, BUBBLE, UiTheme.WINDOW)
	label = UiKit.label(bubble, Vector2(32, 16), Vector2(BUBBLE.x - 64, BUBBLE.y - SKIP.y - 40), FONT, HORIZONTAL_ALIGNMENT_CENTER)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skip_button = UiKit.button(bubble, BUBBLE - SKIP - Vector2(28, 22), SKIP, "", 26)
	for st: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = UiTheme.DISABLED if st in [&"normal", &"hover"] else UiTheme.DISABLED.darkened(0.2)
		g.set_corner_radius_all(14)
		skip_button.add_theme_stylebox_override(st, g)
	skip_button.pressed.connect(func() -> void: skip_pressed.emit())
	# 커서: 흰 화살표 + 테두리, 끝이 (0,0). 말풍선보다 위
	drag_cursor = Polygon2D.new()
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(0, 64), Vector2(16, 50), Vector2(28, 76),
			Vector2(40, 70), Vector2(28, 45), Vector2(48, 44)])
	drag_cursor.polygon = pts
	drag_cursor.color = Color.WHITE
	var edge := Polygon2D.new()
	var mid := Vector2(20, 40)
	var big := PackedVector2Array()
	for v in pts:
		big.append(mid + (v - mid) * 1.2)
	edge.polygon = big
	edge.color = UiTheme.OUTLINE
	edge.show_behind_parent = true
	drag_cursor.add_child(edge)
	drag_cursor.visible = false
	add_child(drag_cursor)


## target: 이 노드 좌표의 대상 사각형. bottom_limit: 아래를 가리킬 때 말풍선(꼬리 포함)이 넘지 않을 y
## (보관함 칸 위에 건너뛰기가 오지 않게, 최종 리뷰 I1)
## park: 넓이가 있고 대상 위쪽이면 아래를 가리키는 말풍선을 그 가운데에 둔다 (튜토리얼 빈 동료 구역, 101 §3)
func show_step(text: String, target: Rect2, bottom_limit := INF, park := Rect2()) -> void:
	skip_button.text = tr("GUIDE_SKIP")
	visible = true
	if label.text == text and _target == target and _park == park:
		return
	label.text = text
	_target = target
	_park = park
	pointing_up = target.get_center().y < size.y / 2.0
	glow.position = target.position - Vector2(GLOW_PAD, GLOW_PAD)
	glow.size = target.size + Vector2(GLOW_PAD, GLOW_PAD) * 2.0
	var cx := target.get_center().x
	var bx := clampf(cx - BUBBLE.x / 2.0, MARGIN, size.x - MARGIN - BUBBLE.x)
	var tail_x := clampf(cx - bx, 40.0, BUBBLE.x - 40.0)
	var h := TAIL.x / 2.0
	if pointing_up:
		_arrow_y = target.end.y + GLOW_PAD + 6.0
		arrow.polygon = PackedVector2Array([Vector2(0, 0), Vector2(ARROW.x / 2, ARROW.y), Vector2(-ARROW.x / 2, ARROW.y)])
		var by := target.end.y + ARROW_GAP + ARROW.y + TAIL.y
		bubble.position = Vector2(bx, by)
		# 말풍선이 판 칸 위에 걸치므로 건너뛰기는 위쪽 오른편 (판 칸보다 위)
		skip_button.position = Vector2(BUBBLE.x - SKIP.x - 28, 18)
		label.position = Vector2(32, SKIP.y + 24)
		tail.polygon = PackedVector2Array([Vector2(bx + tail_x - h, by + 2), Vector2(bx + tail_x, by - TAIL.y), Vector2(bx + tail_x + h, by + 2)])
	else:
		_arrow_y = _arrow_tip_down(target, cx)
		arrow.polygon = PackedVector2Array([Vector2(0, 0), Vector2(ARROW.x / 2, -ARROW.y), Vector2(-ARROW.x / 2, -ARROW.y)])
		var by := minf(target.position.y - ARROW_GAP - ARROW.y - TAIL.y, bottom_limit - TAIL.y) - BUBBLE.y
		if park.has_area() and park.end.y <= target.position.y:
			by = clampf(park.get_center().y - BUBBLE.y / 2.0, MARGIN, by)
		bubble.position = Vector2(bx, by)
		skip_button.position = BUBBLE - SKIP - Vector2(28, 22)
		label.position = Vector2(32, 16)
		var bottom := by + BUBBLE.y - UiTheme.SKIN_MARGIN_BOTTOM
		tail.polygon = PackedVector2Array([Vector2(bx + tail_x - h, bottom - 2), Vector2(bx + tail_x, bottom + TAIL.y), Vector2(bx + tail_x + h, bottom - 2)])
	var edge := PackedVector2Array()
	var mid := (arrow.polygon[0] + arrow.polygon[1] + arrow.polygon[2]) / 3.0
	for v in arrow.polygon:
		edge.append(mid + (v - mid) * 1.18)
	_arrow_edge.polygon = edge
	arrow.position = Vector2(cx, _arrow_y)
	advance(0.0)


## 아래를 가리키는 화살표 끝 y: 보통은 대상 바로 위. 화살표(흔들림·테두리 포함)가 avoid에 걸치면 그 아래로 내려
## 대상 위쪽에 겹쳐 그린다 (대상 아래 끝은 넘지 않는다)
func _arrow_tip_down(target: Rect2, cx: float) -> float:
	var tip := target.position.y - GLOW_PAD - 6.0
	var top := tip
	for r in avoid:
		var a := arrow_rect_down(cx, tip)
		if a.intersects(r):
			top = maxf(top, r.end.y + BOB + ARROW_EDGE)
	if top == tip:
		return tip
	return minf(top + ARROW.y, target.end.y - GLOW_PAD)


## 끝이 tip인 아래 화살표가 흔들리며 차지하는 사각형 (테두리 포함)
static func arrow_rect_down(cx: float, tip: float) -> Rect2:
	var w := ARROW.x + ARROW_EDGE * 2.0
	return Rect2(cx - w / 2.0, tip - ARROW.y - BOB - ARROW_EDGE, w, ARROW.y + BOB * 2.0 + ARROW_EDGE * 2.0)


## 빛 테두리 안쪽 채움·그림자를 끈다 (그림자는 안쪽까지 덮는다. 대상이 큰 버튼일 때 색을 덮지 않게, 95 §2)
func clear_fill() -> void:
	set_fill(false)


## 빛 테두리 안쪽 채움·그림자 켜고 끄기 (팝업 위 안내는 끈다, 101 §2)
func set_fill(on: bool) -> void:
	var sb: StyleBoxFlat = glow.get_theme_stylebox("panel")
	sb.bg_color.a = FILL_ALPHA if on else 0.0
	sb.shadow_size = SHADOW if on else 0


func hide_step() -> void:
	visible = false
	hide_drag()


## 배치 안내: from(보관함 칸 가운데) → to(놓을 칸)로 커서를 되풀이해 끈다
func show_drag(from: Vector2, to: Rect2) -> void:
	drag_glow.position = to.position
	drag_glow.size = to.size
	if not drag_cursor.visible or _drag_from != from or _drag_to != to.get_center():
		_drag_t = 0.0
	_drag_from = from
	_drag_to = to.get_center()
	drag_glow.visible = true
	drag_cursor.visible = true
	_place_cursor()


func hide_drag() -> void:
	drag_cursor.visible = false
	drag_glow.visible = false


func _place_cursor() -> void:
	var k := clampf(fmod(_drag_t, DRAG_MOVE + DRAG_REST) / DRAG_MOVE, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	drag_cursor.position = _drag_from.lerp(_drag_to, k)


## 빛 깜빡임·화살표 흔들림
func advance(delta: float) -> void:
	_t += delta
	if drag_cursor.visible:
		_drag_t += delta
		_place_cursor()
	glow.modulate.a = 0.725 + 0.275 * cos(TAU * _t / GLOW_PERIOD)
	var bob := BOB * sin(TAU * _t / BOB_PERIOD)
	arrow.position.y = _arrow_y + (bob if pointing_up else -bob)
