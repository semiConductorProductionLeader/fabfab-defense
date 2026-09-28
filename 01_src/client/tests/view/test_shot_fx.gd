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


# ── 236: 유닛별 모양 ─────────────────────────────────────

## 모든 유닛(30종)마다 쏨 → 닿으면 터짐 → 충분히 뒤에는 탄·조각 모두 0 (기본형마다 생애가 끝난다)
func test_every_style_lifecycle_returns_to_zero() -> void:
	for id in ShotStyles.ids():
		fx.clear()
		assert_true(fx.shoot(Vector2.ZERO, Vector2(300, 0), 2, null, 1, 1, id), id)
		assert_eq(fx.shot_count(), 1, id)
		for k in 10:  # 1/60초 × 10 > FLIGHT_SEC
			fx.advance(1.0 / 60.0)
		assert_gt(fx.bit_count(), 0, "%s 터짐 조각" % id)
		for k in 90:
			fx.advance(1.0 / 60.0)
		assert_eq(fx.shot_count(), 0, "%s 탄이 남음" % id)
		assert_eq(fx.bit_count(), 0, "%s 조각이 남음" % id)


## 빔: 닿은 뒤에도 사라지는 동안(BEAM_FADE) 목록에 있고, 그 뒤 없어진다 (새지 않음)
func test_beam_fades_then_frees() -> void:
	for id in ["gpu", "copper", "cpu"]:
		fx.clear()
		fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, id)
		fx.advance(ShotFx.FLIGHT_SEC + 0.001)
		assert_eq(fx.shot_count(), 1, "%s 사라지는 중" % id)
		assert_gt(fx.bit_count(), 0, "%s 닿으면 터짐" % id)
		assert_gt(fx.beam_points(fx._shots[0]).size(), 1, "%s 선 점" % id)
		fx.advance(ShotFx.BEAM_FADE)
		assert_eq(fx.shot_count(), 0, "%s 빔이 남음" % id)


func test_beam_front_grows_then_reaches_target() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "gpu")
	fx.advance(ShotFx.FLIGHT_SEC * 0.3)
	var mid := fx.shot_pos(0).x
	assert_gt(mid, 150.0, "빠르게 뻗는다 (1 − (1 − t)³)")
	assert_lt(mid, 300.0)
	fx.advance(ShotFx.FLIGHT_SEC * 0.7)
	assert_almost_eq(fx.shot_pos(0).x, 300.0, 0.5, "닿는 때에 대상")


## 236 §12: 짧은 토막 선 — 날아가는 동안 길이가 seg를 넘지 않고, 닿은 뒤에는 꼬리가 대상으로 따라 들어간다
func test_bolt_is_short_and_retracts() -> void:
	for id in ["gpu", "copper", "cpu"]:
		fx.clear()
		fx.shoot(Vector2.ZERO, Vector2(400, 0), 3, null, 1, 1, id)
		var seg := float(ShotStyles.style(id)["seg"])
		fx.advance(ShotFx.FLIGHT_SEC * 0.5)
		var pts := fx.beam_points(fx._shots[0])
		var span := pts[0].distance_to(pts[pts.size() - 1])
		assert_lte(span, seg + 0.5, "%s 토막 길이 ≤ seg" % id)
		assert_gt(span, seg * 0.5, "%s 토막이 보인다" % id)
		assert_gt(pts[0].x, 100.0, "%s 꼬리도 유닛을 떠났다 (긴 선 아님)" % id)
		fx.advance(ShotFx.FLIGHT_SEC * 0.5 + ShotFx.BEAM_FADE * 0.6)
		pts = fx.beam_points(fx._shots[0])
		if pts.size() >= 2:
			assert_lt(pts[0].distance_to(pts[pts.size() - 1]), seg * 0.5, "%s 닿은 뒤 줄어든다" % id)


## 236 §12: 관통 탄은 대상에서 멈춘다 (너머로 늘어나지 않음)
func test_pierce_shot_stops_at_target() -> void:
	for id in ["diode", "drone", "supercomp", "indium"]:
		fx.clear()
		fx.shoot(Vector2.ZERO, Vector2(300, 0), 2, null, 1, 1, id)
		fx.advance(ShotFx.FLIGHT_SEC - 0.0005)
		assert_almost_eq(fx.shot_pos(0).x, 300.0, 2.0, id)
		fx.advance(0.001)
		assert_eq(fx.shot_count(), 0, "%s 닿으면 끝 (지나가지 않음)" % id)


## 빔도 대상이 움직이면 따라가고, 없어지면 마지막 자리
func test_beam_follows_target_and_keeps_last_spot() -> void:
	var t := Target.new()
	add_child_autofree(t)
	t.position = Vector2(200, 0)
	fx.shoot(Vector2.ZERO, t.position, 3, t, 1, 1, "gpu")
	t.position = Vector2(240, 60)
	fx.advance(ShotFx.FLIGHT_SEC * 0.5)
	assert_eq(fx.shot_to(0), Vector2(240, 60))
	t.free()
	fx.advance(ShotFx.FLIGHT_SEC * 0.5 + 0.001)
	assert_eq(fx.shot_to(0), Vector2(240, 60), "마지막으로 본 자리")


