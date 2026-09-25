extends GutTest
## 구현사항 09 §7 제스처 → 명령

var sim: Simulation
var im: InputMapper
var z0: Array
var z1: Array


func before_each() -> void:
	# 두 구역 조작 = 협동에서 동료 구역을 이어받은 상태 (혼자 하기는 구역 하나, 구현사항 75)
	sim = TestSim.make(7, false)
	sim.state.players[1].controlled_by = 0
	im = InputMapper.new(sim.state, sim.defs, 0)
	z0 = sim.defs.map.zone_tiles[0]
	z1 = sim.defs.map.zone_tiles[1]


func _tile(t: int) -> Dictionary:
	return {"kind": "tile", "tile": t}


func _bench(i: int) -> Dictionary:
	return {"kind": "bench", "index": i}


const NONE := {"kind": "none"}


func test_bench_to_empty_tile_places() -> void:
	TestSim.give(sim, 0, "silicon", 2)
	assert_eq(im.drop(_bench(2), _tile(z0[3]), 0), Cmd.make(Cmd.PLACE, 0, 0, 2, z0[3]))


func test_empty_bench_slot_does_nothing() -> void:
	assert_eq(im.drop(_bench(2), _tile(z0[3]), 0).size(), 0)


func test_place_only_into_active_zone() -> void:
	TestSim.give(sim, 0, "silicon", 0)
	TestSim.give(sim, 1, "copper", 0)
	assert_eq(im.drop(_bench(0), _tile(z1[0]), 0).size(), 0, "구역 0 보관함 → 구역 1 칸")
	assert_eq(im.drop(_bench(0), _tile(z1[0]), 1), Cmd.make(Cmd.PLACE, 0, 1, 0, z1[0]))


func test_place_onto_path_does_nothing() -> void:
	TestSim.give(sim, 0, "silicon", 0)
	assert_eq(im.drop(_bench(0), _tile(sim.defs.map.tile_index(0, 0)), 0).size(), 0)


func test_tile_to_tile_moves_same_zone() -> void:
	TestSim.put(sim, 0, "silicon", z0[0])
	assert_eq(im.drop(_tile(z0[0]), _tile(z0[5]), 1), Cmd.make(Cmd.MOVE, 0, 0, z0[0], z0[5]), "활성 구역과 무관, 칸의 구역")


func test_tile_to_other_zone_does_nothing() -> void:
	TestSim.put(sim, 0, "silicon", z0[0])
	assert_eq(im.drop(_tile(z0[0]), _tile(z1[0]), 0).size(), 0)


func test_tile_to_bench_unplaces() -> void:
	TestSim.put(sim, 1, "silicon", z1[4])
	assert_eq(im.drop(_tile(z1[4]), _bench(3), 0), Cmd.make(Cmd.UNPLACE, 0, 1, z1[4]))


func test_same_tile_or_none_does_nothing() -> void:
	TestSim.put(sim, 0, "silicon", z0[0])
	assert_eq(im.drop(_tile(z0[0]), _tile(z0[0]), 0).size(), 0)
	assert_eq(im.drop(_tile(z0[0]), NONE, 0).size(), 0)
	assert_eq(im.drop(_tile(z0[1]), _tile(z0[2]), 0).size(), 0, "빈 칸에서 시작")
	assert_eq(im.drop(NONE, _tile(z0[2]), 0).size(), 0)


func test_uncontrolled_zone_does_nothing() -> void:
	var coop := TestSim.make(7, false)
	var m := InputMapper.new(coop.state, coop.defs, 1)
	TestSim.put(coop, 0, "silicon", z0[0])
	TestSim.give(coop, 0, "silicon", 0)
	assert_false(m.can_control(0))
	assert_true(m.can_control(1))
	assert_eq(m.drop(_tile(z0[0]), _tile(z0[1]), 1).size(), 0)
	assert_eq(m.drop(_bench(0), _tile(z0[1]), 0).size(), 0)


func test_is_tap_threshold() -> void:
	assert_true(im.is_tap(Vector2(100, 100), Vector2(119, 100)))
	assert_false(im.is_tap(Vector2(100, 100), Vector2(120, 100)))


# ── 탭으로 배치 (구현사항 21 §2) ─────────────────────────────

func _tap(sel: Dictionary, loc: Dictionary, active := 0, m: InputMapper = im) -> Dictionary:
	return m.tap(sel, loc, active)


func test_tap_unit_selects() -> void:
	TestSim.give(sim, 0, "silicon", 1)
	TestSim.put(sim, 0, "copper", z0[2])
	var r := _tap(NONE, _bench(1))
	assert_eq(r["select"], _bench(1))
	assert_eq(r["cmd"].size(), 0)
	assert_eq(r["info"], NONE)
	assert_eq(_tap(NONE, _tile(z0[2]))["select"], _tile(z0[2]))


