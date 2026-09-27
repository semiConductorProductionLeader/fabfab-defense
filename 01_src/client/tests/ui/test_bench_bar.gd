extends GutTest
## 구현사항 151 §5, 226 §3: 보관함 막대 — 웨이퍼 이송 로봇으로 칸이 늘면 칸 크기 그대로 가로 스크롤, 칸이 적은 플레이어면 남는 칸을 숨긴다


func _bar(n: int) -> BenchBar:
	var b: BenchBar = autofree(BenchBar.new())
	b.build(n)
	return b


func _player(n: int) -> PlayerState:
	var p := PlayerState.new()
	p.bench.resize(n)
	return p


func test_five_slots_keep_layout() -> void:
	var b := _bar(5)
	assert_eq(b.slot_rect(0), Rect2(Vector2(55, 1375), Vector2(170, 170)))
	assert_eq(b.slot_rect(4).position.x, 55.0 + 4 * 200.0)


## 226 §3: 5칸을 넘어도 칸 크기 그대로, 막대 폭 밖은 가로 스크롤
func test_ten_slots_scroll_sideways() -> void:
	var b := _bar(10)
	for i in 10:
		assert_eq(b.slot_rect(i).size, Vector2(170, 170), "칸 크기 %d" % i)
		assert_eq(b.slot_rect(i).position.x, 55.0 + i * 200.0)
	assert_true(b.clip_contents, "막대 밖은 잘라 그림")
	assert_eq(b.max_scroll(), 55.0 * 2 + 10 * 170 + 9 * 30 - 1080.0)
	assert_eq(b.slot_at(b.slot_center(9)), -1, "막대 밖")
	assert_eq(b.slot_at(Vector2(1070, b.slot_center(5).y)), 5, "오른쪽 끝에 앞머리가 보이는 칸")
	b.scroll_to(99999.0)
	assert_eq(b.scroll_x, b.max_scroll(), "끝에서 멈춤")
	assert_eq(b.slot_at(b.slot_center(9)), 9)
	assert_lte(b.slot_rect(9).end.x, 1080.0 - 55.0 + 0.01, "끝 칸 뒤 여백")
	assert_eq(b.slot_at(b.slot_center(0)), -1, "왼쪽으로 밀려 남")
	b.scroll_by(-100000.0)
	assert_eq(b.scroll_x, 0.0)


func test_scroll_track_only_when_scrollable() -> void:
	assert_false(_bar(5).can_scroll(), "5칸은 스크롤 없음")
	assert_false(_bar(5)._track.visible)
	var b := _bar(10)
	assert_true(b._track.visible)
	b.scroll_to(b.max_scroll())
	assert_almost_eq(b._thumb.position.x + b._thumb.size.x, b._track.size.x, 0.5, "끝이면 막대도 끝")


## 숨긴 칸(보관함이 작은 플레이어)은 스크롤 범위에서 뺀다
func test_hidden_slots_shrink_scroll() -> void:
	var b := _bar(10)
	add_child(b)
	var vd := ViewData.new(DataFiles.load_raw())
	b.scroll_to(99999.0)
	b.refresh(_player(5), vd)
	assert_false(b.can_scroll())
	assert_eq(b.scroll_x, 0.0, "범위 안으로 자름")
	b.refresh(_player(7), vd)
	assert_eq(b.max_scroll(), 55.0 * 2 + 7 * 170 + 6 * 30 - 1080.0)
	remove_child(b)


func test_rebuild_replaces_slots() -> void:
	var b := _bar(5)
	b.build(10)
	b.scroll_to(300.0)
	assert_eq(b.slot_count(), 10)
	b.build(5)
	assert_eq(b.scroll_x, 0.0, "새로 만들면 스크롤 0")
	assert_eq(b.slot_count(), 5)
	assert_eq(b.slot_rect(0).size, Vector2(170, 170))


func test_hides_slots_beyond_player_bench() -> void:
	var b := _bar(7)
	add_child(b)
	var vd := ViewData.new(DataFiles.load_raw())
	b.refresh(_player(5), vd)
	assert_true(b.slot_visible(4))
	assert_false(b.slot_visible(5))
	assert_false(b.slot_visible(6))
	assert_eq(b.slot_at(b.slot_center(6)), -1, "숨긴 칸은 누를 수 없다")
	b.refresh(_player(7), vd)
	assert_true(b.slot_visible(6))
	b.scroll_to(b.max_scroll())  # 226 §3: 막대 밖 칸은 밀어서 본다
	assert_eq(b.slot_at(b.slot_center(6)), 6)
	remove_child(b)


## 203 §6 (10h, 191 §3-2를 바꿈): 빈 칸은 짙은 강철 트레이 + IC 소켓, 번호 없음. 유닛 칸은 소켓 숨김·등급 막대
func test_empty_slot_is_socket_tray() -> void:
	for n in [5, 7]:
		var b := _bar(n)
		add_child(b)
		var vd := ViewData.new(DataFiles.load_raw())
		var p := _player(n)
		b.refresh(p, vd)
		for i in n:
			var s: Control = b.socket(i)
			assert_true(s is BenchSocket, "소켓 %d/%d" % [i, n])
			assert_true(s.visible, "소켓 %d/%d" % [i, n])
			assert_eq(s.mouse_filter, Control.MOUSE_FILTER_IGNORE)
			assert_true(b.slot_rect(i).encloses(Rect2(s.global_position, s.size)), "소켓이 칸 안 %d/%d" % [i, n])
			assert_eq(b.slot_color(i), BenchBar.TRAY, "트레이 색 %d/%d" % [i, n])
			assert_false(b.grade_bar(i).visible)
		for c in b.get_children():
			assert_false(c is Label, "칸 번호 없음 (203 §6)")
		var u := UnitState.new()
		u.def = TestSim.defs().unit_by_id["silicon"]
		p.bench[0] = u
		b.refresh(p, vd)
		assert_false(b.socket(0).visible, "유닛 칸은 소켓 숨김")
		assert_true(b.grade_bar(0).visible)
		assert_eq(b.slot_color(0), ViewPalette.grade_color(u.def.grade).darkened(0.5))
		assert_true(b.socket(1).visible)
		p.bench[0] = null
		b.refresh(p, vd)
		assert_true(b.socket(0).visible, "비우면 되돌림")
		assert_eq(b.slot_color(0), BenchBar.TRAY)
		remove_child(b)


## 소켓 무늬: 가운데 칩 자리 + 네 변 핀 셋씩 + 네 모서리 나사 (칸이 작으면 같이 줄어듦)
func test_socket_pattern() -> void:
	var s := BenchSocket.new()
	s.size = Vector2(134, 110)
	add_child_autofree(s)
	var chip := s.chip_rect()
	assert_almost_eq(chip.get_center().x, 67.0, 0.01)
	assert_almost_eq(chip.get_center().y, 55.0, 0.01)
	assert_almost_eq(chip.size.x, 110 * BenchSocket.CHIP_RATIO, 0.5)
	assert_eq(s.pin_rects().size(), 12, "네 변 셋씩")
	for r in s.pin_rects():
		assert_true(Rect2(Vector2.ZERO, s.size).encloses(r), "핀이 홈 안")
		assert_false(r.intersects(chip.grow(-1)), "핀은 칩 자리 밖")
	assert_eq(s.screw_points().size(), 4)
