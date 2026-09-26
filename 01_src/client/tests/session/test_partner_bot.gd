extends GutTest
## 구현사항 11 §8: 가짜 동료 봇과 녹화


func _bot_game(turns: int) -> Array:
	var cfg := TestSim.config(321, false)
	cfg.facility_bonus = [50, 50]
	return PartnerBot.play(cfg, TestSim.defs(), turns)


func test_bot_commands_well_formed_and_deterministic() -> void:
	var sim := TestSim.make(5, false)
	var ev := []
	for t in 200:
		var cmds := []
		for p in 2:
			var a := PartnerBot.commands(sim.state, sim.defs, p)
			var b := PartnerBot.commands(sim.state, sim.defs, p)
			assert_eq(a, b, "같은 상태 → 같은 명령")
			assert_lte(a.size(), 1)
			for c in a:
				assert_eq(c.size(), Cmd.SIZE)
				assert_eq(c[1], p)
			cmds.append_array(a)
		LockstepDriver.execute_turn(sim, cmds, ev)
	var placed := sim.state.players[0].tiles.size() + sim.state.players[1].tiles.size()
	assert_gt(placed, 2, "봇이 유닛을 배치한다")


func test_bot_game_recording_replays() -> void:
	var r := _bot_game(1000)
	var rec: Recording = r[0]
	assert_eq(rec.final_turn, 1000)
	assert_eq(rec.replay(TestSim.defs()).compute_hash(), rec.final_hash)
	assert_gt(rec.to_dict()["turns"].size(), 20)


func test_bot_holds_early_waves() -> void:
	var sim: Simulation = _bot_game(1200)[1]
	assert_eq(sim.state.outcome, SimConst.Outcome.NONE, "설비 최대(+50)면 봇 둘이 초반(1분)은 버틴다")


func test_partner_replay_asset_loads() -> void:
	var rec := Recording.load_file(PartnerBot.ASSET_PATH)
	assert_false(rec.config.solo)
	assert_gt(rec.final_turn, 1000)
	assert_eq(rec.data_hash, DataFiles.data_hash(), "데이터가 바뀌면 tools/make_partner_replay.gd로 다시 만든다")
	assert_eq(rec.replay(TestSim.defs()).compute_hash(), rec.final_hash)


## 129 리뷰 I2: 녹화 동료도 남는 코인으로 칩을 뽑고, 칩이 되면 강화
func test_bot_draws_chips_then_upgrades() -> void:
	var sim := TestSim.make()
	var p := sim.state.players[0]
	for i in p.bench.size():
		TestSim.give(sim, 0, "silicon", i)
	for t in sim.defs.map.zone_tiles[0]:
		TestSim.put(sim, 0, "silicon", t)
	p.coins = 100
	assert_eq(PartnerBot.commands(sim.state, sim.defs, 0), [Cmd.make(Cmd.DRAW_CHIPS, 0, 0)], "보관함 가득 → 칩 뽑기")
	p.chips = 50
	assert_eq(PartnerBot.commands(sim.state, sim.defs, 0), [Cmd.make(Cmd.UPGRADE_GRADE, 0, 0, 0)], "칩이 있으면 강화 먼저")
