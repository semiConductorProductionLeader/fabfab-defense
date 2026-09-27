extends GutTest
## 구현사항 11 §4 LockstepDriver. 앞부분은 2단계 LocalSession 규칙 (혼자 하기, D = 0)과 같다.

var s: LockstepDriver


func before_each() -> void:
	s = LockstepDriver.new()
	s.init(TestSim.config(7, true), TestSim.defs(), 0, LocalTransport.new(0), 0)


func _pair(delay: int = 0, latency: int = 0, cfg: MatchConfig = null) -> Array:
	if cfg == null:
		cfg = TestSim.config(7, false)
	var tr := LoopbackPairTransport.create_pair(latency)
	var a := LockstepDriver.new()
	var b := LockstepDriver.new()
	a.init(cfg, TestSim.defs(), 0, tr[0], delay)
	b.init(cfg, TestSim.defs(), 1, tr[1], delay)
	return [a, b, tr]


func _types(events: Array) -> Array:
	return events.map(func(e: Dictionary) -> int: return e["type"])


func test_no_turn_before_50ms() -> void:
	assert_eq(s.advance(0.049), 0)
	assert_eq(s.sim.state.tick, 0)
	assert_almost_eq(s.alpha(), 0.98, 0.001)


## 211 §2: 기본 배속 1 = 턴마다 2틱 (10l 전 2배속과 같은 빠르기)
func test_one_turn_steps_speed_ticks() -> void:
	assert_eq(s.sim.state.speed, 1)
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
	var d := _pair()
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 0, 1))
	d[1].advance(0.05)
	d[0].advance(0.05)
	d[1].advance(0.0)
	assert_eq(d[0].sim.state.players[1].pending_slot.size(), 3)


func test_set_speed_applies_next_turn() -> void:
	s.submit(Cmd.make(Cmd.SET_SPEED, 0, -1, 2))
	s.advance(0.05)
	assert_eq(s.sim.state.tick, 2, "턴을 시작할 때의 배속 1 = 2틱")
	assert_eq(s.sim.state.speed, 2)
	s.advance(0.05)
	assert_eq(s.sim.state.tick, 6, "배속 2 = 턴마다 4틱")


func test_caps_turns_per_frame() -> void:
	assert_eq(s.advance(1.0), LockstepDriver.MAX_TURNS_PER_FRAME)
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


# ── 3단계: 입력 지연, 대기, 해시 ─────────────────────────────

func test_input_delay_applies_after_d_turns() -> void:
	var d := LockstepDriver.new()
	d.init(TestSim.config(7, true), TestSim.defs(), 0, LocalTransport.new(0), 3)
	d.submit(Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	for i in 3:
		d.advance(0.05)
		assert_eq(d.sim.state.players[0].spin_count, 0, "turn %d" % i)
	d.advance(0.05)
	assert_eq(d.sim.state.players[0].spin_count, 1, "턴 3 첫 틱에 적용")


func test_waits_for_partner_and_resumes() -> void:
	var d := _pair()
	var a: LockstepDriver = d[0]
	assert_eq(a.advance(0.05), 0, "동료 입력이 없으면 멈춘다")
	assert_false(a.is_waiting())
	for i in 20:
		a.advance(0.05)
	assert_true(a.is_waiting(), "1초 넘게 멈추면 대기 표시")
	assert_eq(a.turn, 0)
	d[1].advance(0.05)
	assert_eq(a.advance(0.0), 1, "도착하면 바로 재개")
	assert_false(a.is_waiting())


func test_stall_does_not_accumulate_time() -> void:
	var d := _pair()
	var a: LockstepDriver = d[0]
	a.advance(5.0)
	for i in 10:
		d[1].advance(0.05)
	assert_eq(a.advance(0.0), 1, "멈춘 동안 쌓인 시간은 한 턴까지만")
	assert_eq(a.advance(0.05), 1)


func test_duplicate_input_used_once() -> void:
	var d := _pair()
	var tr: Array = d[2]
	# 동료가 같은 턴 입력을 두 번 보낸다 (재전송): 처음 것만 쓴다. Sim이 걸러 주지 않는 이모트로 확인
	tr[1].send_turn(0, Cmd.make(Cmd.EMOTE, 1, -1, 1))
	tr[1].send_turn(0, Cmd.make(Cmd.EMOTE, 1, -1, 2))
	d[0].advance(0.05)
	assert_eq(d[0].turn, 1)
	var emotes: Array = d[0].take_events().filter(func(e: Dictionary) -> bool: return e["type"] == SimConst.Ev.EMOTE)
	assert_eq(emotes.map(func(e: Dictionary) -> int: return e["emote"]), [1])
	assert_eq(d[0].recording.inputs_for(0, 1), Cmd.make(Cmd.EMOTE, 1, -1, 1))


func test_final_hash_compared_on_both_sides_with_latency() -> void:
	var cfg := TestSim.config(7, false)
	var d := _pair(2, 3, cfg)
	for x: LockstepDriver in [d[0], d[1]]:
		x.sim.state.counter_limit = 0
	_run_pair(d, 600)
	for x: LockstepDriver in [d[0], d[1]]:
		assert_eq(x.sim.state.outcome, SimConst.Outcome.LOSE_COUNTER)
		assert_eq(x.turn % LockstepDriver.HASH_INTERVAL != 0, true, "마지막 해시가 20턴 경계가 아니어야 이 경우를 본다")
		assert_true(x._my_hashes.is_empty(), "p%d: 마지막 해시까지 비교" % x.local_player)
	assert_false(d[0].desynced or d[1].desynced)


func _run_pair(d: Array, turns: int) -> void:
	for i in turns:
		d[0].advance(0.05)
		d[1].advance(0.05)
		d[0].advance(0.0)  # a가 먼저 불려 한 턴 늦는 것을 따라잡는다


func test_hash_sent_every_20_turns() -> void:
	var d := _pair()
	_run_pair(d, 45)
	assert_eq(d[0].turn, 45)
	assert_eq(d[0].hashes_compared, 2, "턴 19, 39")
	assert_false(d[0].desynced)


func test_hash_compared_in_either_order() -> void:
	var d := _pair(0, 3)
	for i in 80:
		d[0].advance(0.05)
		d[1].advance(0.05)
	assert_gt(d[0].hashes_compared, 0)
	assert_gt(d[1].hashes_compared, 0)
	assert_false(d[0].desynced or d[1].desynced)


func test_desync_detected_and_stops() -> void:
	var d := _pair()
	d[0].halt_on_desync = true
	_run_pair(d, 5)
	d[1].sim.state.players[1].coins += 1
	_run_pair(d, 20)
	assert_true(d[0].desynced)
	assert_eq(d[0].desync_turn, 19)
	var t: int = d[0].turn
	d[0].advance(0.2)
	assert_eq(d[0].turn, t, "개발 빌드에서는 멈춘다")


func test_recording_matches_executed_turns() -> void:
	var d := _pair()
	d[0].submit(Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	d[1].submit(Cmd.make(Cmd.SPIN_SLOT, 1, 1))
	_run_pair(d, 30)
	d[0].submit(Cmd.make(Cmd.PICK_SLOT, 0, 0, 1))
	_run_pair(d, 10)
	var rec: Recording = d[0].finalize_recording()
	assert_eq(rec.final_turn, 40)
	assert_eq(rec.replay(TestSim.defs()).compute_hash(), d[0].sim.compute_hash())
	assert_eq(rec.final_hash, d[1].sim.compute_hash())
