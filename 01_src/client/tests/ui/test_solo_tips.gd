extends GutTest
## 구현사항 344 §4: 혼자 판 팁 규칙 (SoloTips)

var sim: Simulation
var st: MatchState
var defs: Defs


func before_each() -> void:
	sim = TestSim.make(7, true)
	st = sim.state
	defs = sim.defs
	st.players[0].coins = 0
	st.players[0].chips = 0


func _up(t: SoloTips, dt := 0.1) -> String:
	return t.update(st, defs, 0, dt)


func test_upgrade_needs_wave_4_and_coins_to_draw() -> void:
	var t := SoloTips.new([])
	var p := st.players[0]
	st.wave.number = 3
	p.coins = 999
	assert_eq(_up(t), "", "3웨이브")
	st.wave.number = 4
	p.coins = ChipSystem.cost(defs, p) - 1
	assert_eq(_up(t), "", "칩 뽑기 코인 모자람")
	p.coins = ChipSystem.cost(defs, p)
	assert_eq(_up(t), "upgrade")
	assert_eq(t.take_new(), ["upgrade"] as Array[String])
	assert_eq(t.take_new(), [] as Array[String], "한 번만")


func test_upgrade_with_chips_and_not_after_upgrading() -> void:
	var p := st.players[0]
	st.wave.number = 6
	p.chips = defs.rules.grade_upgrade_chip_costs[0][0]
	assert_true(SoloTips.due("upgrade", st, defs, 0), "칩으로 바로 강화")
	p.grade_levels[1] = 1
	assert_false(SoloTips.due("upgrade", st, defs, 0), "이미 강화함")


func test_counter_at_60_percent() -> void:
	st.counter_limit = 100
	for i in 59:
		TestSim.add_enemy(sim, "basic", 0, i * 50)
	assert_false(SoloTips.due("counter", st, defs, 0))
	TestSim.add_enemy(sim, "basic", 0, 3000)
	assert_true(SoloTips.due("counter", st, defs, 0))
	var t := SoloTips.new(["upgrade"])
	assert_eq(_up(t), "counter")


func test_shows_six_seconds_then_never_again() -> void:
	var t := SoloTips.new([])
	st.wave.number = 4
	st.players[0].coins = 999
	assert_eq(_up(t), "upgrade")
	assert_eq(_up(t, 5.8), "upgrade")
	assert_eq(_up(t, 0.1), "upgrade", "5.9초")
	assert_eq(_up(t), "", "6초")
	assert_eq(_up(t), "", "본 팁은 다시 없음")
	assert_true(t.pending(), "카운터가 남음")


func test_close_and_seen_list() -> void:
	var t := SoloTips.new(["counter", 3, "counter"])
	assert_true(t.pending())
	st.wave.number = 4
	st.players[0].coins = 999
	assert_eq(_up(t), "upgrade")
	t.close()
	assert_eq(t.current, "")
	assert_false(t.pending(), "둘 다 봄")
	assert_false(SoloTips.new(["upgrade", "counter"]).pending())


func test_nothing_after_outcome() -> void:
	var t := SoloTips.new([])
	st.wave.number = 4
	st.players[0].coins = 999
	st.outcome = SimConst.Outcome.LOSE_COUNTER
	assert_eq(_up(t), "")
	assert_eq(t.take_new(), [] as Array[String])


func test_profile_keeps_tips_seen() -> void:
	var meta := MetaDefs.load_default()
	var p := Profile.new_from(meta)
	assert_eq(p.settings["tips_seen"], [])
	p.settings["tips_seen"] = ["upgrade"]
	var q := Profile.from_dict(p.to_dict(), meta)
	assert_eq(q.settings["tips_seen"], ["upgrade"])
	var bad := Profile.from_dict({"settings": {"tips_seen": ["counter", 5, "counter"]}}, meta)
	assert_eq(bad.settings["tips_seen"], ["counter"], "글자 id만, 한 번씩")
	assert_eq(Profile.from_dict({"settings": {"tips_seen": "x"}}, meta).settings["tips_seen"], [])
