extends GutTest
## 구현사항 31 §3-2: 적 스프라이트 그리기, 방향, 번쩍임, 기절 정지, 시트 없으면 원

var _nodes: Array = []


func after_each() -> void:
	EnemyArt.clear_overrides()
	for n in _nodes:
		n.free()
	_nodes.clear()


func _enemy(def_id: String, boss := false) -> EnemyState:
	var d := EnemyDef.new()
	d.id = def_id
	d.is_boss = boss
	var e := EnemyState.new()
	e.id = 1
	e.def = d
	e.hp = 100
	e.max_hp = 100
	return e


func _fake_sheet(id: String, size := 48, frames := 4) -> void:
	var img := Image.create(size * frames, size * 4, false, Image.FORMAT_RGBA8)
	EnemyArt.set_override(id, ImageTexture.create_from_image(img))


func _view(e: EnemyState) -> EnemyView:
	var v := EnemyView.new()
	v.setup(e)
	_nodes.append(v)
	return v


func test_sheet_makes_sprite() -> void:
	_fake_sheet("fake")
	var v := _view(_enemy("fake"))
	assert_not_null(v.sprite)
	assert_eq(v.sprite.hframes, 4)
	assert_eq(v.sprite.vframes, 4)
	assert_almost_eq(v.sprite.scale.x, EnemyArt.PIXEL_SCALE, 0.001)


func test_missing_sheet_draws_circle() -> void:
	var v := _view(_enemy("no_such_enemy"))
	assert_null(v.sprite)


func test_move_to_sets_direction_row() -> void:
	_fake_sheet("fake")
	var v := _view(_enemy("fake"))
	v.move_to(Vector2(100, 100))
	assert_eq(v.dir, EnemyArt.Dir.SOUTH)
	v.move_to(Vector2(100, 80))
	assert_eq(v.dir, EnemyArt.Dir.NORTH)
	assert_eq(v.position, Vector2(100, 80))
	v.advance(0.0)
	assert_eq(v.sprite.frame / v.sprite.hframes, EnemyArt.Dir.NORTH)


func test_walk_animates_and_stun_freezes() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	var v := _view(e)
	v.advance(0.0)
	var f0 := v.sprite.frame
	v.advance(1.0 / EnemyView.WALK_FPS + 0.001)
	assert_ne(v.sprite.frame, f0)
	e.stun_ticks = 5
	v.update_from(e)
	var f1 := v.sprite.frame
	v.advance(0.5)
	assert_eq(v.sprite.frame, f1)


## 기절이 보이게 (PSU 과전압 마비): 머리 위 도는 별 (스프라이트 위에 그림) + 노란 색조, 풀리면 사라짐
func test_stun_shows_orbiting_stars_and_tint() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	var v := _view(e)
	v.advance(0.0)
	assert_false(v.stun_fx.visible, "기절 전엔 없음")
	assert_eq(v.sprite.modulate, Color.WHITE)
	e.stun_ticks = 5
	v.update_from(e)
	v.advance(0.0)
	assert_true(v.stun_fx.visible)
	assert_gt(v.stun_fx.get_index(), v.sprite.get_index(), "스프라이트 위에 그린다")
	assert_lt(v.stun_fx.position.y, v.sprite.position.y, "머리 위")
	assert_gte(StunStars.STAR_R, 12.0, "작은 점이 아니라 별")
	assert_ne(v.sprite.modulate, Color.WHITE, "노란 색조")
	var a0: float = v.stun_fx.angle
	v.advance(0.1)
	assert_ne(v.stun_fx.angle, a0, "별이 돈다")
	e.stun_ticks = 0
	v.update_from(e)
	v.advance(0.0)
	assert_false(v.stun_fx.visible)
	assert_eq(v.sprite.modulate, Color.WHITE)


func test_stun_stars_without_sheet() -> void:
	var e := _enemy("no_sheet_enemy")
	var v := _view(e)
	e.stun_ticks = 5
	v.update_from(e)
	v.advance(0.0)
	assert_true(v.stun_fx.visible, "원으로 그리는 적도")


## 234 §4: HP가 줄면 구슬 비행 시간만큼 뒤에 번쩍임 + 찌그러짐
func test_hp_drop_flashes_after_hit_delay() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	var v := _view(e)
	assert_eq(v.flash_left, 0.0)
	e.hp = 90
	v.update_from(e)
	assert_eq(v.flash_left, 0.0, "구슬이 닿기 전에는 아직")
	v.advance(EnemyView.HIT_DELAY * 0.5)
	assert_eq(v.flash_left, 0.0)
	v.advance(EnemyView.HIT_DELAY * 0.5 + 0.001)
	assert_gt(v.flash_left, 0.0, "닿는 때 번쩍")
	assert_ne(v.squash_k(), 0.0, "찌그러짐")
	v.advance(EnemyView.FLASH_SEC + 0.01)
	assert_eq(v.flash_left, 0.0)
	assert_eq(EnemyView.HIT_DELAY, ShotFx.FLIGHT_SEC)


