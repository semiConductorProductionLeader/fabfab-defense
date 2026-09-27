extends GutTest
## 구현사항 37 §5: 서버 재생 검증 (VerifyReplay)


## 봇 둘이 판이 끝날 때까지(또는 turns) 둔 녹화를 JSON으로 왕복한 dict와 실제 판
func _bot_game(turns: int) -> Array:
	var cfg := TestSim.config(20260925, false)
	var r := PartnerBot.play(cfg, TestSim.defs(), turns)
	var rec: Recording = r[0]
	var d: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(rec.to_dict())))
	return [d, r[1]]


func test_replay_matches_live_game() -> void:
	var r := _bot_game(400)
	var d: Dictionary = r[0]
	var sim: Simulation = r[1]
	var out := VerifyReplay.run(TestSim.defs(), d)
	assert_false(out.has("error"), str(out))
	assert_eq(out["outcome"], sim.state.outcome)
	assert_eq(out["wave"], sim.state.wave.number)
	assert_eq(out["fast_boss_kills"], sim.state.fast_boss_kills)
	assert_eq(out["turns"], 400)
	assert_eq(out["final_hash"], sim.compute_hash())
	assert_eq(out["units"], MatchRewards.used_units(sim.state), "213 §3: 자리별 쓴 유닛")
	assert_gt(out["units"][0].size() + out["units"][1].size(), 0, "봇이 유닛을 뽑았다")


func test_stops_at_outcome() -> void:
	var cfg := TestSim.config(5, true)
	var rec := Recording.new()
	rec.config = cfg
	rec.final_turn = 100000
	var sim := Simulation.new()
	sim.init(cfg, TestSim.defs())
	var d: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(rec.to_dict())))
	var out := VerifyReplay.run(TestSim.defs(), d)
	# 아무것도 안 하면 결국 진다. 진 턴에서 멈춘다
	assert_ne(out["outcome"], SimConst.Outcome.NONE)
	assert_lt(out["turns"], 100000)


func test_changed_input_changes_result() -> void:
	var d: Dictionary = _bot_game(400)[0]
	var base := VerifyReplay.run(TestSim.defs(), d)
	(d["turns"] as Array).pop_back()
	var out := VerifyReplay.run(TestSim.defs(), d)
	assert_ne(out["final_hash"], base["final_hash"])


func test_malformed_returns_error() -> void:
	var good: Dictionary = _bot_game(20)[0]
	var cases := {
		"config": func(d: Dictionary) -> void: d.erase("config"),
		"config.seed_value": func(d: Dictionary) -> void: d["config"]["seed_value"] = "x",
		"config.solo": func(d: Dictionary) -> void: d["config"]["solo"] = 1,
		"config.facility_bonus": func(d: Dictionary) -> void: d["config"]["facility_bonus"] = [1],
		"config.max_speed": func(d: Dictionary) -> void: d["config"]["max_speed"] = [2, 2.5],
		"config.unit_meta_levels": func(d: Dictionary) -> void: d["config"]["unit_meta_levels"] = [{"a": "b"}, {}],
		"config.tutorial": func(d: Dictionary) -> void: d["config"]["tutorial"] = "yes",
		"config.relic_levels": func(d: Dictionary) -> void: d["config"]["relic_levels"] = [{"chiller": "x"}, {}],
		"final_turn": func(d: Dictionary) -> void: d["final_turn"] = -1,
		"turns": func(d: Dictionary) -> void: d["turns"] = [[0, 0, 1, 0, 0]],
	}
	for want in cases:
		var d: Dictionary = good.duplicate(true)
		cases[want].call(d)
		var out := VerifyReplay.run(TestSim.defs(), d)
		assert_eq(out.get("error"), want)


## 91 §3: 첫 판 슬롯 녹화 — 설정이 녹화에 담겨 재생이 같은 규칙을 쓴다
func test_tutorial_recording_replays_tutorial_rule() -> void:
	var outs := []
	for tut in [true, false]:
		var cfg := TestSim.config(5, true)
		cfg.tutorial = tut
		var rec := Recording.new()
		rec.config = cfg
		rec.add(0, 0, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
		rec.final_turn = 3
		var d: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(rec.to_dict())))
		var out := VerifyReplay.run(TestSim.defs(), d)
		assert_false(out.has("error"), str(out))
		outs.append(out["final_hash"])
	assert_ne(outs[0], outs[1], "켠 녹화는 재료 슬롯")


## 151 §3: relic_levels는 없어도 되고(옛 녹화), 모양이 틀리면 거절
func test_relic_levels_optional_and_checked() -> void:
	var good: Dictionary = _bot_game(20)[0]
	var old: Dictionary = good.duplicate(true)
	old["config"].erase("relic_levels")
	assert_false(VerifyReplay.run(TestSim.defs(), old).has("error"))
	for bad in [[{}], "x", [{}, 3], [{1: 2}, {}]]:
		var d: Dictionary = good.duplicate(true)
		d["config"]["relic_levels"] = bad
		assert_eq(VerifyReplay.run(TestSim.defs(), d).get("error"), "config.relic_levels", str(bad))
