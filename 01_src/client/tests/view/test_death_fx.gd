extends GutTest
## 구현사항 254: 적 죽음 연출 (로봇 분해형) — 순서·수명·제한·몰림·큰 보스 흔들림·clear

var fx: DeathFx
var _id := 0


func before_each() -> void:
	fx = DeathFx.new()
	fx.set_process(false)
	add_child_autofree(fx)


func after_each() -> void:
	EnemyArt.clear_overrides()


func _view(def_id: String, boss := false, size := 48) -> EnemyView:
	var img := Image.create(size * 4, size * 4, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(size / 4, size / 4, size / 2, size / 2), Color.RED)
	EnemyArt.set_override(def_id, ImageTexture.create_from_image(img))
	var d := EnemyDef.new()
	d.id = def_id
	d.is_boss = boss
	var e := EnemyState.new()
	_id += 1
	e.id = _id
	e.def = d
	e.hp = 100
	e.max_hp = 100
	var v := EnemyView.new()
	v.setup(e)
	v.set_process(false)
	v.position = Vector2(200, 400)
	add_child_autofree(v)
	return v


func _run(sec: float) -> void:
	var t := 0.0
	while t < sec - 0.0001:
		fx.advance(1.0 / 60.0)
		t += 1.0 / 60.0


func test_lifecycle_counts_back_to_zero() -> void:
	var v := _view("basic")
	var pop := fx.kill(v, "basic")
	assert_almost_eq(pop, EnemyView.HIT_DELAY + DeathFx.PUFF_SEC, 0.001)
	assert_eq(fx.dying_count(), 1)
	assert_true(v.dying)
	_run(EnemyView.HIT_DELAY - 0.02)
	assert_eq(fx.bit_count(), 0, "탄이 닿기 전에는 터지지 않음")
	assert_false(v.is_queued_for_deletion(), "핑 전에는 그림이 남는다")
	_run(0.12)
	assert_eq(fx.dying_count(), 0)
	assert_true(v.is_queued_for_deletion(), "핑 때 노드를 지운다")
	assert_between(fx.part_count(), 5, 7)
	assert_gt(fx.bit_count(), fx.part_count(), "번쩍·연기·반짝이도")
	_run(0.8)
	assert_eq(fx.bit_count(), 0, "0.6초 안에 모두 사라짐")


func test_puff_whitens_and_keeps_feet() -> void:
	var v := _view("basic")
	var foot := v.sprite.position.y + v._foot_off * v.sprite.scale.y / v.px_scale
	fx.kill(v, "basic")
	_run(EnemyView.HIT_DELAY + DeathFx.PUFF_SEC * 0.75)
	assert_gt(v.death_k, 0.5)
	assert_gt(v.sprite.modulate.r, 1.0, "흰 섞기")
	assert_gt(v.sprite.scale.y, v.px_scale, "부풂")
	var foot2 := v.sprite.position.y + v._foot_off * v.sprite.scale.y / v.px_scale
	assert_almost_eq(foot2, foot, 0.01, "발밑 고정")
	v.queue_redraw()


func test_pop_waits_for_later_arrival() -> void:
	var v := _view("basic")
	var pop := fx.kill(v, "basic", 0.3)
	assert_almost_eq(pop, 0.3 + DeathFx.PUFF_SEC, 0.001)
	_run(0.25)
	assert_eq(fx.dying_count(), 1, "튐이 닿는 때까지")
	_run(0.2)
	assert_eq(fx.dying_count(), 0)


func test_budgets() -> void:
	var views := []
	for i in DeathFx.MAX_DYING + 5:
		views.append(_view("basic"))
	var immediate := 0
	for v: EnemyView in views:
		if fx.kill(v, "basic") == 0.0:
			immediate += 1
	assert_eq(fx.dying_count(), DeathFx.MAX_DYING)
	assert_eq(immediate, 5, "넘친 적은 바로 지움")
	for i in 5:
		assert_true((views[views.size() - 1 - i] as EnemyView).is_queued_for_deletion())
	for i in 60:
		fx.advance(1.0 / 60.0)
		assert_lte(fx.bit_count(), DeathFx.MAX_BITS)
	_run(1.0)
	assert_eq(fx.bit_count(), 0)
	assert_eq(fx.dying_count(), 0)


func test_crowded_deaths_scale_down() -> void:
	for i in 12:
		fx.kill(_view("basic"), "basic")
	_run(0.3)
	assert_lte(fx.last_parts, 3, "몰려 죽으면 한 마리 부품이 줄어든다")
	_run(1.0)
	fx.kill(_view("basic"), "basic")
	_run(0.3)
	assert_between(fx.last_parts, 5, 7, "한 마리씩이면 온전하게")


func test_big_boss_has_more_parts_and_shakes() -> void:
	var board := Node2D.new()
	add_child_autofree(board)
	fx.shake.set_nodes([board])
	var v := _view("boss_commander", true, 64)
	assert_true(DeathFx.is_big(v))
	fx.kill(v, "boss_commander")
	_run(0.23)
	assert_between(fx.part_count(), 12, 16)
	assert_true(fx.shake.is_shaking())
	_run(0.3)
	assert_false(fx.shake.is_shaking())
	assert_eq(board.position, Vector2.ZERO, "흔들림 뒤 정확히 제자리")


func test_normal_and_mini_do_not_shake() -> void:
	var board := Node2D.new()
	add_child_autofree(board)
	fx.shake.set_nodes([board])
	var mini := _view("boss_mini", true, 48)
	assert_false(DeathFx.is_big(mini), "미니 분열체는 보통 크기")
	fx.kill(mini, "boss_mini")
	fx.kill(_view("basic"), "basic")
	_run(0.25)
	assert_false(fx.shake.is_shaking())


func test_shake_switch_off() -> void:
	var board := Node2D.new()
	add_child_autofree(board)
	fx.shake.set_nodes([board])
	fx.shake_enabled = false
	fx.kill(_view("boss_hacker", true, 64), "boss_hacker")
	_run(0.25)
	assert_false(fx.shake.is_shaking())


func test_clear_removes_everything() -> void:
	var board := Node2D.new()
	add_child_autofree(board)
	fx.shake.set_nodes([board])
	var a := _view("basic")
	fx.kill(_view("boss_overlord", true, 80), "boss_overlord")
	_run(0.24)
	fx.kill(a, "basic")
	assert_true(fx.shake.is_shaking())
	fx.clear()
	assert_eq(fx.dying_count(), 0)
	assert_eq(fx.bit_count(), 0)
	assert_true(a.is_queued_for_deletion())
	assert_eq(board.position, Vector2.ZERO)


func test_disabled_frees_now_without_bits() -> void:
	fx.enabled = false
	var v := _view("basic")
	assert_eq(fx.kill(v, "basic"), 0.0)
	assert_true(v.is_queued_for_deletion())
	assert_eq(fx.bit_count(), 0)


func test_unknown_enemy_uses_fallback() -> void:
	fx.kill(_view("no_such"), "no_such")
	_run(0.25)
	assert_eq(fx.part_count(), 5)
