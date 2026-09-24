extends GutTest
## 구현사항 09 §7 제스처 → 명령

var sim: Simulation
var im: InputMapper
var z0: Array
var z1: Array


func before_each() -> void:
	sim = TestSim.make(7, true)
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
