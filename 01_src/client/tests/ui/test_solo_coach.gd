extends GutTest
## 구현사항 333 §2: 혼자 하기 도우미 규칙 (SoloCoach)

var sim: Simulation
var st: MatchState
var defs: Defs


func before_each() -> void:
	sim = TestSim.make(7, true)
	st = sim.state
	defs = sim.defs


func _tile(col: int, row: int) -> int:
	return defs.map.tile_index(col, row)


func test_slot_after_wait() -> void:
	var c := SoloCoach.new()
	assert_eq(c.update(st, defs, 0, 1.0), {}, "기다리는 동안 없음")
	assert_eq(c.update(st, defs, 0, 0.9), {})
	assert_eq(c.update(st, defs, 0, 0.2)["id"], "slot", "2초 이어지면 슬롯")


func test_no_slot_without_coins_or_with_pending() -> void:
	st.players[0].coins = 0
	assert_eq(SoloCoach.hint(st, defs, 0), {}, "코인 모자람")
	st.players[0].coins = 100
	st.players[0].pending_slot.assign(["silicon", "copper", "gold"])
	assert_eq(SoloCoach.hint(st, defs, 0), {}, "슬롯 결과 고르는 중")


func test_place_points_at_bench_and_tile_next_to_path() -> void:
	TestSim.give(sim, 0, "copper", 1)
	var h := SoloCoach.hint(st, defs, 0)
	assert_eq(h["id"], "place")
	assert_eq(h["bench"], 1, "유닛이 든 칸")
	var to: int = h["to"]
	assert_true(defs.map.zone_tiles[0].has(to))
	assert_gt(SoloCoach.reach(defs.map, to, 1500), 0, "구리(사거리 1.5칸)도 닿는 칸")
	for t: int in defs.map.zone_tiles[0]:
		assert_true(SoloCoach.reach(defs.map, t, 1500) <= SoloCoach.reach(defs.map, to, 1500), "가장 많이 닿는 칸")


func test_wait_restarts_when_hint_changes() -> void:
	var c := SoloCoach.new()
	c.update(st, defs, 0, 1.5)
	TestSim.give(sim, 0, "silicon")
	assert_eq(c.update(st, defs, 0, 1.0), {}, "슬롯 → 배치로 바뀌면 다시 기다림")
	assert_eq(c.update(st, defs, 0, 1.1)["id"], "place")


func test_center_tile_is_dead_and_move_hint() -> void:
	# 혼자 하기 6×6 가운데는 길에서 3칸 — 사거리 상한 2.5칸이라 어떤 유닛도 닿지 않는다
	for t in [_tile(3, 3), _tile(4, 3), _tile(3, 4), _tile(4, 4)]:
		assert_eq(SoloCoach.reach(defs.map, t, 2500), 0)
	assert_gt(SoloCoach.reach(defs.map, _tile(1, 1), 1500), 0)
	TestSim.put(sim, 0, "silicon", _tile(3, 3))
	var h := SoloCoach.hint(st, defs, 0)
	assert_eq(h["id"], "move")
	assert_eq(h["from_tile"], _tile(3, 3))
	assert_gt(SoloCoach.reach(defs.map, h["to"], 2000), 0)


func test_move_before_place() -> void:
	TestSim.give(sim, 0, "copper")
	TestSim.put(sim, 0, "silicon", _tile(3, 3))
	assert_eq(SoloCoach.hint(st, defs, 0)["id"], "move", "닿지 않는 유닛이 먼저")


func test_copper_two_tiles_away_is_dead() -> void:
	# 둘째 줄(길에서 2칸)은 사거리 2칸 유닛은 닿고 구리(1.5칸)는 안 닿는다
	TestSim.put(sim, 0, "copper", _tile(2, 2))
	assert_eq(SoloCoach.hint(st, defs, 0)["id"], "move")
	sim.state.players[0].tiles.clear()
	TestSim.put(sim, 0, "silicon", _tile(2, 2))
	assert_ne(SoloCoach.hint(st, defs, 0).get("id", ""), "move", "규소(2칸)는 닿음")


func test_enough_placed_stops_place_and_slot() -> void:
	var ring: Array = defs.map.zone_tiles[0].filter(func(t: int) -> bool: return SoloCoach.reach(defs.map, t, 2000) > 0)
	for i in SoloCoach.PLACE_UNTIL:
		TestSim.put(sim, 0, "silicon", ring[i])
	TestSim.give(sim, 0, "gold")
	assert_eq(SoloCoach.hint(st, defs, 0), {}, "넷 놓였으면 보관함은 재료로 둬도 됨")


func test_support_unit_is_not_moved() -> void:
	var support := ""
	for u: UnitDef in defs.units:
		if u.attack_type == SimConst.AttackType.SUPPORT:
			support = u.id
			break
	if support == "":
		pass_test("지원형 유닛 없음")
		return
	TestSim.put(sim, 0, support, _tile(3, 3))
	assert_ne(SoloCoach.hint(st, defs, 0).get("id", ""), "move", "지원형은 공격하지 않는다")


func test_nothing_after_outcome() -> void:
	st.outcome = SimConst.Outcome.LOSE_COUNTER
	assert_eq(SoloCoach.hint(st, defs, 0), {})
