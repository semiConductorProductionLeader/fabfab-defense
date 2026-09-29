extends GutTest
## 누름·끌기 한 길 (구현사항 17 §5 바뀜 2): 터치는 손가락 번호와 상관없이, 흉내 마우스는 무시, 진짜 마우스는 그대로


func _touch(pressed: bool, index := 0, at := Vector2(10, 10)) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.pressed = pressed
	e.index = index
	e.position = at
	return e


func _mouse(pressed: bool, device := 0, at := Vector2(10, 10)) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.device = device
	e.position = at
	return e


func test_press_kinds() -> void:
	assert_eq(Pointer.press(_touch(true, 3)), Pointer.DOWN, "둘째 이후 손가락도")
	assert_eq(Pointer.press(_touch(false, 3)), Pointer.UP)
	assert_eq(Pointer.press(_mouse(true)), Pointer.DOWN, "PC 마우스")
	assert_eq(Pointer.press(_mouse(true, InputEvent.DEVICE_ID_EMULATION)), Pointer.NONE, "터치를 흉내 낸 마우스는 무시")
	assert_true(Pointer.is_button(_mouse(true, InputEvent.DEVICE_ID_EMULATION)), "삼키기는 한다")


func test_overlay_closes_on_touch_outside() -> void:
	var o := ConfirmOverlay.new()
	add_child_autofree(o)
	o.open()
	o._gui_input(_touch(false, 2, Vector2(5, 5)))
	assert_false(o.visible, "흉내 마우스 없이 터치만으로 바깥 닫기")


func test_emulated_mouse_does_not_double_close() -> void:
	var o := ConfirmOverlay.new()
	add_child_autofree(o)
	o.open()
	o._gui_input(_mouse(false, InputEvent.DEVICE_ID_EMULATION, Vector2(5, 5)))
	assert_true(o.visible, "같은 손가락의 터치가 따로 온다")
