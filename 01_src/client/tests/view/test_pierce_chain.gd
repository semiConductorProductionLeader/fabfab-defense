extends GutTest
## 구현사항 236 §12: 관통 연쇄 추정 (PierceChain) — Sim 규칙(앞 적에서 사거리 안 가장 가까운 적으로 차례로)을 화면 자리로

const R := Vector2(200, 160)


func test_greedy_nearest_from_previous() -> void:
	var cands := [[5, Vector2(150, 0)], [6, Vector2(100, 0)], [7, Vector2(-120, 0)]]
	# 0 → 6(100) → 5(150, 50 떨어짐) → 7(-120, 270 떨어짐: 사거리 밖)
	assert_eq(PierceChain.pick(Vector2.ZERO, cands, R, 5), [6, 5])


func test_range_is_quarter_view_ellipse() -> void:
	var cands := [[1, Vector2(0, 170)], [2, Vector2(190, 0)]]
	# 세로 170은 ry 160 × 여유 1.1 = 176 안, 가로 190은 rx 220 안
	assert_eq(PierceChain.pick(Vector2.ZERO, cands, R, 1), [2], "타원으로 재면 가로 190(0.86)이 세로 170(0.97)보다 가깝다")
	assert_eq(PierceChain.pick(Vector2.ZERO, [[3, Vector2(0, 200)]], R, 3), [], "세로로 사거리 밖")


func test_cap_and_empty() -> void:
	var cands := []
	for i in 6:
		cands.append([i, Vector2(50 * (i + 1), 0)])
	assert_eq(PierceChain.pick(Vector2.ZERO, cands, R, 3).size(), 3)
	assert_eq(PierceChain.pick(Vector2.ZERO, cands, R, 0), [])
	assert_eq(PierceChain.pick(Vector2.ZERO, [], R, 3), [])


func test_tie_takes_smaller_key() -> void:
	var cands := [[9, Vector2(100, 0)], [4, Vector2(-100, 0)]]
	assert_eq(PierceChain.pick(Vector2.ZERO, cands, R, 1), [4])
