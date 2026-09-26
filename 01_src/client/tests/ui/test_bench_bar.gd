extends GutTest
## 구현사항 151 §5: 보관함 막대 — 웨이퍼 이송 로봇으로 칸이 늘면 폭 1080 안에, 칸이 적은 플레이어면 남는 칸을 숨긴다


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


func test_seven_slots_fit_width() -> void:
	var b := _bar(7)
	var prev_end := 0.0
	for i in 7:
		var r := b.slot_rect(i)
		assert_gte(r.position.x, 16.0, "왼쪽 여백 %d" % i)
		assert_lte(r.end.x, 1080.0 - 16.0, "오른쪽 여백 %d" % i)
		assert_gt(r.position.x, prev_end, "겹치지 않음 %d" % i)
		assert_eq(r.size.x, r.size.y)
		assert_gte(r.size.x, 120.0, "누를 만한 크기")
		prev_end = r.end.x


func test_rebuild_replaces_slots() -> void:
	var b := _bar(5)
	b.build(7)
	assert_eq(b.slot_count(), 7)
	b.build(5)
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
	assert_eq(b.slot_at(b.slot_center(6)), 6)
	remove_child(b)
