extends GutTest
## 구현사항 45 §4: 조작판 램프 줄·경고 줄무늬


func _lamps() -> PanelLamps:
	var p := PanelLamps.new()
	add_child_autofree(p)
	return p


func test_layout() -> void:
	var p := _lamps()
	# 67 §2: 버튼 줄 아래 얇게
	assert_eq(p.position, Vector2(30, 1852))
	assert_eq(p.size, Vector2(1020, 56))
	assert_eq(p.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(p.lamps.size(), PanelLamps.LAMP_COUNT)
	assert_eq(PanelLamps.LAMP_COUNT, 12)
	# 가운데 정렬 간격 80, 30×30, 세로 가운데
	var first := p.lamps[0]
	var last := p.lamps[11]
	assert_eq(first.size * first.scale, Vector2(30, 30))
	assert_eq(last.position.x - first.position.x, 80.0 * 11)
	assert_almost_eq(first.position.x + (last.position.x + 30.0 - first.position.x) / 2.0, 510.0, 0.01)
	assert_eq(first.position.y, 13.0)
	assert_eq(first.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)


func test_colors_cycle() -> void:
	var p := _lamps()
	assert_eq(PanelLamps.color_of(0), Color("7be07b"))
	assert_eq(PanelLamps.color_of(1), Color("ffcf4a"))
	assert_eq(PanelLamps.color_of(2), Color("ff6b6b"))
	assert_eq(PanelLamps.color_of(3), Color("6bd6ff"))
	assert_eq(PanelLamps.color_of(4), Color("7be07b"))


func test_blink_is_time_only() -> void:
	# 45 §4-2: 걸음 n에서 램프 i 켜짐 = (n + 7i² + i) % 5 != 0
	for n in 10:
		for i in 12:
			assert_eq(PanelLamps.lamp_on(n, i), (n + i * i * 7 + i) % 5 != 0)
	var p := _lamps()
	p.advance(PanelLamps.LAMP_STEP * 3 + 0.01)
	for i in 12:
		assert_eq(p.is_on(i), PanelLamps.lamp_on(3, i), str(i))
		var want := PanelLamps.color_of(i) if p.is_on(i) else PanelLamps.color_of(i).darkened(0.65)
		assert_eq(p.lamps[i].modulate, want, str(i))


func test_some_off_most_on() -> void:
	var p := _lamps()
	var on := 0
	for i in 12:
		on += 1 if p.is_on(i) else 0
	assert_between(on, 7, 11)


func test_lamps_change_over_time() -> void:
	var p := _lamps()
	var before: Array = []
	for i in 12:
		before.append(p.is_on(i))
	p.advance(PanelLamps.LAMP_STEP)
	var after: Array = []
	for i in 12:
		after.append(p.is_on(i))
	assert_ne(before, after)


func test_missing_lamp_texture_keeps_plate_only() -> void:
	var p := PanelLamps.new(null)
	add_child_autofree(p)
	assert_eq(p.lamps.size(), 0)
	p.advance(1.0)
	assert_eq(p.get_child_count(), 1, "바탕 판만")


func test_hazard_strip() -> void:
	var parent := Control.new()
	add_child_autofree(parent)
	var r := FactoryDeco.hazard_strip(parent, Vector2(0, 130), 1080.0)
	assert_not_null(r)
	assert_eq(r.get_parent(), parent)
	assert_eq(r.position, Vector2(0, 130))
	assert_eq(r.size * r.scale, Vector2(1080, 18))
	assert_eq(r.stretch_mode, TextureRect.STRETCH_TILE)
	assert_eq(r.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(r.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_null(FactoryDeco.hazard_strip(parent, Vector2.ZERO, 100.0, null), "텍스처 없으면 없음")
	assert_eq(parent.get_child_count(), 1)


func test_hud_stripe_under_hud() -> void:
	var h := Hud.new()
	add_child_autofree(h)
	assert_not_null(h.stripe)
	assert_eq(h.stripe.position, Vector2(0, 130))
	assert_eq(h.stripe.size * h.stripe.scale, Vector2(1080, 18))
	assert_lt(h.stripe.get_index(), h.status_label.get_index(), "재접속 줄이 위에 그려진다")
