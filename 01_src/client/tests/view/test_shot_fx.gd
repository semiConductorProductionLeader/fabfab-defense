extends GutTest
## 구현사항 234 §2·§3·§5: 공격 구슬·터짐 (ShotFx)

var fx: ShotFx


class Target:
	extends Node2D

	func body_center() -> Vector2:
		return position


func before_each() -> void:
	fx = ShotFx.new()
	add_child_autofree(fx)
	fx.set_process(false)  # 테스트가 advance로 진행 (_ready가 켜므로 넣은 뒤에)


func test_shot_flies_then_bursts_then_frees() -> void:
	assert_true(fx.shoot(Vector2(0, 0), Vector2(300, 0), 2))
	assert_eq(fx.shot_count(), 1)
	var muzzle := fx.bit_count()
	assert_eq(muzzle, 1, "쏠 때 고리 하나")
	fx.advance(ShotFx.FLIGHT_SEC * 0.5)
	assert_eq(fx.shot_count(), 1, "아직 날아가는 중")
	var mid := fx.shot_pos(0)
	assert_almost_eq(mid.x, 150.0, 0.5)
	assert_lt(mid.y, 0.0, "위로 뜨는 호")
	fx.advance(ShotFx.FLIGHT_SEC * 0.5 + 0.001)
	assert_eq(fx.shot_count(), 0, "닿으면 구슬은 사라진다")
	assert_eq(fx.bit_count(), 2 + ShotFx.BITS, "번쩍·고리 + 별·연기 조각")
	fx.advance(ShotFx.BIT_SEC + 0.01)
	assert_eq(fx.bit_count(), 0, "조각도 모두 사라진다")


func test_flight_time_is_fixed() -> void:
	fx.shoot(Vector2.ZERO, Vector2(40, 0), 0)
	fx.shoot(Vector2.ZERO, Vector2(900, 0), 0)
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.shot_count(), 0, "거리와 무관하게 같은 때 닿는다")


func test_follows_moving_target_and_keeps_last_spot() -> void:
	var t := Target.new()
	add_child_autofree(t)
	t.position = Vector2(200, 0)
	fx.shoot(Vector2.ZERO, t.position, 1, t)
	t.position = Vector2(260, 40)
	fx.advance(ShotFx.FLIGHT_SEC * 0.99)
	assert_almost_eq(fx.shot_pos(0).distance_to(Vector2(260, 40)), 0.0, 3.0, "적의 지금 자리로")
	t.free()
	fx.advance(0.0)
	assert_eq(fx.shot_count(), 1, "대상이 없어져도 구슬은 남는다")
	assert_almost_eq(fx.shot_pos(0).distance_to(Vector2(260, 40)), 0.0, 3.0, "마지막으로 본 자리")


func test_mark_crit_only_matching_shot_and_bigger_burst() -> void:
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 7, 3)
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 8, 3)
	assert_false(fx.mark_crit(7, 99), "다른 적")
	assert_true(fx.mark_crit(8, 3))
	assert_false(fx.is_crit(0))
	assert_true(fx.is_crit(1))
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	# 쏠 때 고리는 이미 사라짐. 보통 (2 + BITS) + 치명타 (3 + CRIT_BITS)
	assert_eq(fx.bit_count(), 2 + ShotFx.BITS + 3 + ShotFx.CRIT_BITS)
	assert_gt(ShotFx.CRIT_BITS, ShotFx.BITS)


func test_shot_budget() -> void:
	for i in ShotFx.MAX_SHOTS:
		assert_true(fx.shoot(Vector2.ZERO, Vector2(100, 0), 0))
	assert_false(fx.shoot(Vector2.ZERO, Vector2(100, 0), 0), "넘으면 만들지 않는다")
	assert_eq(fx.shot_count(), ShotFx.MAX_SHOTS)
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_lte(fx.bit_count(), ShotFx.MAX_BITS, "조각도 제한 안")
	fx.advance(1.0)
	assert_eq(fx.shot_count(), 0)
	assert_eq(fx.bit_count(), 0)


func test_disabled_and_clear() -> void:
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0)
	fx.enabled = false
	assert_false(fx.shoot(Vector2.ZERO, Vector2(100, 0), 0))
	fx.clear()
	assert_eq(fx.shot_count(), 0)
	assert_eq(fx.bit_count(), 0)


func test_atlas_orb_has_white_core_and_dark_outline() -> void:
	var img := ShotFx.make_atlas_image()
	assert_eq(img.get_width(), ShotFx.COLS * ShotFx.CELL)
	assert_eq(img.get_height(), ShotFx.ROWS * ShotFx.CELL)
	var o := (ShotFx.CELL - 9) / 2
	for g in 5:
		var y0 := g * ShotFx.CELL + o
		var x0 := ShotFx.Cell.ORB * ShotFx.CELL + o
		assert_eq(img.get_pixel(x0 + 4, y0 + 4), Color.WHITE, "흰 속")
		assert_eq(img.get_pixel(x0 + 0, y0 + 4), ShotFx.OUTLINE, "먹색 외곽선")
		var rim := img.get_pixel(x0 + 1, y0 + 4)
		assert_almost_eq(rim.h, ViewPalette.grade_color(g).h, 0.02, "테두리 = 등급 색 (%d)" % g)
		assert_eq(img.get_pixel(x0, y0).a, 0.0, "모서리 투명")
