extends GutTest
## 구현사항 339 §3·§4: 다시 도전 그림자 Sim (RetryKeeper)과 이어 두기 (Recording.prefix·LockstepDriver.resume_at).
## 빠르게 돌리려고 보스 웨이브를 [1, 2]처럼 작게 준다 (그림자는 받은 목록만 본다 — Sim은 그대로)

const BOSSES := [1, 2]
const BIG := 1000000


func _driver(cfg: MatchConfig) -> LockstepDriver:
	var d := LockstepDriver.new()
	d.init(cfg, TestSim.defs(), 0, LocalTransport.new(0), 0)
	return d


## 빈 혼자 판이 4웨이브쯤까지 버티게 카운터 한도를 올린 설정 (보통은 2웨이브에서 진다)
func _long_cfg() -> MatchConfig:
	var c := TestSim.config(7, true)
	c.facility_bonus = [100, 0]
	return c


## 판 한 프레임(4턴) + 그림자 step — 판 화면이 하는 것과 같다. bot이면 판에 봇 명령을 넣는다
func _frame(d: LockstepDriver, k: RetryKeeper, budget: int = BIG, bot: bool = false) -> int:
	if bot:
		for c in PartnerBot.commands(d.sim.state, d.sim.defs, 0):
			d.submit(c)
	d.advance(0.2)
	return k.step(d.recording, d.turn, d.sim.state.wave.number, budget)


## 녹화를 처음부터 돌려 웨이브 w가 처음 시작된 턴 경계 (실행한 턴 수). limit까지 못 가면 −1
func _turn_of_wave(rec: Recording, w: int, limit: int) -> int:
	var sim := Simulation.new()
	sim.init(rec.config, TestSim.defs())
	var ev := []
	var t := 0
	while sim.state.wave.number < w:
		if t >= limit:
			return -1
		LockstepDriver.execute_turn(sim, rec.commands_for(t), ev)
		ev.clear()
		t += 1
	return t


## 녹화 t턴까지의 처치 수
func _kills(rec: Recording, t: int) -> int:
	var sim := Simulation.new()
	sim.init(rec.config, TestSim.defs())
	var ev := []
	var n := 0
	for i in t:
		LockstepDriver.execute_turn(sim, rec.commands_for(i), ev)
		for e in ev:
			if e["type"] == SimConst.Ev.ENEMY_KILLED:
				n += 1
		ev.clear()
	return n


func test_target_is_wave_after_last_cleared_boss() -> void:
	var k := RetryKeeper.new(TestSim.config(7, true), TestSim.defs(), TestSim.defs().rules.boss_waves)
	assert_eq(TestSim.defs().rules.boss_waves, [10, 20, 30, 40, 50])
	for pair in [[1, 0], [10, 0], [11, 11], [19, 11], [20, 11], [21, 21], [41, 41], [50, 41]]:
		assert_eq(k.target(pair[0]), pair[1], "진짜 판 %d웨이브" % pair[0])
	var t := RetryKeeper.new(TestSim.config(7, true), TestSim.defs(), BOSSES)
	assert_eq([t.target(1), t.target(2), t.target(3), t.target(9)], [0, 2, 3, 3])


func test_no_goal_or_zero_budget_does_not_move() -> void:
	var d := _driver(TestSim.config(7, true))
	var k := RetryKeeper.new(d.recording.config, TestSim.defs(), BOSSES)
	while d.sim.state.wave.number < 2:
		d.advance(0.2)
	assert_eq(k.step(d.recording, d.turn, 1, BIG), 0, "목표 없음 (보스를 아직 깨지 않음)")
	assert_eq(k.step(d.recording, d.turn, d.sim.state.wave.number, 0), 0, "예산 0")
	assert_eq(k.turn, 0)
	assert_false(k.ready(d.sim.state.wave.number))


func test_never_passes_live_turn_and_budget_cuts_frame() -> void:
	var d := _driver(TestSim.config(7, true))
	var k := RetryKeeper.new(d.recording.config, TestSim.defs(), BOSSES)
	while d.sim.state.wave.number < 2:
		d.advance(0.2)
	assert_eq(k.step(d.recording, 100, 2, BIG), 100, "진짜 판이 실행한 턴까지만")
	assert_eq(k.turn, 100)
	assert_false(k.ready(2))
	var n := k.step(d.recording, d.turn, 2, 1)
	assert_gte(n, 1, "예산이 있으면 적어도 한 턴")
	assert_lt(k.turn, _turn_of_wave(d.recording, 2, d.turn), "예산을 넘으면 그 프레임은 그만둔다")


