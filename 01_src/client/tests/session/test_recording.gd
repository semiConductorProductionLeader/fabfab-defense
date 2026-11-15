extends GutTest
## 구현사항 11 §2·§7: 턴 실행과 녹화


func _record_random(turns: int, seed_value: int = 99) -> Array:
	var cfg := TestSim.config(seed_value, false)
	cfg.facility_bonus = [100000, 100000]  # 판이 끝나지 않게
	var sim := Simulation.new()
	sim.init(cfg, TestSim.defs())
	var rec := Recording.new()
	rec.config = cfg
	var rng := DetRng.new(1234, 0)
	var ev := []
	for t in turns:
		var cmds: Array = preload("res://tests/sim/test_determinism_run.gd").random_commands(sim, rng)
		for p in 2:
			var flat := PackedInt32Array()
			for c in cmds:
				if c[1] == p:
					flat.append_array(c)
			rec.add(t, p, flat)
		LockstepDriver.execute_turn(sim, cmds, ev)
	rec.final_turn = turns
	rec.final_hash = sim.compute_hash()
	return [rec, sim]


func test_execute_turn_runs_speed_ticks_commands_on_first() -> void:
	var sim := TestSim.make(5, true)
	assert_eq(sim.state.speed, 1, "211 §2: 기본 배속 1 = 턴마다 2틱")
	var ev := []
	LockstepDriver.execute_turn(sim, [Cmd.make(Cmd.SPIN_SLOT, 0, 0)], ev)
	assert_eq(sim.state.tick, 2)
	assert_eq(sim.state.players[0].spin_count, 1)
	var types := ev.map(func(e: Dictionary) -> int: return e["type"])
	assert_true(types.has(SimConst.Ev.SLOT_RESULT))
	assert_eq(types.find(SimConst.Ev.SLOT_RESULT), 0, "명령 이벤트가 첫 틱에 먼저")


func test_execute_turn_stops_at_outcome() -> void:
	var sim := TestSim.make(5, true)
	sim.state.counter_limit = -1
	var ev := []
	LockstepDriver.execute_turn(sim, [], ev)
	assert_ne(sim.state.outcome, SimConst.Outcome.NONE)
	assert_eq(sim.state.tick, 1)


func test_dict_roundtrip() -> void:
	var rec: Recording = _record_random(50)[0]
	rec.add(3, SimConst.SENDER_SYSTEM, Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	var back := Recording.from_dict(JSON.parse_string(JSON.stringify(rec.to_dict())))
	assert_eq(back.to_dict(), DataFiles.to_ints(JSON.parse_string(JSON.stringify(rec.to_dict()))))
	assert_eq(back.final_hash, rec.final_hash)
	assert_eq(back.config.seed_value, rec.config.seed_value)
	assert_eq(back.inputs_for(3, -1), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))


