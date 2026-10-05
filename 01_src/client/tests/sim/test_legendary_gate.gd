extends GutTest
## 구현사항 303 §2: 전설 레시피는 rules.legendary_combine_wave(13)웨이브가 시작된 뒤부터.
## 잠긴 명령은 아무것도 바꾸지 않고(해시 그대로) COMBINE_LOCKED 이벤트만 낸다.
## 303 §3: 처치 보상 배율 rules.kill_reward_bp [협동, 혼자] — 나머지는 이월.

const GAMING_PC := 12
const CPU := 6

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _gaming_pc_mats(player: int) -> void:
	for id in ["cpu", "gpu", "ram", "psu"]:
		TestSim.give(sim, player, id)


func _bench_ids(player: int) -> Array:
	var out := []
	for u in sim.state.players[player].bench:
		if u != null:
			out.append(u.def.id)
	return out


func _locked_events() -> Array:
	return sim.state.events.filter(func(e: Dictionary) -> bool: return e["type"] == SimConst.Ev.COMBINE_LOCKED)


func test_rule_is_data_driven() -> void:
	assert_eq(sim.defs.rules.legendary_combine_wave, 13)
	assert_eq(DataFiles.load_raw()["rules"]["legendary_combine_wave"], 13)
	assert_eq(RecipeSystem.unlock_wave(sim.defs, sim.defs.recipes[GAMING_PC]), 13)
	assert_eq(RecipeSystem.unlock_wave(sim.defs, sim.defs.recipes[CPU]), 0, "유니크 이하는 잠기지 않음")


func test_before_wave13_rejected_without_change() -> void:
	_gaming_pc_mats(0)
	sim.state.wave.number = 12
	var before := sim.compute_hash()
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))
	assert_eq(sim.compute_hash(), before, "잠긴 명령은 상태를 바꾸지 않는다")
	assert_eq(_bench_ids(0), ["cpu", "gpu", "ram", "psu"])
	var ev := _locked_events()
	assert_eq(ev.size(), 1)
	assert_eq(ev[0]["player"], 0)
	assert_eq(ev[0]["recipe"], GAMING_PC)
	assert_eq(ev[0]["wave"], 13)


func test_wave0_and_wave1_rejected() -> void:
	_gaming_pc_mats(0)
	for w in [0, 1]:
		sim.state.wave.number = w
		assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)), "웨이브 %d" % w)


func test_from_wave13_allowed() -> void:
	_gaming_pc_mats(0)
	sim.state.wave.number = 13
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))
	assert_eq(_bench_ids(0), ["gaming_pc"])
	assert_true(_locked_events().is_empty())


func test_later_waves_allowed() -> void:
	_gaming_pc_mats(0)
	sim.state.wave.number = 30
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))


func test_non_legendary_not_gated() -> void:
	for id in ["transistor", "ic", "pcb"]:
		TestSim.give(sim, 0, id)
	sim.state.wave.number = 1
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, CPU)), "유니크는 1웨이브에도")


## 한 번에 조합(b = 1, 125)도 같은 잠금 — 하위 조합까지 아무것도 안 함
func test_deep_combine_gated() -> void:
	TestSim.give(sim, 0, "cpu")
	TestSim.give(sim, 0, "gpu")
	TestSim.give(sim, 0, "ram")
	var tiles: Array = sim.defs.map.zone_tiles[0]
	for i in 3:
		TestSim.put(sim, 0, ["resistor", "capacitor", "diode"][i], tiles[i])
	sim.state.wave.number = 12
	var before := sim.compute_hash()
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC, 1)))
	assert_eq(sim.compute_hash(), before)
	assert_eq(_locked_events().size(), 1)
	sim.state.events.clear()
	sim.state.wave.number = 13
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC, 1)))
	assert_eq(_bench_ids(0), ["gaming_pc"])
	assert_true(sim.state.players[0].tiles.is_empty(), "하위 재료(PSU)까지 만들어 썼다")


## 협동: 두 플레이어 모두 같은 규칙, 이어받은 구역도
func test_coop_both_players_and_takeover() -> void:
	_gaming_pc_mats(1)
	sim.state.wave.number = 12
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 1, 1, GAMING_PC)))
	sim.state.players[1].controlled_by = 0  # 이어받기
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 1, GAMING_PC)))
	assert_eq(_locked_events()[1]["player"], 1, "이벤트는 구역 번호")
	sim.state.wave.number = 13
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 1, GAMING_PC)))
	assert_eq(_bench_ids(1), ["gaming_pc"])