## 줄지은 탄(copies)·관통 탄(over)은 마지막 것이 끝날 때까지 남고, 그 뒤 없어진다
func test_copies_and_overshoot_life() -> void:
	var st := ShotStyles.style("ssd")
	var extra := (int(st["copies"]) - 1) * float(st["lag"]) + (ShotFx.OVER_SEC if float(st["over"]) > 0.0 else 0.0)
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "ssd")
	fx.advance(ShotFx.FLIGHT_SEC + extra * 0.5)
	assert_eq(fx.shot_count(), 1, "뒤따르는 비트가 아직 감")
	fx.advance(extra)
	assert_eq(fx.shot_count(), 0)


## 흔적 조각: 날아가는 동안 떨어뜨린다 (금가루·연기)
func test_trail_drops_bits_while_flying() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 0, null, 1, 1, "gold")
	var muzzle := fx.bit_count()
	for i in 6:
		fx.advance(1.0 / 60.0)
	assert_gt(fx.bit_count(), muzzle, "흔적 조각")


## 범위형은 넓은 고리 하나를 더한다
func test_aoe_adds_wide_ring() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 2, null, 1, 1, "capacitor")
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	var wide := fx._bits.filter(func(b: ShotFx.Bit) -> bool: return b.kind == ShotFx.Kind.WIDE)
	assert_eq(wide.size(), 1)
	assert_eq(wide[0].wide, float(ShotStyles.style("capacitor")["hit"]["wide"]))


func test_styled_crit_is_bigger() -> void:
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 1, 1, "silicon")
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	var normal := fx.bit_count()
	fx.clear()
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 1, 1, "silicon")
	assert_true(fx.mark_crit(1, 1))
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_gt(fx.bit_count(), normal, "치명타 터짐이 더 많다")


func test_unknown_style_is_the_10w_orb() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 2, null, 1, 1, "nope")
	assert_true(fx.style_of(0).is_empty())
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.bit_count(), 2 + ShotFx.BITS, "234 터짐 그대로")


## 30종을 섞어 한 번에 많이 쏴도 제한 안, 끝나면 0
func test_mixed_budget_holds() -> void:
	var ids := ShotStyles.ids()
	var made := 0
	for i in 200:
		if fx.shoot(Vector2.ZERO, Vector2(200 + i, 30), i % 5, null, i, i, ids[i % ids.size()]):
			made += 1
		assert_lte(fx.shot_count(), ShotFx.MAX_SHOTS)
		if i % 8 == 0:
			fx.advance(1.0 / 60.0)
		assert_lte(fx.bit_count(), ShotFx.MAX_BITS)
	assert_gt(made, ShotFx.MAX_SHOTS, "진행하며 빈자리가 생기면 다시 쏜다")
	for k in 120:
		fx.advance(1.0 / 60.0)
		assert_lte(fx.bit_count(), ShotFx.MAX_BITS)
	assert_eq(fx.shot_count(), 0)
	assert_eq(fx.bit_count(), 0)


func test_disabled_and_clear_apply_to_styles() -> void:
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 1, 1, "gpu")
	fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 1, 1, "gold")
	fx.enabled = false
	assert_false(fx.shoot(Vector2.ZERO, Vector2(100, 0), 0, null, 1, 1, "drone"))
	fx.clear()
	assert_eq(fx.shot_count(), 0)
	assert_eq(fx.bit_count(), 0)


## 그리기가 멈추지 않는다 (모든 모양을 한 프레임에 그려 본다)
func test_draw_all_styles_does_not_error() -> void:
	for id in ShotStyles.ids():
		fx.shoot(Vector2.ZERO, Vector2(300, 40), 1, null, 1, 1, id)
	fx.advance(ShotFx.FLIGHT_SEC * 0.6)
	fx.queue_redraw()
	await wait_process_frames(2)
	fx.advance(ShotFx.FLIGHT_SEC * 0.5)
	fx.queue_redraw()
	await wait_process_frames(2)
	assert_gt(fx.bit_count(), 0)


# ── 236 §12: 관통 연쇄 튐 ─────────────────────────────────

func _targets(n: int) -> Array:
	var out := []
	for i in n:
		var t := Target.new()
		add_child_autofree(t)
		t.position = Vector2(300 + 60 * (i + 1), 20 * i)
		out.append(t)
	return out


