extends GutTest
## 오늘의 도전 수정자 (구현사항 340 §2·§4, 342 §1): 판 안 규칙 사본에만 효과, 보통 판은 그대로

## 보통 혼자 판 고정 (342 §1-4): 수정자 칸을 더하기 전 코드로 잰 값 — [턴, 웨이브, final_hash, 녹화 JSON 해시].
## 수정자가 없으면 판·녹화가 한 글자도 바뀌지 않는다 (옛 앱 판을 같은 코드로 재생한다)
## 345: 데이터가 바뀌어(유닛 35 — 플레이어마다 유닛별 칸이 늘어 해시가 다름) 다시 적음 — 수정자 없는 판이 그대로라는 뜻은 같다
const SOLO_PIN := [6000, 11, 503554649, 3845948003]


func _solo_cfg(mods: Array = []) -> MatchConfig:
	var c := BalanceBot.config(340, true, 1, 0, [6, 5, 5, 4, 2])
	c.modifiers = PackedStringArray(mods)
	return c


func _sim(mods: Array) -> Simulation:
	var sim := Simulation.new()
	sim.init(_solo_cfg(mods), TestSim.defs())
	return sim


func test_normal_solo_match_unchanged() -> void:
	var r := PartnerBot.play(_solo_cfg(), TestSim.defs(), 6000)
	var rec: Recording = r[0]
	var sim: Simulation = r[1]
	var d := rec.to_dict()
	assert_eq([rec.final_turn, sim.state.wave.number, rec.final_hash, JSON.stringify(d).hash()], SOLO_PIN)
	assert_false((d["config"] as Dictionary).has("modifiers"), "빈 수정자는 녹화에 쓰지 않는다")


func test_no_modifiers_keeps_shared_defs() -> void:
	var defs := TestSim.defs()
	assert_same(_sim([]).defs, defs.for_match(true), "수정자가 없으면 사본을 만들지 않는다")


func test_each_modifier_changes_only_match_copy() -> void:
	var base := TestSim.defs().for_match(true).rules
	var before := base.copy()
	var cases := {
		"rich_start": func(r: RulesDef) -> bool: return r.start_coins == base.start_coins * 3,
		"cheap_slots": func(r: RulesDef) -> bool: return r.slot_cost_step == [base.slot_cost_step[0], base.slot_cost_step[1] / 2],
		"pricey_slots": func(r: RulesDef) -> bool: return r.slot_cost_step == [base.slot_cost_step[0], base.slot_cost_step[1] * 3 / 2],
		"fat_bounty": func(r: RulesDef) -> bool: return r.kill_reward_bp == [base.kill_reward_bp[0], base.kill_reward_bp[1] * 3 / 2],
		"thin_bounty": func(r: RulesDef) -> bool: return r.kill_reward_bp == [base.kill_reward_bp[0], base.kill_reward_bp[1] * 3 / 4],
		"lucky_slots": func(r: RulesDef) -> bool: return r.slot_grade_bp == [5000, 5000],
		"tough_enemies": func(r: RulesDef) -> bool:
			return r.difficulty_hp_bp == [base.difficulty_hp_bp[0] * 5 / 4, base.difficulty_hp_bp[1] * 5 / 4],
		"short_fuse": func(r: RulesDef) -> bool: return r.boss_time_limit_ticks == base.boss_time_limit_ticks - 30 * SimConst.TICKS_PER_SEC,
		"tight_counter": func(r: RulesDef) -> bool: return r.counter_base == base.counter_base - 30,
		"fast_waves": func(r: RulesDef) -> bool: return r.normal_wave_ticks == 40 * SimConst.TICKS_PER_SEC,
	}
	assert_eq(cases.size(), DailyRules.GOOD.size() + DailyRules.BAD.size(), "표의 수정자 모두")
	for id: String in cases:
		var sim := _sim([id])
		assert_true(cases[id].call(sim.defs.rules), id)
		assert_ne(sim.defs.rules, base, id)
		assert_same(sim.defs.map, TestSim.defs().solo_map, "맵 등 나머지는 같은 객체")
	assert_eq(JSON.stringify(_fields(base)), JSON.stringify(_fields(before)), "원본 규칙은 그대로")