func test_tap_empty_does_nothing() -> void:
	for loc in [_bench(0), _tile(z0[0]), NONE, _tile(sim.defs.map.tile_index(0, 0))]:
		var r := _tap(NONE, loc)
		assert_eq(r["select"], NONE)
		assert_eq(r["cmd"].size(), 0)
		assert_eq(r["info"], NONE)


func test_tap_same_unit_twice_opens_info() -> void:
	TestSim.give(sim, 0, "silicon", 1)
	TestSim.put(sim, 0, "copper", z0[2])
	var r := _tap(_bench(1), _bench(1))
	assert_eq(r["info"], _bench(1))
	assert_eq(r["select"], NONE)
	r = _tap(_tile(z0[2]), _tile(z0[2]))
	assert_eq(r["info"], _tile(z0[2]))
	assert_eq(r["select"], NONE)


func test_tap_partner_unit_opens_info() -> void:
	var coop := TestSim.make(7, false)
	var m := InputMapper.new(coop.state, coop.defs, 1)
	TestSim.put(coop, 0, "silicon", z0[0])
	var r := _tap(NONE, _tile(z0[0]), 1, m)
	assert_eq(r["info"], _tile(z0[0]))
	assert_eq(r["select"], NONE)


func test_tap_bench_then_empty_tile_places() -> void:
	TestSim.give(sim, 0, "silicon", 2)
	var r := _tap(_bench(2), _tile(z0[3]))
	assert_eq(r["cmd"], Cmd.make(Cmd.PLACE, 0, 0, 2, z0[3]))
	assert_eq(r["select"], NONE)


func test_tap_bench_then_occupied_tile_reselects() -> void:
	TestSim.give(sim, 0, "silicon", 2)
	TestSim.put(sim, 0, "copper", z0[3])
	var r := _tap(_bench(2), _tile(z0[3]))
	assert_eq(r["cmd"].size(), 0)
	assert_eq(r["select"], _tile(z0[3]))


func test_tap_bench_then_other_bench_unit_reselects() -> void:
	TestSim.give(sim, 0, "silicon", 2)
	TestSim.give(sim, 0, "copper", 4)
	assert_eq(_tap(_bench(2), _bench(4))["select"], _bench(4))
	assert_eq(_tap(_bench(2), _bench(0))["select"], NONE, "빈 보관함 칸 = 해제")


func test_tap_bench_then_inactive_zone_tile_clears() -> void:
	TestSim.give(sim, 0, "silicon", 2)
	var r := _tap(_bench(2), _tile(z1[0]), 0)
	assert_eq(r["cmd"].size(), 0)
	assert_eq(r["select"], NONE)


func test_tap_tile_then_tile_moves_or_swaps() -> void:
	TestSim.put(sim, 0, "silicon", z0[0])
	TestSim.put(sim, 0, "copper", z0[5])
	assert_eq(_tap(_tile(z0[0]), _tile(z0[1]))["cmd"], Cmd.make(Cmd.MOVE, 0, 0, z0[0], z0[1]))
	var r := _tap(_tile(z0[0]), _tile(z0[5]))
	assert_eq(r["cmd"], Cmd.make(Cmd.MOVE, 0, 0, z0[0], z0[5]), "교환")
	assert_eq(r["select"], NONE)


func test_tap_tile_then_bench_unplaces() -> void:
	TestSim.put(sim, 1, "silicon", z1[4])
	TestSim.give(sim, 0, "copper", 3)
	var r := _tap(_tile(z1[4]), _bench(3), 0)
	assert_eq(r["cmd"], Cmd.make(Cmd.UNPLACE, 0, 1, z1[4]), "보관함 어느 칸이든")
	assert_eq(r["select"], NONE)


func test_tap_tile_then_other_zone_clears_or_reselects() -> void:
	TestSim.put(sim, 0, "silicon", z0[0])
	TestSim.put(sim, 1, "copper", z1[0])
	assert_eq(_tap(_tile(z0[0]), _tile(z1[1]))["select"], NONE)
	assert_eq(_tap(_tile(z0[0]), _tile(z1[0]))["select"], _tile(z1[0]), "혼자 하기는 두 구역 모두 조작")
	assert_eq(_tap(_tile(z0[0]), NONE)["select"], NONE)


func test_stale_selection_is_ignored() -> void:
	# 선택한 보관함 칸의 유닛이 사라졌다 → 선택 없음으로 보고 PLACE를 만들지 않는다
	var r := _tap(_bench(2), _tile(z0[3]))
	assert_eq(r["cmd"].size(), 0)
	assert_eq(r["select"], NONE)
	r = _tap(_tile(z0[1]), _bench(0))
	assert_eq(r["cmd"].size(), 0, "빈 칸에서 UNPLACE 없음")


func test_cannot_select_uncontrolled_bench() -> void:
	var coop := TestSim.make(7, false)
	var m := InputMapper.new(coop.state, coop.defs, 1)
	TestSim.give(coop, 0, "silicon", 0)
	assert_false(m.selectable(_bench(0), 0))
	TestSim.give(coop, 1, "silicon", 0)
	assert_true(m.selectable(_bench(0), 1))