func test_solo_gated() -> void:
	sim = TestSim.make(7, true)
	_gaming_pc_mats(0)
	sim.state.wave.number = 12
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))
	sim.state.wave.number = 13
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))


## 잠긴 명령을 보낸 판과 안 보낸 판은 끝 해시가 같다 (재생·서버 검증이 같은 규칙)
func test_rejected_command_is_deterministic_noop() -> void:
	var a := TestSim.make(5, false)
	var b := TestSim.make(5, false)
	for s in [a, b]:
		for id in ["cpu", "gpu", "ram", "psu"]:
			TestSim.give(s, 0, id)
	for t in 400:
		a.step_tick([Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)] if t % 20 == 0 else [])
		b.step_tick([])
	assert_lt(a.state.wave.number, 13)
	assert_eq(a.compute_hash(), b.compute_hash())


## 녹화 재생: 잠긴 명령이 든 녹화도 다시 돌리면 같은 해시 (서버 재생 검증과 같은 길)
func test_recording_with_locked_command_replays() -> void:
	var cfg := TestSim.config(9, true)
	var s := Simulation.new()
	s.init(cfg, TestSim.defs())
	var rec := Recording.new()
	rec.config = cfg
	var ev := []
	for t in 300:
		var cmds := []
		if t % 30 == 0:
			cmds.append(Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC))
			rec.add(t, 0, cmds[0])
		LockstepDriver.execute_turn(s, cmds, ev)
		ev.clear()
	rec.final_turn = 300
	rec.final_hash = s.compute_hash()
	assert_eq(rec.replay(TestSim.defs()).compute_hash(), rec.final_hash)


## 바뀐 웨이브 수로 데이터만 바꿔도 따른다 (데이터 주도)
func test_wave_from_rules() -> void:
	var raw := DataFiles.load_raw()
	raw["rules"]["legendary_combine_wave"] = 5
	var d := DefsLoader.build(raw)
	var s := Simulation.new()
	s.init(TestSim.config(), d)
	for id in ["cpu", "gpu", "ram", "psu"]:
		var u := s.state.new_unit(d.unit_by_id[id], 0)
		s.state.players[0].bench[s.state.players[0].first_empty_bench()] = u
	s.state.wave.number = 4
	assert_false(CommandApplier.apply(s.state, d, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))
	s.state.wave.number = 5
	assert_true(CommandApplier.apply(s.state, d, Cmd.make(Cmd.COMBINE, 0, 0, GAMING_PC)))


# ── 처치 보상 배율 (303 §3) ─────────────────────────

func test_kill_reward_bp_set_per_mode() -> void:
	var r := sim.defs.rules
	assert_eq(sim.state.players[0].kill_bp, r.kill_reward_bp[0])
	assert_eq(sim.state.players[1].kill_bp, r.kill_reward_bp[0])
	var solo := TestSim.make(7, true)
	assert_eq(solo.state.players[0].kill_bp, r.kill_reward_bp[1])


func test_kill_reward_carry_is_exact() -> void:
	var p := PlayerState.new()
	p.controlled_by = 0
	p.kill_bp = 15000
	var total := 0
	for i in 4:
		total += EconomySystem.pay(p, 1)
	assert_eq(total, 6, "1 × 1.5 × 4 = 6 (이월)")
	assert_eq(p.coins, 6)
	assert_eq(p.kill_carry, 0)
	var nobody := PlayerState.new()
	nobody.controlled_by = -1
	nobody.kill_bp = 20000
	assert_eq(EconomySystem.pay(nobody, 5), 0, "조작하지 않는 구역은 받지 않는다")


func test_solo_kill_pays_player0_only() -> void:
	var s := TestSim.make(7, true)
	var p0 := s.state.players[0]
	var c0 := p0.coins
	var e := TestSim.add_enemy(s, "basic", 0, 0, 0)
	EconomySystem.cleanup_kills(s.state, s.defs)
	var want: int = e.def.reward * int(s.defs.rules.kill_reward_bp[1]) / SimConst.BP
	assert_eq(p0.coins - c0, want)
	assert_eq(s.state.players[1].coins, 0)
	var ev: Array = s.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.ENEMY_KILLED)
	assert_eq(ev[0]["reward"], want, "처치 숫자 = 플레이어 0이 받은 코인")


func test_coop_kill_pays_both() -> void:
	var c := [sim.state.players[0].coins, sim.state.players[1].coins]
	var e := TestSim.add_enemy(sim, "basic", 0, 0, 0)
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	var bp: int = sim.defs.rules.kill_reward_bp[0]
	for i in 2:
		var p := sim.state.players[i]
		assert_eq(p.coins - c[i], (e.def.reward * bp) / SimConst.BP)
