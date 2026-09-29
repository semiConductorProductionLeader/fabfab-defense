class_name VolumeSlider
extends Control
## 젤리 소리 크기 슬라이더 (구현사항 15 §5 바뀜 1): 굵은 짙은 외곽선의 둥근 홈, 밝은 색 채움(광택 띠), 큰 노란 젤리 손잡이.
## 스킨은 tools/art/make_volume_slider.py (skin/slider_track·slider_fill_<색>·slider_knob). 값 0~100.
## 홈 아무 데나 누르면 그 자리로 가고 끌면 따라온다. 누르는 영역은 위아래로 HIT_PAD만큼 더 크다 (휴대폰 손가락).

## 끄는 중 값이 바뀌었다 (버스에 바로 넣는 데 쓴다 — 저장은 하지 않는다)
signal value_changed(v: int)
## 손을 뗐다 (이때 저장한다)
signal drag_ended(v: int)

const TRACK_H := 44
const FILL_H := 32
const KNOB := 68
## 홈 외곽선 (텍셀) — 채움이 이 안쪽에 들어간다
const TRACK_OL := 6
## 누르는 영역 위아래 여유
const HIT_PAD := 24
const FILL_KITS := {"green": Color("8fd91d"), "orange": Color("ef9b37")}

var value := 0
var dragging := false
var _track: StyleBox
var _fill: StyleBox
var _knob: Texture2D


func _init(fill_color: String = "green") -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_track = UiTheme.kit_box("slider_track", Color("706280"))
	_fill = UiTheme.kit_box("slider_fill_" + fill_color, FILL_KITS.get(fill_color, Color.WHITE))
	for sb: StyleBox in [_track, _fill]:
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			sb.set_content_margin(side, 0)
	var path := UiTheme.KIT_DIR + "slider_knob.png"
	_knob = load(path) if ResourceLoader.exists(path) else null


func set_value(v: int) -> void:
	var c := clampi(v, 0, AudioSettings.MAX_VOLUME)
	if c != value:
		value = c
		queue_redraw()


## 손잡이 가운데 x (값 0 = 왼쪽 끝에 손잡이가 딱 들어감)
func knob_x(v: int = value) -> float:
	return KNOB / 2.0 + (size.x - KNOB) * clampi(v, 0, 100) / 100.0


## 가로 위치 → 값
func value_at(x: float) -> int:
	var travel := maxf(1.0, size.x - KNOB)
	return clampi(roundi((x - KNOB / 2.0) / travel * 100.0), 0, AudioSettings.MAX_VOLUME)


func _has_point(p: Vector2) -> bool:
	return Rect2(Vector2(0, -HIT_PAD), size + Vector2(0, HIT_PAD * 2)).has_point(p)


func _gui_input(e: InputEvent) -> void:
	var k := Pointer.press(e)
	if k == Pointer.DOWN:
		dragging = true
		_drag_to(e.position.x)
	elif k == Pointer.UP and dragging:
		dragging = false
		queue_redraw()
		drag_ended.emit(value)
	elif dragging and (e is InputEventScreenDrag or (e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION)):
		_drag_to(e.position.x)
	if Pointer.is_button(e) or (dragging and (e is InputEventMouseMotion or e is InputEventScreenDrag)):
		accept_event()


func _drag_to(x: float) -> void:
	var v := value_at(x)
	queue_redraw()
	if v != value:
		value = v
		value_changed.emit(v)


func _notification(what: int) -> void:
	# 끄는 중에 숨겨지면(창이 닫힘) 손을 뗀 것으로 친다 — 저장이 빠지지 않게
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and dragging:
		dragging = false
		drag_ended.emit(value)


func _draw() -> void:
	var inset := KNOB / 2.0 - TRACK_H / 2.0
	var ty := roundf((size.y - TRACK_H) / 2.0)
	var track_rect := Rect2(inset, ty, size.x - inset * 2, TRACK_H)
	draw_style_box(_track, track_rect)
	var cx := roundf(knob_x())
	if value > 0:
		var fx := inset + TRACK_OL
		var fw := maxf(FILL_H, cx - fx)
		draw_style_box(_fill, Rect2(fx, ty + TRACK_OL, fw, FILL_H))
	# 손잡이: 누르는 중에는 턱만큼 살짝 내려앉는다 (젤리 버튼 눌림처럼)
	var ky := roundf(size.y / 2.0 - KNOB / 2.0) + (4.0 if dragging else 0.0)
	if _knob != null:
		draw_texture_rect(_knob, Rect2(cx - KNOB / 2.0, ky, KNOB, KNOB), false)
	else:
		draw_circle(Vector2(cx, ky + KNOB / 2.0), KNOB / 2.0, UiTheme.ACCENT)
