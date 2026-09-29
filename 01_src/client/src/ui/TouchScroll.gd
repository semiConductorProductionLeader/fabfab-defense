class_name TouchScroll
extends ScrollContainer
## 터치로 끄는 스크롤 (구현사항 17 §5). ScrollContainer는 끌기 입력이 자기까지 올라와야 움직이는데,
## 카드(Panel)·버튼의 기본 MOUSE_FILTER_STOP이 입력을 막아 폰에서 카드 위를 끌면 안 움직인다 (PC 휠은 따로 통과).
## 안의 STOP을 모두 PASS로 바꾼다. 버튼은 스크롤이 시작되면(NOTIFICATION_SCROLL_BEGIN) 누름을 취소하므로 탭은 그대로 된다.
##
## 끌기는 터치(ScreenTouch·ScreenDrag)를 직접 받아 움직인다. 엔진 ScrollContainer는 흉내 마우스만 보는데,
## 엔진은 첫 손가락 하나만 마우스로 흉내 내서 손가락을 빠르게 연달아 대거나 떼는 신호가 한 번 빠지면
## 흉내가 멈춰 스크롤만 죽는다 (버튼은 4.7부터 터치를 직접 받아 탭은 계속 된다). 흉내 마우스 끌기는 막아 두 번 움직이지 않게 한다.

## 이만큼 끌어야 스크롤로 본다 (가상 px). 손 떨림에 탭이 취소되지 않게
const DEADZONE := 10.0
## 놓은 뒤 미끄러짐이 줄어드는 빠르기 (px/s², 엔진 ScrollContainer와 같은 값)
const DECEL := 1000.0
## 멈춘 채 이만큼 있다 놓으면 미끄러지지 않는다 (초)
const FLING_IDLE := 0.1

## 끄는 손가락 번호 (-1 = 없음)
var _touch := -1
var _from := Vector2.ZERO
var _accum := Vector2.ZERO
var _dragging := false
var _gliding := false
var _pos := Vector2.ZERO
var _speed := Vector2.ZERO
var _idle := 0.0


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)
	_pass_all.call_deferred(self)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	_touch = -1
	_stop()


func _on_node_added(n: Node) -> void:
	# 붙인 다음 같은 프레임에 mouse_filter를 정하는 코드도 있어 한 박자 늦게 본다
	if n is Control and is_ancestor_of(n):
		_pass_all.call_deferred(n)


func _pass_all(n: Node) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n != self and n is Control and n.mouse_filter == Control.MOUSE_FILTER_STOP:
		n.mouse_filter = Control.MOUSE_FILTER_PASS
	for c in n.get_children():
		_pass_all(c)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_on_touch(e)
	elif e is InputEventScreenDrag:
		_on_drag(e)
	elif e is InputEventMouseMotion and e.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()  # 같은 끌기를 엔진 쪽이 또 움직이지 않게


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		# 새 손가락이 이어받는다 (앞 손가락의 뗌이 빠졌어도 다시 끌 수 있게). 미끄러지던 것은 멈춘다
		_stop()
		_touch = e.index
		_from = Vector2(scroll_horizontal, scroll_vertical)
		_accum = Vector2.ZERO
		_speed = Vector2.ZERO
		_idle = 0.0
		return
	if e.index != _touch:
		return
	_touch = -1
	if not _dragging:
		return
	_dragging = false
	if not e.canceled and _idle < FLING_IDLE and _speed != Vector2.ZERO:
		_gliding = true
		_pos = Vector2(scroll_horizontal, scroll_vertical)
		set_process(true)
	else:
		_end()


func _on_drag(e: InputEventScreenDrag) -> void:
	if e.index != _touch:
		return
	var axes := _axes()
	_accum -= e.relative * axes
	if not _dragging:
		if absf(_accum.x) <= DEADZONE and absf(_accum.y) <= DEADZONE:
			return
		_dragging = true
		_accum = -e.relative * axes  # 판정 거리만큼 튀지 않게 여기서부터 따라간다
		propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		scroll_started.emit()
		set_process(true)
	scroll_horizontal = roundi(_from.x + _accum.x)
	scroll_vertical = roundi(_from.y + _accum.y)
	_speed = -e.velocity * axes
	_idle = 0.0
	accept_event()


func _process(delta: float) -> void:
	if _dragging:
		_idle += delta
		return
	if not _gliding:
		set_process(false)
		return
	_pos += _speed * delta
	var most := Vector2(maxf(0.0, get_h_scroll_bar().max_value - get_h_scroll_bar().page),
			maxf(0.0, get_v_scroll_bar().max_value - get_v_scroll_bar().page))
	var hit_x := _pos.x <= 0.0 or _pos.x >= most.x
	var hit_y := _pos.y <= 0.0 or _pos.y >= most.y
	_pos = _pos.clamp(Vector2.ZERO, most)
	scroll_horizontal = roundi(_pos.x)
	scroll_vertical = roundi(_pos.y)
	_speed = Vector2(0.0 if hit_x else _slow(_speed.x, delta), 0.0 if hit_y else _slow(_speed.y, delta))
	if _speed == Vector2.ZERO:
		_gliding = false
		_end()


## 이 축으로 끌 수 있으면 1
func _axes() -> Vector2:
	return Vector2(0.0 if horizontal_scroll_mode == SCROLL_MODE_DISABLED else 1.0,
			0.0 if vertical_scroll_mode == SCROLL_MODE_DISABLED else 1.0)


static func _slow(v: float, delta: float) -> float:
	return signf(v) * maxf(0.0, absf(v) - DECEL * delta)


## 끌기·미끄러짐을 끊는다 (끝 알림은 끌고 있었을 때만)
func _stop() -> void:
	var was := _dragging or _gliding
	_dragging = false
	_gliding = false
	_speed = Vector2.ZERO
	set_process(false)
	if was:
		_end()


func _end() -> void:
	propagate_notification(NOTIFICATION_SCROLL_END)
	scroll_ended.emit()
