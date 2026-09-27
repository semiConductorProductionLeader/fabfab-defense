extends GutTest
## 터치 스크롤 (구현사항 17 §5): 안의 카드·버튼이 끌기를 막지 않게 STOP → PASS (IGNORE는 그대로)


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
