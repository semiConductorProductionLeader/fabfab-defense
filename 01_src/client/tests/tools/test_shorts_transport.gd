extends GutTest
## 구현사항 327 §6: 쇼츠 도구(tools/capture_shorts.gd)의 ShortsTransport로 녹화를 재생한 드라이버가 Recording.replay와 같은 판이다
## (처음부터·중간 턴 스냅샷에서 연 경우 모두)

const Shorts := preload("res://tools/capture_shorts.gd")
const TURNS := 160


## 두 플레이어가 배속·슬롯 돌리기·고르기를 하는 짧은 녹화
func _recording() -> Recording:
	var cfg := TestSim.config(11, false)
	var sim := Simulation.new()
	sim.init(cfg, TestSim.defs())
	var rec := Recording.new()
	rec.config = cfg
	var ev := []
	for t in TURNS:
		var per := [PackedInt32Array(), PackedInt32Array()]
		if t == 0:
			per[0].append_array(Cmd.make(Cmd.SET_SPEED, 0, -1, 2))
		for p in 2:
			if t % 40 == 5 + p * 3:
				per[p].append_array(Cmd.make(Cmd.SPIN_SLOT, p, p))
			if t % 40 == 25 + p * 3:
				per[p].append_array(Cmd.make(Cmd.PICK_SLOT, p, p, p))
		var cmds := []
		for p in 2:
			rec.add(t, p, per[p])
			cmds.append_array(Recording.split(per[p]))
		LockstepDriver.execute_turn(sim, cmds, ev)
		ev.clear()
	rec.final_turn = TURNS
	rec.final_hash = sim.compute_hash()
	return rec


func _play_from(rec: Recording, from: int) -> LockstepDriver:
	var drv := LockstepDriver.new()
	drv.rejoin(Shorts.snapshot_at(rec, from), TestSim.defs(), 0, Shorts.ShortsTransport.new(rec, 0))
	var guard := 0
	while drv.turn < rec.final_turn and guard < rec.final_turn * 4:
		drv.advance(0.05)
		guard += 1
	return drv


func test_replay_from_start_matches_recording() -> void:
	var rec := _recording()
	assert_eq(rec.replay(TestSim.defs()).compute_hash(), rec.final_hash)
	var drv := _play_from(rec, 0)
	assert_eq(drv.turn, rec.final_turn)
	assert_eq(drv.sim.state.speed, 2, "녹화의 배속 명령이 들어갔다")
	assert_eq(drv.sim.compute_hash(), rec.final_hash)


func test_replay_from_mid_turn_snapshot_matches_recording() -> void:
	var rec := _recording()
	for from in [1, 27, 90]:
		var drv := _play_from(rec, from)
		assert_eq(drv.turn, rec.final_turn, "from=%d" % from)
		assert_eq(drv.sim.compute_hash(), rec.final_hash, "from=%d" % from)


func test_snapshot_keeps_only_turns_before_start() -> void:
	var rec := _recording()
	var snap := Shorts.snapshot_at(rec, 30)
	assert_eq(snap["resume_turn"], 30)
	assert_eq(snap["delay"], 0)
	for row: Array in snap["recording"]["turns"]:
		assert_lt(int(row[0]), 30)
