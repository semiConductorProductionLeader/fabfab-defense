extends GutTest
## 구현사항 25 §4·§6: 서버 메시지 변환

const E := 1788220800


func test_logic_version_has_protocol_and_data_hash() -> void:
	assert_eq(ServerProtocol.logic_version(), "p%d-%d" % [ServerProtocol.PROTOCOL, DataFiles.data_hash()])


func test_protocol_is_2_for_rejoin() -> void:
	# 6b-1 메시지(rejoin·snapshot)를 모르는 클라이언트와 매칭되지 않게 (27 §1)
	assert_true(ServerProtocol.logic_version().begins_with("p2-"))


func test_meta_is_solo_slot_values() -> void:
	var meta := MetaDefs.load_default()
	var defs := TestSim.defs()
	var p := Profile.new_from(meta)
	p.facility_levels["cleanroom_filter"] = 7
	p.unit_levels["cpu"] = 9
	SeasonPass.buy_premium(p, meta, E)
	var m := ServerProtocol.meta_of(p, meta, defs, E)
	assert_eq(m, {"facility_bonus": 7, "max_speed": 4, "unit_meta_levels": {"cpu": 9}})


func test_config_from_matched_is_integers() -> void:
	var raw: Dictionary = JSON.parse_string('{"seed_value": 77, "difficulty": 1, "solo": false, "facility_bonus": [3, 5], "max_speed": [2, 4], "unit_meta_levels": [{"cpu": 9}, {}]}')
	var c := ServerProtocol.config_from(raw)
	assert_eq(c.seed_value, 77)
	assert_eq(typeof(c.seed_value), TYPE_INT)
	assert_eq(c.difficulty, 1)
	assert_false(c.solo)
	assert_eq(Array(c.facility_bonus), [3, 5])
	assert_eq(Array(c.max_speed), [2, 4])
	assert_eq(c.unit_meta_levels[0]["cpu"], 9)
	assert_eq(typeof(c.unit_meta_levels[0]["cpu"]), TYPE_INT)


func test_ints_does_not_crash_on_fraction() -> void:
	assert_eq(ServerProtocol.ints({"a": [1.0, 2.5]}), {"a": [1, 2.5]})