## 234 §4: 번쩍임은 흰 실루엣(1을 넘는 modulate), 끝나면 상태 색조로 돌아온다 (modulate를 영구히 바꾸지 않음)
func test_flash_restores_status_tint() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	e.slow_ticks = 50
	var v := _view(e)
	v.advance(0.0)
	var slow_tint := v.sprite.modulate
	assert_ne(slow_tint, Color.WHITE)
	v.hit_react()
	v.advance(0.0)
	assert_gt(v.sprite.modulate.r, 1.0, "흰 번쩍임")
	v.advance(EnemyView.FLASH_SEC + 0.01)
	assert_eq(v.sprite.modulate, slow_tint, "감속 색조로 돌아온다")
	e.slow_ticks = 0
	v.update_from(e)
	v.advance(EnemyView.SQUASH_SEC)
	assert_eq(v.sprite.modulate, Color.WHITE)


## 234 §4: 찌그러져도 발밑 높이는 그대로, 끝나면 처음 배율·자리
func test_squash_keeps_feet_and_restores() -> void:
	_fake_sheet("fake")
	var v := _view(_enemy("fake"))
	v.advance(0.0)
	var sc0 := v.sprite.scale
	var pos0 := v.sprite.position
	var foot := func() -> float:
		return v.sprite.position.y + (pos0.y * -1.0 + EnemyView.FOOT_DROP) * v.sprite.scale.y / sc0.y
	var foot0: float = foot.call()
	v.hit_react()
	v.advance(0.01)
	assert_gt(v.sprite.scale.x, sc0.x, "가로로 넓게")
	assert_lt(v.sprite.scale.y, sc0.y, "세로로 낮게")
	assert_almost_eq(foot.call(), foot0, 0.01, "발 높이 그대로")
	v.advance(EnemyView.SQUASH_SEC)
	assert_eq(v.sprite.scale, sc0)
	assert_eq(v.sprite.position, pos0)


## 234 §4: 반응 사이 REACT_GAP 안의 반응은 건너뛴다 (몰아쳐도 떨지 않게)
func test_react_throttled_per_enemy() -> void:
	_fake_sheet("fake")
	var v := _view(_enemy("fake"))
	v.hit_react()
	v.advance(EnemyView.FLASH_SEC + 0.005)
	assert_eq(v.flash_left, 0.0)
	v.hit_react()
	assert_eq(v.flash_left, 0.0, "간격 안이라 건너뜀")
	v.advance(EnemyView.REACT_GAP)
	v.hit_react()
	assert_gt(v.flash_left, 0.0, "간격이 지나면 다시")


func test_boss_squashes_less() -> void:
	_fake_sheet("fake_boss")
	var b := _view(_enemy("fake_boss", true))
	b.hit_react()
	_fake_sheet("fake")
	var n := _view(_enemy("fake"))
	n.hit_react()
	assert_lt(b.squash_k(), n.squash_k())


func test_regen_does_not_flash() -> void:
	var e := _enemy("fake")
	e.hp = 50
	var v := _view(e)
	e.hp = 60
	v.update_from(e)
	assert_eq(v.flash_left, 0.0)


## 33 §3: 연출 기준점 = 몸통 가운데
func test_body_center_follows_sprite() -> void:
	_fake_sheet("fake")
	var v := _view(_enemy("fake"))
	v.move_to(Vector2(300, 500))
	assert_eq(v.body_center(), Vector2(300, 500) + v.sprite.position)
	assert_lt(v.body_center().y, 500.0)


func test_body_center_without_sheet_is_position() -> void:
	var v := _view(_enemy("no_such_enemy"))
	v.move_to(Vector2(300, 500))
	assert_eq(v.body_center(), Vector2(300, 500))


## 141 §5: 취약은 보라, 과열은 주황 색조 (둘이 다르고, 풀리면 흰색)
func test_vuln_and_burn_tint() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	var v := _view(e)
	e.vuln_ticks = 5
	v.update_from(e)
	v.advance(0.0)
	var vc := v.sprite.modulate
	assert_ne(vc, Color.WHITE, "취약 색조")
	assert_gt(vc.b, vc.g, "보라 쪽")
	e.vuln_ticks = 0
	e.burn_ticks = 5
	v.update_from(e)
	v.advance(0.0)
	var bc := v.sprite.modulate
	assert_ne(bc, Color.WHITE, "과열 색조")
	assert_gt(bc.r, bc.b, "주황 쪽")
	e.burn_ticks = 0
	v.update_from(e)
	v.advance(0.0)
	assert_eq(v.sprite.modulate, Color.WHITE)