## 같은 판 증명 (§10-2): 프레임처럼 돌린 그림자가 웨이브 2·3이 시작된 턴 경계에 서고, 그 해시 = 녹화 prefix(T).replay()
func test_stops_at_boundary_follows_target_and_matches_replay() -> void:
	var d := _driver(_long_cfg())
	var k := RetryKeeper.new(d.recording.config, TestSim.defs(), BOSSES)
	var at2 := -1
	var stepped := 0
	while d.sim.state.outcome == SimConst.Outcome.NONE:
		stepped += _frame(d, k)
		if d.sim.state.wave.number == 2 and k.ready(2):
			at2 = k.turn
	var w: int = d.sim.state.wave.number
	assert_gte(w, 3, "빈 판이 3웨이브까지 간다 (설정 확인)")
	var t2 := _turn_of_wave(d.recording, 2, d.turn)
	var t3 := _turn_of_wave(d.recording, 3, d.turn)
	assert_eq(at2, t2, "2웨이브가 막 시작된 턴 경계")
	assert_eq(k.turn, t3, "목표가 3으로 올라 이어 돌았다")
	assert_eq(stepped, t3, "처음부터 다시 돌리지 않았다")
	assert_true(k.ready(w))
	assert_false(k.dead_end())
	assert_eq(k.wave(), 3)
	assert_eq(k.sim.compute_hash(), d.recording.prefix(t3).replay(TestSim.defs()).compute_hash(), "그림자 = 잘라 재생한 판")
	assert_ne(k.sim.compute_hash(), d.recording.prefix(t3 - 1).replay(TestSim.defs()).compute_hash())


func test_kills_counted_like_live() -> void:
	var d := _driver(TestSim.config(7, true))
	var k := RetryKeeper.new(d.recording.config, TestSim.defs(), BOSSES)
	while d.sim.state.wave.number < 3:
		_frame(d, k, BIG, true)
	var t3 := _turn_of_wave(d.recording, 3, d.turn)
	assert_eq(k.turn, t3)
	assert_gt(k.kills, 0, "봇이 처치했다")
	assert_eq(k.kills, _kills(d.recording, t3))


## §10-3: 이어 둔 드라이버로 명령을 넣고 더 돌린 녹화를 서버처럼 재생하면 같은 판이다. 처치 수를 이어받는다
func test_resume_at_continues_and_verifies() -> void:
	var d := _driver(TestSim.config(7, true))
	var k := RetryKeeper.new(d.recording.config, TestSim.defs(), BOSSES)
	while d.sim.state.wave.number < 3 or d.turn < 1300:
		_frame(d, k, BIG, true)
	var t := k.turn
	var kills0 := k.kills
	var r := LockstepDriver.new()
	r.resume_at(k.sim, d.recording.prefix(t), t, kills0, TestSim.defs(), 0, LocalTransport.new(0), 0)
	assert_eq(r.sim, k.sim, "그림자 Sim을 그대로 쓴다")
	assert_eq([r.turn, r.kills], [t, kills0])
	assert_eq(r.recording.final_turn, t)
	for i in 80:
		for c in PartnerBot.commands(r.sim.state, r.sim.defs, 0):
			r.submit(c)
		r.advance(0.2)
	assert_eq(r.turn, t + 320)
	assert_eq(r.sim.state.outcome, SimConst.Outcome.NONE)
	var dict: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(r.finalize_recording().to_dict())))
	var out := VerifyReplay.run(TestSim.defs(), dict)
	assert_false(out.has("error"), str(out))
	assert_eq([out["outcome"], out["wave"], out["turns"], out["final_hash"]],
		[r.sim.state.outcome, r.sim.state.wave.number, r.turn, r.sim.compute_hash()])
	assert_eq(out["final_hash"], r.recording.final_hash)
	assert_eq(r.kills, _kills(Recording.from_dict(dict), r.turn), "처치 수 = 처음부터 센 것")
	# 앞부분은 진짜 판 녹화 그대로, 진 갈래(t부터)는 버렸다
	for row in dict["turns"]:
		if row[0] < t:
			assert_eq(d.recording.inputs_for(row[0], row[1]), PackedInt32Array(row.slice(2)))


## 이어 둔 판이 끝까지 가서 지면 (§10-3): 서버 재생 결과(outcome·wave·final_hash)가 판과 같다
func test_resumed_loss_verifies_to_same_outcome() -> void:
	var d := _driver(TestSim.config(7, true))
	var k := RetryKeeper.new(d.recording.config, TestSim.defs(), [1])
	while d.sim.state.outcome == SimConst.Outcome.NONE:
		_frame(d, k)
	assert_eq(d.sim.state.wave.number, 2, "빈 판은 2웨이브에서 진다")
	assert_true(k.ready(2))
	var t := k.turn
	assert_eq(t, _turn_of_wave(d.recording, 2, d.turn))
	var r := LockstepDriver.new()
	r.resume_at(k.sim, d.recording.prefix(t), t, k.kills, TestSim.defs(), 0, LocalTransport.new(0), 0)
	var guard := 0
	while r.sim.state.outcome == SimConst.Outcome.NONE and guard < 2000:
		if guard < 20:
			for c in PartnerBot.commands(r.sim.state, r.sim.defs, 0):
				r.submit(c)
		r.advance(0.2)
		guard += 1
	assert_ne(r.sim.state.outcome, SimConst.Outcome.NONE, "이어 둔 판도 진다")
	var dict: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(r.finalize_recording().to_dict())))
	var out := VerifyReplay.run(TestSim.defs(), dict)
	assert_false(out.has("error"), str(out))
	assert_eq([out["outcome"], out["wave"], out["fast_boss_kills"], out["final_hash"]],
		[r.sim.state.outcome, r.sim.state.wave.number, r.sim.state.fast_boss_kills, r.sim.compute_hash()])
	assert_eq(out["turns"], r.turn, "진 턴에서 멈춘다")
	assert_gt(r.turn, t)
	assert_gt(dict["turns"].filter(func(row: Array) -> bool: return row[0] >= t).size(), 0, "이어 둔 판의 입력이 녹화에")
