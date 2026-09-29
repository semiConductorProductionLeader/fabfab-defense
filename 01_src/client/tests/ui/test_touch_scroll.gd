extends GutTest
## 터치 스크롤 (구현사항 17 §5): 안의 카드·버튼이 끌기를 막지 않게 STOP → PASS (IGNORE는 그대로),
## 끌기는 터치를 직접 받는다 (흉내 마우스가 멈춰도 — 둘째 손가락 번호로도 끌린다)


func _scroll() -> TouchScroll:
	var s := TouchScroll.new()
	add_child_autofree(s)
	return s


func test_existing_children_pass_drag() -> void:
	var s := TouchScroll.new()
	var box := VBoxContainer.new()
	var card := Panel.new()
	var btn := Button.new()
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(btn)
	card.add_child(icon)
	box.add_child(card)
	s.add_child(box)
	add_child_autofree(s)
	await wait_process_frames(1)
	assert_eq(card.mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_eq(btn.mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_eq(icon.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_children_added_later_pass_drag() -> void:
	var s := _scroll()
	var box := VBoxContainer.new()
	s.add_child(box)
	await wait_process_frames(1)
	var btn := Button.new()
	box.add_child(btn)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP  # 붙인 뒤에 STOP으로 정해도
	await wait_process_frames(1)
	assert_eq(btn.mouse_filter, Control.MOUSE_FILTER_PASS)


func test_outside_nodes_untouched() -> void:
	_scroll()
	var other := Button.new()
	add_child_autofree(other)
	await wait_process_frames(1)
	assert_eq(other.mouse_filter, Control.MOUSE_FILTER_STOP)


func test_ui_uses_touch_scroll_everywhere() -> void:
	# 맨 ScrollContainer는 폰에서 카드 위를 끌어도 안 움직인다
	var bad: Array[String] = []
	_scan("res://src", bad)
	assert_eq(bad, [] as Array[String])


func _scan(dir: String, bad: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and f != "TouchScroll.gd" and FileAccess.get_file_as_string(dir + "/" + f).contains("ScrollContainer.new()"):
			bad.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_scan(dir + "/" + d, bad)


## 1000 높이 창에 4000 높이 목록, 안에 버튼 하나
func _long_list() -> Array:
	var s := _scroll()
	s.size = Vector2(500, 1000)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var content := Control.new()
	content.custom_minimum_size = Vector2(500, 4000)
	s.add_child(content)
	var btn := Button.new()
	btn.size = Vector2(400, 200)
	content.add_child(btn)
	await wait_process_frames(2)
	return [s, btn]


func _touch(s: TouchScroll, index: int, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	s._gui_input(e)


func _drag(s: TouchScroll, index: int, dy: float, vy := 0.0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.relative = Vector2(0, dy)
	e.velocity = Vector2(0, vy)
	s._gui_input(e)


func test_touch_drag_scrolls_any_finger() -> void:
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	for index in [0, 3]:  # 3 = 흉내 마우스가 없는 손가락
		s.scroll_vertical = 0
		_touch(s, index, true)
		_drag(s, index, -20)  # 판정 거리 넘김 — 이 끌기부터 따라간다
		_drag(s, index, -100)
		_drag(s, index, -50)
		assert_eq(s.scroll_vertical, 170, "손가락 %d" % index)
		_touch(s, index, false)


func test_small_drag_keeps_tap() -> void:
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	watch_signals(s)
	_touch(s, 0, true)
	_drag(s, 0, -6)
	_touch(s, 0, false)
	assert_eq(s.scroll_vertical, 0)
	assert_signal_not_emitted(s, "scroll_started")


func test_scroll_begin_cancels_button_press() -> void:
	# 창을 거쳐 실제 길로: 터치 → 버튼 (PASS) → 목록. 헤드리스 루트 창은 64×64라 키우고,
	# GUT 출력 창보다 위 층에 둔다
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1080, 1920)
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	var btn: Button = r[1]
	var layer := CanvasLayer.new()
	layer.layer = 200  # GUT 층은 128
	add_child_autofree(layer)
	s.reparent(layer)
	s.position = Vector2(300, 300)
	await wait_process_frames(2)
	var hits := [0]
	btn.pressed.connect(func() -> void: hits[0] += 1)
	var at := btn.get_global_rect().get_center()
	_push_touch(at, true)
	_push_touch(at, false)
	assert_eq(hits[0], 1, "끌지 않으면 누름")
	_push_touch(at, true)
	for i in 3:
		var d := InputEventScreenDrag.new()
		at += Vector2(0, -30)
		d.position = at
		d.relative = Vector2(0, -30)
		get_viewport().push_input(d)
	_push_touch(at, false)
	get_tree().root.size = old
	assert_eq(hits[0], 1, "끌었으면 누름이 아니다")
	assert_eq(s.scroll_vertical, 90)


func _push_touch(at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = pressed
	get_viewport().push_input(e)


func test_other_finger_ignored_while_dragging() -> void:
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	_touch(s, 0, true)
	_drag(s, 0, -20)
	_drag(s, 0, -100)
	_drag(s, 1, -300)  # 누르지 않은 손가락의 끌기
	assert_eq(s.scroll_vertical, 120)


func test_new_touch_takes_over_after_lost_release() -> void:
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	_touch(s, 0, true)
	_drag(s, 0, -20)
	_drag(s, 0, -100)
	# 0번 뗌이 빠졌다 — 다음 손가락이 이어받는다
	_touch(s, 1, true)
	_drag(s, 1, -20)
	_drag(s, 1, -50)
	assert_eq(s.scroll_vertical, 190)


func test_fling_glides_then_stops_at_end() -> void:
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	watch_signals(s)
	_touch(s, 0, true)
	_drag(s, 0, -20)
	_drag(s, 0, -100, -6000)
	_touch(s, 0, false)
	await wait_seconds(0.3)
	assert_gt(s.scroll_vertical, 100, "놓은 뒤에도 미끄러진다")
	await wait_seconds(1.5)
	assert_eq(s.scroll_vertical, 3000, "끝에서 멈춘다")
	assert_signal_emitted(s, "scroll_ended")
	# 다시 누르면 선 채로
	_touch(s, 0, true)
	assert_false(s.is_processing())


func test_touch_stops_glide() -> void:
	var r: Array = await _long_list()
	var s: TouchScroll = r[0]
	_touch(s, 0, true)
	_drag(s, 0, -20)
	_drag(s, 0, -100, -2000)
	_touch(s, 0, false)
	await wait_process_frames(3)
	_touch(s, 1, true)
	var at := s.scroll_vertical
	await wait_seconds(0.2)
	assert_eq(s.scroll_vertical, at)