## 9b 리뷰 I1: 과열로 매 틱 HP가 줄어도 흰 번쩍임이 과열 색조를 덮지 않는다
func test_burn_ticks_do_not_flash() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	var v := _view(e)
	e.burn_ticks = 5
	for i in 5:
		e.hp -= 5
		v.update_from(e)
		v.advance(0.05)
	assert_eq(v.flash_left, 0.0)
	assert_gt(v.sprite.modulate.r, v.sprite.modulate.b, "주황 색조가 보인다")


## 228 §3: 64px 캔버스 보스는 배율 4, 48px 적·미니 분열체(보스지만 48px)는 3
func test_big_boss_drawn_larger() -> void:
	_fake_sheet("boss_big", 64)
	_fake_sheet("boss_small", 48)
	_fake_sheet("grunt", 48)
	var big := _view(_enemy("boss_big", true))
	var small := _view(_enemy("boss_small", true))
	var grunt := _view(_enemy("grunt"))
	assert_almost_eq(big.sprite.scale.x, EnemyArt.BOSS_PIXEL_SCALE, 0.001)
	assert_almost_eq(small.sprite.scale.x, EnemyArt.PIXEL_SCALE, 0.001)
	assert_almost_eq(grunt.sprite.scale.x, EnemyArt.PIXEL_SCALE, 0.001)
	assert_lt(big._top, small._top, "큰 보스는 HP 바가 더 위")


## 228 §4: 적 스프라이트(잔상 포함)에 프레임 크기별 테두리 셰이더
func test_enemy_sprite_has_rim() -> void:
	_fake_sheet("rimmed", 64)
	var v := _view(_enemy("rimmed", true))
	var m := v.sprite.material as ShaderMaterial
	assert_not_null(m)
	assert_eq(m.shader.resource_path, EnemyArt.RIM_SHADER)
	assert_almost_eq(float(m.get_shader_parameter("frame_px")), 64.0, 0.001)
	assert_eq(v._ghost.material, m, "같은 크기 적은 머티리얼을 나눠 쓴다")


## 발 맞춤: 실제 시트마다 발(가장 아래 불투명 행)이 길 가운데 바로 아래(FOOT_DROP)에 온다
func test_real_sheets_feet_on_path() -> void:
	for d in DataFiles.load_raw()["enemies"]:
		var tex := EnemyArt.load_sheet(d["id"])
		if tex == null:
			continue
		var v := _view(_enemy(d["id"], d["is_boss"]))
		var fs := EnemyArt.frame_size(tex)
		var foot_y := v.sprite.position.y + (EnemyArt.foot_row(tex) - fs * 0.5) * v.px_scale
		assert_gt(EnemyArt.foot_row(tex), fs / 2, d["id"] + " 발 줄을 읽음")
		assert_almost_eq(foot_y, EnemyView.FOOT_DROP, 0.5, d["id"])


## 254 §2: 죽는 중이면 걷기·맞은 반응·HP 바가 멈춘다
func test_dying_freezes_and_ignores_hits() -> void:
	_fake_sheet("fake")
	var e := _enemy("fake")
	var v := _view(e)
	v.advance(0.3)
	var f := v.sprite.frame
	v.die()
	assert_true(v.dying)
	v.advance(0.5)
	assert_eq(v.sprite.frame, f, "걷기 멈춤")
	e.hp = 10
	v.update_from(e)
	assert_lt(v.react_delay, 0.0, "맞은 반응 없음")


## 254 §4: 분열 자식은 부모가 핑 할 때까지 숨었다가 톡 커지며 나타난다
func test_appear_in_hides_then_pops_in() -> void:
	_fake_sheet("fake")
	var v := _view(_enemy("fake"))
	v.appear_in(0.2)
	assert_false(v.visible)
	v.advance(0.1)
	assert_false(v.visible)
	v.advance(0.11)
	assert_true(v.visible)
	v.advance(0.02)
	assert_lt(v.sprite.scale.x, v.px_scale * 1.2)
	assert_ne(v.sprite.scale.x, v.px_scale, "톡 커지는 중")
	v.advance(0.2)
	assert_almost_eq(v.sprite.scale.x, v.px_scale, 0.001, "끝나면 그대로")
