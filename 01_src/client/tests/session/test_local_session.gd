extends GutTest
## 구현사항 09 §3 LocalSession

var s: LocalSession


func before_each() -> void:
	s = LocalSession.new()
	s.init(TestSim.config(7, true), TestSim.defs(), 0)


func _types(events: Array) -> Array:
	return events.map(func(e: Dictionary) -> int: return e["type"])


func test_no_turn_before_50ms() -> void:
	assert_eq(s.advance(0.049), 0)
	assert_eq(s.sim.state.tick, 0)
	assert_almost_eq(s.alpha(), 0.98, 0.001)


func test_one_turn_steps_speed_ticks() -> void:
	assert_eq(s.sim.state.speed, 2)
	assert_eq(s.advance(0.05), 1)
	assert_eq(s.sim.state.tick, 2)


func test_many_small_frames_add_up() -> void:
	for i in 60:
		s.advance(1.0 / 60.0)
	assert_eq(s.sim.state.tick, 40, "1초 = 20턴 = 40틱")


func test_command_applied_on_first_tick_of_next_turn() -> void:
	s.submit(Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	assert_eq(s.sim.state.players[0].pending_slot.size(), 0)
	s.advance(0.05)
	assert_eq(s.sim.state.players[0].pending_slot.size(), 3)
	assert_eq(_types(s.take_events()).count(SimConst.Ev.SLOT_RESULT), 1)
	s.advance(0.05)
	assert_eq(_types(s.take_events()).count(SimConst.Ev.SLOT_RESULT), 0, "대기열은 한 번만 적용")


func test_sender_overwritten_with_local_player() -> void:
	var c := LocalSession.new()
	var cfg := TestSim.config(7, false)
	c.init(cfg, TestSim.defs(), 1)
	c.submit(Cmd.make(Cmd.SPIN_SLOT, 0, 1))
	c.advance(0.05)
	assert_eq(c.sim.state.players[1].pending_slot.size(), 3)


func test_set_speed_applies_next_turn() -> void:
	s.submit(Cmd.make(Cmd.SET_SPEED, 0, -1, 1))
	s.advance(0.05)
	assert_eq(s.sim.state.tick, 2)
	assert_eq(s.sim.state.speed, 1)
	s.advance(0.05)
	assert_eq(s.sim.state.tick, 3)


func test_caps_turns_per_frame() -> void:
	assert_eq(s.advance(1.0), LocalSession.MAX_TURNS_PER_FRAME)
	assert_eq(s.sim.state.tick, 8)
	assert_lt(s.alpha(), 1.0)
	assert_eq(s.advance(0.0), 0, "버린 시간은 다음 프레임에 몰아서 돌지 않는다")


func test_events_accumulate_across_ticks() -> void:
	s.advance(0.15)
	var ev := s.take_events()
	var started := _types(ev).find(SimConst.Ev.WAVE_STARTED)
	assert_eq(started, 0, "첫 틱 이벤트가 맨 앞")
	assert_gt(ev.size(), 1)


func test_take_events_clears() -> void:
	s.advance(0.05)
	assert_gt(s.take_events().size(), 0)
	assert_eq(s.take_events().size(), 0)


func test_prev_progress_is_turn_start() -> void:
	s.advance(0.05)
	var e := s.sim.state.enemies[0]
	assert_eq(s.prev_progress(e), e.progress, "이번 턴에 생긴 적")
	s.advance(0.05)
	assert_lt(s.prev_progress(e), e.progress)
	assert_eq(e.progress - s.prev_progress(e), e.def.speed_per_tick * 2)


func test_stops_after_outcome() -> void:
	s.sim.state.counter_limit = 0
	s.advance(0.05)
	assert_eq(s.sim.state.outcome, SimConst.Outcome.LOSE_COUNTER)
	var t := s.sim.state.tick
	s.submit(Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	assert_eq(s.advance(0.2), 0)
	assert_eq(s.sim.state.tick, t)


func test_counts_kills() -> void:
	s.advance(0.05)
	var n := s.sim.state.enemies.size()
	assert_gt(n, 0)
	for e in s.sim.state.enemies:
		e.hp = 0
	s.advance(0.05)
	assert_eq(s.kills, n)