## 닿기 전에는 튐이 없고, 닿으면 연쇄 적마다 하나, 차례로(HOP_GAP) 떠나 HOP_SEC 뒤 닿으며 작은 터짐, 끝나면 모두 0
func test_hop_lifecycle() -> void:
	var chain := _targets(2)
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "supercomp", chain)
	fx.advance(ShotFx.FLIGHT_SEC * 0.9)
	assert_eq(fx.hop_count(), 0, "닿기 전에는 튀지 않음")
	fx.advance(ShotFx.FLIGHT_SEC * 0.1 + 0.001)
	assert_eq(fx.hop_count(), 2, "연쇄 적마다 하나")
	assert_eq(fx.hop_at(0).from, Vector2(300, 0), "첫 튐은 첫 대상에서")
	assert_eq(fx.hop_at(1).from, chain[0].position, "다음 튐은 앞 적에서")
	assert_false(fx.hop_at(1).started, "두 번째는 기다린다")
	var bits := fx.bit_count()
	fx.advance(ShotFx.HOP_SEC * 0.5)
	var mid := ShotFx.hop_pos(fx.hop_at(0))
	assert_lt(mid.y, chain[0].position.y * 0.5, "위로 뜨는 호")
	fx.advance(ShotFx.HOP_SEC * 0.5 + 0.001)
	assert_eq(fx.hop_count(), 1, "첫 튐이 닿음")
	assert_gt(fx.bit_count(), bits, "닿은 자리에 작은 터짐")
	fx.advance(ShotFx.HOP_GAP + ShotFx.HOP_SEC)
	assert_eq(fx.hop_count(), 0, "두 번째도 닿음")
	for k in 60:
		fx.advance(1.0 / 60.0)
	assert_eq(fx.shot_count(), 0)
	assert_eq(fx.hop_count(), 0)
	assert_eq(fx.bit_count(), 0, "조각도 모두 사라짐")


## 닿는 때 = hop_land_sec(k) (MatchScreen이 튄 적 번쩍임을 이때로 늦춘다)
func test_hop_land_time_matches() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "conductor", _targets(3))
	var t := 0.0
	var landed := []
	var last := 0
	while t < 1.0:
		fx.advance(0.005)
		t += 0.005
		var n := fx.hop_count()
		if t > ShotFx.FLIGHT_SEC and n < last:
			for i in last - n:
				landed.append(t)
		last = n
	assert_eq(landed.size(), 3)
	for k in 3:
		assert_almost_eq(landed[k], ShotFx.hop_land_sec(k), 0.011, "튐 %d" % k)


## 탄 하나에서 MAX_HOPS까지만 튄다 (Sim 연쇄가 더 길어도)
func test_hop_cap_per_shot() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "supercomp", _targets(6))
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.hop_count(), ShotFx.MAX_HOPS)


## 동시에 살아 있는 튐은 MAX_LIVE_HOPS까지, 끝나면 0
func test_live_hop_cap_and_drain() -> void:
	var chain := _targets(3)
	for i in 40:
		fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, i, 1, "diode", chain)
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_lte(fx.hop_count(), ShotFx.MAX_LIVE_HOPS)
	assert_gt(fx.hop_count(), 0)
	assert_lte(fx.bit_count(), ShotFx.MAX_BITS)
	for k in 90:
		fx.advance(1.0 / 60.0)
		assert_lte(fx.bit_count(), ShotFx.MAX_BITS)
	assert_eq(fx.hop_count(), 0)
	assert_eq(fx.bit_count(), 0)


## 튈 적이 움직이면 따라가고, 없어지면 마지막 자리로 닿는다. 이미 없어진 적은 건너뛴다
func test_hop_follows_and_survives_freed_target() -> void:
	var chain := _targets(3)
	chain[2].free()
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "germanium", chain)
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.hop_count(), 2, "없어진 적은 건너뜀")
	chain[0].position = Vector2(380, 50)
	fx.advance(0.01)
	assert_eq(fx.hop_at(0).to, Vector2(380, 50), "따라간다")
	chain[0].free()
	fx.advance(0.01)
	assert_eq(fx.hop_at(0).to, Vector2(380, 50), "마지막으로 본 자리")
	for k in 60:
		fx.advance(1.0 / 60.0)
	assert_eq(fx.hop_count(), 0)


## 연쇄 없는 탄·관통이 아닌 탄·옛 구슬은 튀지 않는다. clear()는 튐도 지운다, enabled false면 탄도 튐도 없다
func test_no_chain_no_hops_and_clear() -> void:
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "diode")
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "nope", _targets(2))
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.hop_count(), 0)
	fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "diode", _targets(2))
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.hop_count(), 2)
	fx.clear()
	assert_eq(fx.hop_count(), 0)
	fx.enabled = false
	assert_false(fx.shoot(Vector2.ZERO, Vector2(300, 0), 3, null, 1, 1, "diode", _targets(2)))
	fx.advance(ShotFx.FLIGHT_SEC + 0.001)
	assert_eq(fx.hop_count(), 0)