func test_effects_reach_match_state() -> void:
	var base := _sim([])
	var rich := _sim(["rich_start", "tight_counter"])
	assert_eq(rich.state.players[0].coins, base.state.players[0].coins * 3, "혼자 두 몫을 받은 뒤 ×3")
	assert_eq(rich.state.counter_limit, base.state.counter_limit - 30)
	var fuse := _sim(["short_fuse", "pricey_slots", "thin_bounty"])
	assert_eq(fuse.state.boss_time_limit_ticks, base.state.boss_time_limit_ticks - 600)
	assert_eq(fuse.state.players[0].slot_step, base.state.players[0].slot_step * 3 / 2)
	assert_eq(fuse.state.players[0].kill_bp, base.state.players[0].kill_bp * 3 / 4)


func test_two_modifiers_combine_and_unknown_is_ignored() -> void:
	var r := _sim(["fat_bounty", "fast_waves", "no_such_rule"]).defs.rules
	var base := TestSim.defs().rules
	assert_eq(r.kill_reward_bp[1], base.kill_reward_bp[1] * 3 / 2)
	assert_eq(r.normal_wave_ticks, base.normal_wave_ticks - 20 * SimConst.TICKS_PER_SEC)


func test_rules_copy_is_deep() -> void:
	var base := TestSim.defs().rules
	var c := base.copy()
	assert_eq(JSON.stringify(_fields(c)), JSON.stringify(_fields(base)))
	c.slot_grade_bp[0] = 1
	assert_ne(base.slot_grade_bp[0], 1, "배열을 나눠 쓰지 않는다")


func test_recording_round_trip_keeps_modifiers() -> void:
	var rec := Recording.new()
	rec.config = _solo_cfg(["lucky_slots", "fast_waves"])
	rec.final_turn = 5
	var d: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(rec.to_dict())))
	assert_eq(d["config"]["modifiers"], ["lucky_slots", "fast_waves"])
	var back := Recording.from_dict(d)
	assert_eq(back.config.modifiers, PackedStringArray(["lucky_slots", "fast_waves"]))
	var cfg := ServerProtocol.config_from(d["config"])
	assert_eq(cfg.modifiers, PackedStringArray(["lucky_slots", "fast_waves"]), "서버 config도 같은 길")


## 같은 녹화를 수정자 있이/없이 재생하면 다른 판 — 효과가 재생에 들어간다
func test_daily_recording_replays_with_modifiers() -> void:
	var r := PartnerBot.play(_solo_cfg(["rich_start", "fast_waves"]), TestSim.defs(), 3000)
	var rec: Recording = r[0]
	var sim: Simulation = r[1]
	var d: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(rec.to_dict())))
	var out := VerifyReplay.run(TestSim.defs(), d)
	assert_false(out.has("error"), str(out))
	assert_eq(out["final_hash"], sim.compute_hash())
	assert_eq(out["wave"], sim.state.wave.number)
	d["config"].erase("modifiers")
	assert_ne(VerifyReplay.run(TestSim.defs(), d)["final_hash"], out["final_hash"])


func test_verify_rejects_bad_modifiers() -> void:
	var rec := Recording.new()
	rec.config = _solo_cfg(["rich_start", "tough_enemies"])
	rec.final_turn = 3
	var good: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify(rec.to_dict())))
	assert_false(VerifyReplay.run(TestSim.defs(), good).has("error"))
	for bad in ["rich_start", ["no_such_rule"], ["rich_start", "rich_start"], [1], ["a", "b", "c", "d", "e"]]:
		var d: Dictionary = good.duplicate(true)
		d["config"]["modifiers"] = bad
		assert_eq(VerifyReplay.run(TestSim.defs(), d).get("error"), "config.modifiers", str(bad))


func _fields(r: RulesDef) -> Dictionary:
	var out := {}
	for p in r.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[p["name"]] = r.get(p["name"])
	return out
