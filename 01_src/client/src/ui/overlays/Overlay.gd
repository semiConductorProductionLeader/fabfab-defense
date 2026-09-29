class_name Overlay
extends Control
## 모달 오버레이 바탕: 화면 전체를 어둡게 덮고 가운데 패널을 둔다. 패널 밖을 누르면 닫힌다.
## 오버레이가 열려 있어도 게임은 계속 진행된다 (구현사항 09 §8).

signal closed

const SCREEN := Vector2(1080, 1920)
## 리본 제목·X 닫기 (69 §2)
const NEW_ICONS: Array[String] = ["close", "ad", "home", "retry"]
const RIBBON_MAX_W := 640.0
const RIBBON_SIDE := 120.0
const RIBBON_H := 100.0
const RIBBON_Y := -34.0
const TITLE_FONT := 44
const TITLE_MIN_FONT := 26
const CLOSE_SIZE := 100.0
const CLOSE_IN := 84.0
const CLOSE_Y := -28.0

var panel: Panel
## 패널 위에 걸친 빨간 리본. 제목이 ""이면 숨는다
var ribbon: Panel
var title_label: Label
var close_button: Button
## build_panel에 준 y (1920 높이 기준). 화면이 더 길면 open에서 가운데로 옮긴다
var _panel_y := 0.0
var _title_font := UiTheme.fs(TITLE_FONT)
var _dim: ColorRect
## 열릴 때 소리 (256 §5). 빈 값 = 없음 (자기 소리가 있는 창)
var open_sfx := &"ui_open"


func _init() -> void:
	size = SCREEN
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.55)
	_dim.size = SCREEN
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)


## 패널, 제목, 닫기 버튼을 만든다. 자식 클래스가 _init에서 부른다.
func build_panel(pos: Vector2, panel_size: Vector2, title: String) -> void:
	_panel_y = pos.y
	panel = UiKit.panel(self, pos, panel_size, UiTheme.WINDOW)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var rw := minf(RIBBON_MAX_W, panel_size.x - 2 * RIBBON_SIDE)
	ribbon = Panel.new()
	ribbon.position = Vector2((panel_size.x - rw) / 2.0, RIBBON_Y)
	ribbon.size = Vector2(rw, RIBBON_H)
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.theme = UiTheme.shared()
	panel.add_child(ribbon)
	title_label = UiKit.label(ribbon, Vector2.ZERO, Vector2.ZERO, TITLE_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	title_label.theme_type_variation = &"ButtonLabel"  # 젤리 리본 글자 = 버튼 글자 (159 §4)
	set_ribbon(rw, RIBBON_H, TITLE_FONT, "btn_red")
	close_button = UiKit.icon_button(panel, Vector2(panel_size.x - CLOSE_IN, CLOSE_Y), Vector2(CLOSE_SIZE, CLOSE_SIZE), "close", &"RedButton")
	close_button.tooltip_text = tr("CLOSE")
	close_button.pressed.connect(close)
	set_title(title)


## 리본 크기·스킨·글자 크기를 바꾼다 (결과 화면은 더 크게, 패배는 회색 — 69 §3). 가로 가운데 유지
func set_ribbon(w: float, h: float, font_size: int, kit: String) -> void:
	_title_font = UiTheme.fs(font_size)
	ribbon.position.x = (panel.size.x - w) / 2.0
	ribbon.size = Vector2(w, h)
	ribbon.add_theme_stylebox_override("panel", UiTheme.kit_box(kit, UiTheme.BUTTON_FALLBACK["RedButton"] if kit == "btn_red" else UiTheme.DISABLED))
	title_label.position = Vector2(12, 4)
	title_label.size = Vector2(w - 24, h - 28)  # 젤리 스킨의 면 가운데 (아래 턱 위, 159 §5)
	set_title(title_label.text)


## 제목을 바꾸고 리본 안에 들어가게 글자를 줄인다 (26까지). ""이면 리본을 숨긴다
func set_title(text: String) -> void:
	title_label.text = text
	ribbon.visible = text != ""
	var font := title_label.get_theme_font(&"font")
	var fs := _title_font
	while fs > TITLE_MIN_FONT and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > title_label.size.x:
		fs = maxi(TITLE_MIN_FONT, fs - 2)
	title_label.add_theme_font_size_override("font_size", fs)


func open() -> void:
	fit_to_parent()
	if not visible:
		Sfx.play(open_sfx)
	visible = true


## 부모 높이(긴 화면, 구현사항 17 §5a)에 맞춰 덮개를 늘리고 패널을 세로 가운데로
func fit_to_parent() -> void:
	var p := get_parent() as Control
	if p == null:
		return
	size = Vector2(SCREEN.x, maxf(SCREEN.y, p.size.y))
	_fit_dim()
	if panel != null:
		panel.position.y = _panel_y + (size.y - SCREEN.y) / 2.0


## 어둡게 덮기는 창 전체: 판 화면은 안전 영역 안에 놓이고 짧은 화면에선 줄어드니,
## 창 사각형을 이 노드 좌표로 바꿔 위아래(노치·홈 막대)·양옆 띠까지 덮는다
func _fit_dim() -> void:
	_dim.position = Vector2.ZERO
	_dim.size = size
	if not is_inside_tree():
		return
	var inv := get_global_transform_with_canvas().affine_inverse()
	var vr := get_viewport_rect()
	var r := Rect2(inv * vr.position, Vector2.ZERO).expand(inv * vr.end).merge(Rect2(Vector2.ZERO, size))
	_dim.position = r.position
	_dim.size = r.size


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if not _hits_panel(event.position):
			close()
		accept_event()


## 패널, 또는 패널 위로 걸친 리본·X (리뷰 I-1)
func _hits_panel(pos: Vector2) -> bool:
	if panel == null:
		return false
	var local := pos - panel.position
	if Rect2(Vector2.ZERO, panel.size).has_point(local):
		return true
	for c: Control in [ribbon, close_button]:
		if c.visible and c.get_rect().has_point(local):
			return true
	return false
