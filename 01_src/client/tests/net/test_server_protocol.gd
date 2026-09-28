extends GutTest
## 구현사항 25 §4·§6: 서버 메시지 변환

const E := 1788220800


func test_logic_version_has_protocol_and_data_hash() -> void:
	assert_eq(ServerProtocol.logic_version(), "p%d-%d" % [ServerProtocol.PROTOCOL, DataFiles.data_hash()])


func test_protocol_is_6_for_server_economy() -> void:
	# 서버가 재화를 계산한다: profile_put을 쓰는 클라이언트와 섞이지 않게 (37 §7)
	assert_true(ServerProtocol.logic_version().begins_with("p6-"))
	assert_eq(ServerProtocol.AD_DAY_OFFSET_SEC, 9 * 3600)


func test_greeting_with_account() -> void:
	var v := ServerProtocol.logic_version()
	assert_eq(ServerProtocol.greeting({"account_id": "A", "secret": "s"}, true),
		[{"t": "hello", "version": v, "route": 1, "account_id": "A", "secret": "s"}], "계정이 있으면 등록하지 않는다")


func test_greeting_register_or_plain() -> void:
	var v := ServerProtocol.logic_version()
	assert_eq(ServerProtocol.greeting({}, true), [{"t": "hello", "version": v, "route": 1}, {"t": "register"}])
	assert_eq(ServerProtocol.greeting({}, false), [{"t": "hello", "version": v, "route": 1}])


func test_config_from_matched_is_integers() -> void:
	var raw: Dictionary = JSON.parse_string('{"seed_value": 77, "difficulty": 1, "solo": false, "facility_bonus": [3, 5], "max_speed": [2, 4], "unit_meta_levels": [{"cpu": 9}, {}], "relic_levels": [{}, {"chiller": 12}]}')
	var c := ServerProtocol.config_from(raw)
	assert_eq(c.seed_value, 77)
	assert_eq(typeof(c.seed_value), TYPE_INT)
	assert_eq(c.difficulty, 1)
	assert_false(c.solo)
	assert_eq(Array(c.facility_bonus), [3, 5])
	assert_eq(Array(c.max_speed), [2, 4])
	assert_eq(c.unit_meta_levels[0]["cpu"], 9)
	assert_eq(typeof(c.unit_meta_levels[0]["cpu"]), TYPE_INT)
	assert_eq(c.relic_levels[1]["chiller"], 12, "151 §3")
	assert_eq(typeof(c.relic_levels[1]["chiller"]), TYPE_INT)


func test_ints_does_not_crash_on_fraction() -> void:
	assert_eq(ServerProtocol.ints({"a": [1.0, 2.5]}), {"a": [1, 2.5]})


## 248 §7-1: 노드 주소
func test_node_url() -> void:
	assert_eq(ServerProtocol.node_url("wss://api.example.com/ws", "n2"), "wss://api.example.com/ws/n/n2")
	assert_eq(ServerProtocol.node_url("ws://h:1/ws/", "a-1"), "ws://h:1/ws/n/a-1")
	assert_eq(ServerProtocol.node_url("ws://h/ws", ""), "ws://h/ws", "노드가 없으면 기본 주소")
	assert_eq(ServerProtocol.node_url("ws://h/ws", "N2"), "ws://h/ws", "대문자는 틀린 모양")
	assert_eq(ServerProtocol.node_url("ws://h/ws", "../admin"), "ws://h/ws")
	assert_eq(ServerProtocol.node_url("ws://h/ws", "-a"), "ws://h/ws")
	assert_false(ServerProtocol.valid_node("a".repeat(33)))
	assert_true(ServerProtocol.valid_node("a".repeat(32)))