func test_file_roundtrip() -> void:
	var rec: Recording = _record_random(30)[0]
	var path := "user://test_recording_tmp.json"
	rec.save(path)
	var back := Recording.load_file(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(back.to_dict(), rec.to_dict())


func test_empty_inputs_omitted() -> void:
	var rec := Recording.new()
	rec.config = TestSim.config(1, true)
	rec.add(0, 0, PackedInt32Array())
	rec.add(1, 0, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	assert_eq(rec.to_dict()["turns"].size(), 1)
	assert_eq(rec.inputs_for(0, 0).size(), 0)
	assert_eq(rec.inputs_for(1, 0).size(), 5)


func test_turn_rows_sorted_system_first() -> void:
	var rec := Recording.new()
	rec.config = TestSim.config(1, false)
	rec.add(2, 1, Cmd.make(Cmd.EMOTE, 1, -1, 1))
	rec.add(2, -1, Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	rec.add(1, 0, Cmd.make(Cmd.EMOTE, 0, -1, 0))
	var rows: Array = rec.to_dict()["turns"]
	assert_eq([rows[0][0], rows[1][0], rows[1][1], rows[2][1]], [1, 2, -1, 1])


func test_replay_reproduces_final_hash() -> void:
	var r := _record_random(600)
	var rec: Recording = r[0]
	var sim := rec.replay(TestSim.defs())
	assert_eq(sim.state.tick, (r[1] as Simulation).state.tick)
	assert_eq(sim.compute_hash(), rec.final_hash)


func test_system_commands_preserved() -> void:
	var rec := Recording.new()
	rec.config = TestSim.config(3, false)
	rec.add(1, -1, Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	rec.final_turn = 3
	var sim := rec.replay(TestSim.defs())
	assert_eq(sim.state.players[1].controlled_by, 0)


## 91 §3: 첫 판 슬롯 설정 왕복, 옛 녹화는 false
func test_tutorial_config_roundtrip() -> void:
	var c := TestSim.config(9, true)
	c.tutorial = true
	var d := Recording.config_to_dict(c)
	assert_eq(d["tutorial"], true)
	assert_true(Recording.config_from_dict(JSON.parse_string(JSON.stringify(d))).tutorial)
	d.erase("tutorial")
	assert_false(Recording.config_from_dict(d).tutorial)


## 151 §3: 유물 레벨이 녹화에 담기고, 옛 녹화(없음)는 빈 값
func test_relic_levels_roundtrip() -> void:
	var c := TestSim.config(9, false)
	c.relic_levels = [{"chiller": 4}, {"etch_chamber": 2}]
	var d := Recording.config_to_dict(c)
	var back := Recording.config_from_dict(JSON.parse_string(JSON.stringify(d)))
	assert_eq(int(back.relic_levels[0]["chiller"]), 4)
	assert_eq(int(back.relic_levels[1]["etch_chamber"]), 2)
	d.erase("relic_levels")
	assert_eq(Array(Recording.config_from_dict(d).relic_levels), [{}, {}])


## 339 §4: 턴 t에서 자른 녹화 — 턴 < t인 입력만, 같은 설정·data_hash, final_turn = t. 재생 = 원래 녹화 t턴까지
func test_prefix_keeps_turns_before_cut() -> void:
	var r := _record_random(60)
	var rec: Recording = r[0]
	rec.data_hash = 1234
	rec.add(10, SimConst.SENDER_SYSTEM, Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1))
	var p := rec.prefix(30)
	assert_eq(p.final_turn, 30)
	assert_eq(p.data_hash, 1234)
	assert_eq(p.config, rec.config, "같은 설정")
	var before := 0
	var after := 0
	for t in 60:
		for pl in [SimConst.SENDER_SYSTEM, 0, 1]:
			var want := rec.inputs_for(t, pl) if t < 30 else PackedInt32Array()
			assert_eq(p.inputs_for(t, pl), want, "턴 %d 자리 %d" % [t, pl])
			if rec.inputs_for(t, pl).size() > 0:
				if t < 30:
					before += 1
				else:
					after += 1
	assert_gt(before, 0, "자른 앞에 입력이 있다")
	assert_gt(after, 0, "자른 뒤 입력은 버렸다")
	assert_eq(p.inputs_for(10, SimConst.SENDER_SYSTEM), Cmd.make(Cmd.PLAYER_DISCONNECTED, -1, 1), "시스템 줄도")
	var sim := Simulation.new()
	sim.init(rec.config, TestSim.defs())
	var ev := []
	for t in 30:
		LockstepDriver.execute_turn(sim, rec.commands_for(t), ev)
	assert_eq(p.replay(TestSim.defs()).compute_hash(), sim.compute_hash())
	# 이어 붙이는 입력은 원래 녹화를 건드리지 않는다
	var orig := rec.inputs_for(30, 0)
	var cmd := Cmd.make(Cmd.SPIN_SLOT, 0, 0)
	p.add(30, 0, cmd)
	assert_eq(p.inputs_for(30, 0), cmd)
	assert_eq(rec.inputs_for(30, 0), orig)
