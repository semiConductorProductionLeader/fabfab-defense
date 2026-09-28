extends GutTest
## 구현사항 254 §5: 큰 보스 죽음 판 흔들림 — 끝나면 정확히 처음 자리

var _nodes: Array = []


func after_each() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _node(at: Vector2) -> Node2D:
	var n := Node2D.new()
	n.position = at
	_nodes.append(n)
	return n


func test_shakes_then_restores_exactly() -> void:
	var a := _node(Vector2(3, 7))
	var b := _node(Vector2.ZERO)
	var s := BoardShake.new([a, b])
	s.start(6.0, 0.15)
	var moved := false
	for i in 8:
		s.advance(1.0 / 60.0)
		if a.position != Vector2(3, 7):
			moved = true
		assert_lte((a.position - Vector2(3, 7)).length(), 6.0 * 1.5 + 0.01, "몇 px 안")
		assert_eq(a.position - Vector2(3, 7), b.position, "모두 같이")
	assert_true(moved)
	for i in 10:
		s.advance(1.0 / 60.0)
	assert_false(s.is_shaking())
	assert_eq(a.position, Vector2(3, 7))
	assert_eq(b.position, Vector2.ZERO)


func test_restart_while_shaking_keeps_base() -> void:
	var a := _node(Vector2(10, 20))
	var s := BoardShake.new([a])
	s.start(6.0, 0.15)
	for i in 5:
		s.advance(1.0 / 60.0)
		s.start(8.0, 0.15)  # 흔드는 중 다시
	for i in 30:
		s.advance(1.0 / 60.0)
	assert_eq(a.position, Vector2(10, 20), "밀려 쌓이지 않음")


func test_stop_restores_now() -> void:
	var a := _node(Vector2(1, 1))
	var s := BoardShake.new([a])
	s.start(6.0, 0.15)
	s.advance(0.02)
	s.stop()
	assert_eq(a.position, Vector2(1, 1))
	assert_false(s.is_shaking())


func test_disabled_or_freed_nodes_are_safe() -> void:
	var a := _node(Vector2(5, 5))
	var s := BoardShake.new([a])
	s.enabled = false
	s.start(6.0, 0.15)
	s.advance(0.05)
	assert_eq(a.position, Vector2(5, 5))
	s.enabled = true
	s.start(6.0, 0.15)
	s.advance(0.02)
	a.free()
	s.advance(0.02)
	s.advance(0.5)
	assert_false(s.is_shaking())
