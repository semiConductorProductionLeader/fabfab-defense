extends GutTest
## 배속, 이모티콘, 시스템 명령(이어받기), 명령 적용 순서

var sim: Simulation


func before_each() -> void:
	var c := TestSim.config()
	c.max_speed = [2, 4]
	sim = Simulation.new()
	sim.init(c, TestSim.defs())


func test_set_speed_within_room_max() -> void:
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SET_SPEED, 0, -1, 4)), "패스 없는 플레이어도 방 최대까지")
	assert_eq(sim.state.speed, 4)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SET_SPEED, 1, -1, 5)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.SET_SPEED, 1, -1, 0)))
	assert_eq(sim.state.events[-1]["type"], SimConst.Ev.SPEED_CHANGED)
	assert_eq(sim.state.events[-1]["player"], 0)


func test_emote_only_emits_event() -> void:
	var before := sim.compute_hash()
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.EMOTE, 1, -1, 3)))
	assert_eq(sim.compute_hash(), before)
	assert_eq(sim.state.events[-1]["emote"], 3)


func test_disconnect_hands_zone_to_partner() -> void:
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PLAYER_DISCONNECTED, SimConst.SENDER_SYSTEM, 1)))
	assert_eq(sim.state.players[1].controlled_by, 0)
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 1)), "P1이 P2 구역 슬롯을 돌린다")
	assert_eq(sim.state.players[1].coins, 14, "P2의 코인을 쓴다")  # 25 − 11 (303 §4)
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 1, 1, 0)), "끊긴 P2는 조작 불가")


func test_reconnect_returns_zone() -> void:
	TestSim.apply(sim, Cmd.make(Cmd.PLAYER_DISCONNECTED, SimConst.SENDER_SYSTEM, 1))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PLAYER_RECONNECTED, SimConst.SENDER_SYSTEM, 1)))
	assert_eq(sim.state.players[1].controlled_by, 1)
	assert_true(sim.state.players[1].connected)


func test_abandoned_player_cannot_reconnect() -> void:
	TestSim.apply(sim, Cmd.make(Cmd.PLAYER_DISCONNECTED, SimConst.SENDER_SYSTEM, 1))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PLAYER_ABANDONED, SimConst.SENDER_SYSTEM, 1)))
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.PLAYER_RECONNECTED, SimConst.SENDER_SYSTEM, 1)))
	assert_eq(sim.state.players[1].controlled_by, 0)


func test_system_commands_apply_before_player_commands() -> void:
	# 같은 틱에 P2의 슬롯 명령과 P2 끊김이 오면, 끊김이 먼저 적용되어 P2 명령은 무시된다
	sim.step_tick([
		Cmd.make(Cmd.SPIN_SLOT, 1, 1),
		Cmd.make(Cmd.PLAYER_DISCONNECTED, SimConst.SENDER_SYSTEM, 1),
	])
	assert_eq(sim.state.players[1].spin_count, 0)


func test_malformed_commands_are_ignored() -> void:
	var before := sim.compute_hash()
	sim.step_tick([PackedInt32Array([Cmd.SPIN_SLOT, 0]), Cmd.make(999, 0, 0), Cmd.make(Cmd.SPIN_SLOT, 5, 0), Cmd.make(Cmd.SPIN_SLOT, 0, 7)])
	assert_eq(sim.state.players[0].coins, 25)
	assert_ne(sim.compute_hash(), before, "틱은 진행된다")



func test_player_commands_apply_in_player_then_arrival_order() -> void:
	sim.state.players[0].coins = 5
	TestSim.give(sim, 0, "silicon", 0)
	# P2가 먼저 도착했어도 P1 명령이 먼저: P1 판매(+8) → P1 슬롯(11 필요, 303 §4) 순서가 유지된다
	sim.step_tick([
		Cmd.make(Cmd.EMOTE, 1, -1, 0),
		Cmd.make(Cmd.SELL, 0, 0, Cmd.bench_location(0)),
		Cmd.make(Cmd.SPIN_SLOT, 0, 0),
	])
	assert_eq(sim.state.players[0].spin_count, 1)
	assert_eq(sim.state.players[0].coins, 2)
	var types := TestSim.event_types(sim)
	assert_lt(types.find(SimConst.Ev.UNIT_SOLD), types.find(SimConst.Ev.EMOTE))
