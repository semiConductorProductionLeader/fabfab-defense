extends GutTest
## 오버레이 어둡게 덮기: 판 화면이 안전 영역 안에 놓이거나 줄어도 창 전체를 덮는다


func _open_in(pos: Vector2, s: float) -> Overlay:
	var root := Control.new()
	root.position = pos
	root.scale = Vector2(s, s)
	root.size = Overlay.SCREEN
	add_child_autofree(root)
	var o := Overlay.new()
	o.build_panel(Vector2(60, 560), Vector2(960, 560), "")
	root.add_child(o)
	o.open()
	return o


func _dim_covers_viewport(o: Overlay) -> void:
	var d: ColorRect = o._dim
	var g := d.get_global_transform_with_canvas()
	var r := Rect2(g * Vector2.ZERO, Vector2.ZERO).expand(g * d.size)
	var vr := o.get_viewport_rect()
	assert_true(r.grow(0.5).encloses(vr), "딤 %s ⊇ 창 %s" % [r, vr])


## 노치 아래로 내려 놓인 판 화면 (위 안전 영역 띠)
func test_covers_top_inset() -> void:
	var o := _open_in(Vector2(0, 140), 1.0)
	assert_lt(o._dim.position.y, 0.0, "위 띠까지")
	_dim_covers_viewport(o)


## 짧은 화면에서 줄어든 판 화면 (양옆 띠)
func test_covers_scaled_sides() -> void:
	var o := _open_in(Vector2(100, 20), 0.8)
	_dim_covers_viewport(o)


## 판 밖을 누르면 닫히는 자리(자기 사각형)는 그대로
func test_keeps_own_rect() -> void:
	var o := _open_in(Vector2(0, 140), 1.0)
	assert_eq(o.size, Overlay.SCREEN)
	assert_true(Rect2(o._dim.position, o._dim.size).encloses(Rect2(Vector2.ZERO, o.size)))
