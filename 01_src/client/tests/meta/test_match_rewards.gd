extends GutTest
## 구현사항 13 §9: 판 보상

const E := 1788220800

var meta: MetaDefs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)


func _res(outcome: int, wave: int, fast: int = 0, diff: int = 0) -> Dictionary:
	return {"outcome": outcome, "wave_reached": wave, "fast_boss_kills": fast, "difficulty": diff}


func test_reward_formula() -> void:
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.WIN, 50, 5)), {"gold": 1450, "xp": 110}, "285 §3: 웨이브당 골드 13 (13 × 50 + 300 + 100 × 5), 경험치 2 × 50 + 10")
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.WIN, 50)), {"gold": 950, "xp": 110})
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.LOSE_COUNTER, 12, 0, 1)), {"gold": 234, "xp": 24})
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.LOSE_BOSS_TIMEOUT, 20, 2)), {"gold": 460, "xp": 40}, "211 §5: 경험치 웨이브당 2")
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.LOSE_COUNTER, 0)), {"gold": 0, "xp": 0})


func test_result_from_state() -> void:
	var sim := TestSim.make(3, true)
	sim.state.wave.number = 7
	sim.state.fast_boss_kills = 1
	sim.state.outcome = SimConst.Outcome.LOSE_COUNTER
	var want := _res(SimConst.Outcome.LOSE_COUNTER, 7, 1, 0)
	want["units"] = [[], []]
	assert_eq(MatchRewards.result_from_state(sim.state), want)


func test_apply_doubles_gold_only() -> void:
	var g0 := p.gold
	var got := MatchRewards.apply(p, meta, E, {"gold": 600, "xp": 100}, true)
	assert_eq(got, {"gold": 1200, "xp": 100})
	assert_eq(p.gold, g0 + 1200)


func test_apply_adds_pass_xp() -> void:
	MatchRewards.apply(p, meta, E, {"gold": 10, "xp": 100}, false)
	assert_eq(p.pass_state["xp"], 100)
	assert_eq(SeasonPass.tier(p, meta, E), 1)


## 149 §3: 와이어 본더·프로브 스테이션 보너스 (지급 전 보상값에, 내림)
func test_boosted_by_relics() -> void:
	var r := {"gold": 601, "xp": 99}
	assert_eq(MatchRewards.boosted(p, meta, r), r)
	p.facility_levels["gold_wire"] = 3
	p.facility_levels["probe_card"] = 5
	assert_eq(MatchRewards.boosted(p, meta, r), {"gold": 608, "xp": 99}, "골드만 +1.2%, 경험치 유물은 없앴다 (151)")
	assert_eq(r, {"gold": 601, "xp": 99}, "원본은 그대로")



## 189 §2-1: 하루 첫 판 보너스 — 보상이 있는 판만, 하루 한 번, 날이 바뀌면 다시
func test_first_match_bonus() -> void:
	var r := {"gold": 100, "xp": 60}
	var b := MatchRewards.first_match_bonus(p, meta, "2026-09-27", r)
	assert_eq(b, {"gold": 100, "xp": 130, "bonus_xp": 70}, "211 §5: 첫 판 +70")
	assert_eq(r, {"gold": 100, "xp": 60}, "원본은 그대로")
	assert_eq(p.first_match_day, "2026-09-27")
	assert_eq(MatchRewards.first_match_bonus(p, meta, "2026-09-27", r), {"gold": 100, "xp": 60, "bonus_xp": 0}, "같은 날 두 번째")
	assert_eq(MatchRewards.first_match_bonus(p, meta, "2026-09-28", r)["bonus_xp"], 70, "날이 바뀜")


func test_first_match_bonus_skips_empty_reward() -> void:
	var z := MatchRewards.first_match_bonus(p, meta, "2026-09-27", {"gold": 0, "xp": 0})
	assert_eq(z, {"gold": 0, "xp": 0, "bonus_xp": 0}, "보상 없는 판(이른 포기·협동 나가기)은 안 센다")
	assert_eq(p.first_match_day, "", "날도 쓰지 않는다")


# ── 213 판 보상 카드 ──────────────────────────────

func test_card_count() -> void:
	assert_eq(MatchRewards.card_count(meta, _res(SimConst.Outcome.WIN, 30), true), 20, "213 §2: (12 + 5) × 1.2")
	assert_eq(MatchRewards.card_count(meta, _res(SimConst.Outcome.LOSE_COUNTER, 20), false), 8, "패배 혼자: 0.4 × 20")
	assert_eq(MatchRewards.card_count(meta, _res(SimConst.Outcome.LOSE_COUNTER, 0), true), 0)
	assert_eq(MatchRewards.card_count(meta, _res(SimConst.Outcome.WIN, 30, 0, 1), false), 17, "난이도 배율은 카드에 없다")


func test_card_count_forfeit_uses_cleared_waves() -> void:
	assert_eq(MatchRewards.card_count(meta, _res(SimConst.Outcome.NONE, 11), false, true), 4, "포기: 깬 10웨이브 × 0.4")
	assert_eq(MatchRewards.card_count(meta, _res(SimConst.Outcome.NONE, 5), false, true), 0, "깬 웨이브 5 미만이면 없음 (19 §4)")


func _total(items: Array) -> int:
	var n := 0
	for it in items:
		n += it["amount"]
	return n


func test_pick_cards_merged_no_legend() -> void:
	var defs := DefsLoader.build(DataFiles.load_raw())
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var legend: String = defs.units_by_grade[4][0].id
	var items: Array = MatchRewards.pick_cards(meta, defs, 300, [legend], rng)
	assert_eq(_total(items), 300)
	var seen := {}
	for it in items:
		assert_eq(it["kind"], "cards")
		assert_false(seen.has(it["unit_id"]), "같은 유닛은 합친다")
		seen[it["unit_id"]] = true
		assert_true(defs.unit_by_id[it["unit_id"]].grade < 4, "전설 카드는 나오지 않는다 (쓴 유닛이 전설이어도)")
	assert_eq(MatchRewards.pick_cards(meta, defs, 0, [], rng), [])


## 266 §1: 보상 2배 보너스 카드 = 판 카드 전부(유니크 포함)를 같은 수·순서로 (전설·모르는 id·카드 아닌 것 뺌)
func test_double_cards_copies_all_match_cards() -> void:
	var defs := DefsLoader.build(DataFiles.load_raw())
	var c: String = defs.units_by_grade[0][0].id
	var u: String = defs.units_by_grade[1][0].id
	var r: String = defs.units_by_grade[2][0].id
	var q: String = defs.units_by_grade[3][0].id
	var lg: String = defs.units_by_grade[4][0].id
	var cards := [{"kind": "cards", "amount": 3, "unit_id": r}, {"kind": "cards", "amount": 2, "unit_id": q},
		{"kind": "cards", "amount": 4, "unit_id": c}, {"kind": "cards", "amount": 1, "unit_id": "nope"},
		{"kind": "cards", "amount": 1, "unit_id": lg}, {"kind": "gold", "amount": 200},
		{"kind": "cards", "amount": 1, "unit_id": u}]
	assert_eq(MatchRewards.double_cards(defs, cards), [{"kind": "cards", "amount": 3, "unit_id": r},
		{"kind": "cards", "amount": 2, "unit_id": q}, {"kind": "cards", "amount": 4, "unit_id": c},
		{"kind": "cards", "amount": 1, "unit_id": u}])
	assert_eq(MatchRewards.double_cards(defs, []), [])
	assert_eq(cards.size(), 7, "받은 목록은 그대로")


func test_pick_cards_prefers_used_units() -> void:
	var defs := DefsLoader.build(DataFiles.load_raw())
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var used: String = defs.units_by_grade[2][0].id
	var items: Array = MatchRewards.pick_cards(meta, defs, 1000, [used], rng)
	var mine := 0
	for it in items:
		if it["unit_id"] == used:
			mine = it["amount"]
	assert_between(mine, 550, 700, "60% + 나머지에서 우연히")


func test_first_win_items_once_a_day() -> void:
	var defs := DefsLoader.build(DataFiles.load_raw())
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	assert_eq(MatchRewards.first_win_items(p, meta, defs, false, "2026-09-27", rng), [], "진 판은 없다")
	assert_eq(p.first_win_day, "")
	var g0 := p.gold
	var items: Array = MatchRewards.first_win_items(p, meta, defs, true, "2026-09-27", rng)
	assert_gt(items.size(), 0)
	assert_eq(p.first_win_day, "2026-09-27")
	var cards := 0
	for it in items:
		assert_true(it["kind"] in ["gold", "cards"], "전설·코어 없음")
		if it["kind"] == "cards":
			cards += it["amount"]
			assert_true(defs.unit_by_id[it["unit_id"]].grade <= 2)
	assert_true(p.gold > g0 or cards > 0, "프로필에 지급")
	assert_eq(MatchRewards.first_win_items(p, meta, defs, true, "2026-09-27", rng), [], "같은 날 두 번째 승리는 없다")
	assert_gt(MatchRewards.first_win_items(p, meta, defs, true, "2026-09-28", rng).size(), 0, "다음 날 다시")


func test_result_from_state_has_used_units() -> void:
	var sim := TestSim.make(3, true)
	var defs := sim.defs
	var legend: UnitDef = defs.units_by_grade[4][0]
	var a: UnitDef = defs.units_by_grade[0][0]
	var b: UnitDef = defs.units_by_grade[2][0]
	var p0 := sim.state.players[0]
	p0.bench[0] = sim.state.new_unit(a, 0)
	p0.bench[1] = sim.state.new_unit(a, 0)
	p0.tiles[Vector2i(90, 0)] = sim.state.new_unit(b, 0)
	p0.tiles[Vector2i(91, 0)] = sim.state.new_unit(legend, 0)
	var units: Array = MatchRewards.result_from_state(sim.state)["units"]
	assert_eq(units.size(), SimConst.PLAYER_COUNT)
	var mine: Array = units[0]
	mine.sort()
	var want := [a.id, b.id]
	want.sort()
	assert_eq(mine, want, "배치 + 보관함, 겹치면 하나, 전설 제외")


# ── 웨이브 돌파 보상 (335) ──

func test_milestone_table_shape() -> void:
	var steps := MatchRewards.milestones(meta)
	assert_eq(MatchRewards.step_waves(steps), [5, 10, 15, 20, 25, 30, 35, 40, 45, 50])
	var rules: Dictionary = DataFiles.load_raw()["rules"]
	assert_lte(int(steps.back()["wave"]), int(rules["wave_count"]), "끝 단계는 웨이브 수 안")
	for step: Dictionary in steps:
		assert_false((step["items"] as Array).is_empty())
		for it: Dictionary in step["items"]:
			assert_true(["diamonds", "cores", "cards"].has(it["kind"]), "골드·상자 없음 (335 §1-1)")
			if it["kind"] != "cards":
				assert_eq(it["min"], it["max"], "정해진 수")
		var boss: bool = (rules["boss_waves"] as Array).has(step["wave"])
		assert_eq(MatchRewards.milestone_summary([step])["legend"] > 0, boss, "보스 단계에만 전설 카드 (%d)" % step["wave"])
	assert_eq(MatchRewards.milestone_summary(steps), {"diamonds": 600, "legend": 10, "cards": 21, "cores": 3})


func test_milestone_cleared_pending_next() -> void:
	assert_eq(MatchRewards.cleared(_res(SimConst.Outcome.WIN, 50), false), 50)
	assert_eq(MatchRewards.cleared(_res(SimConst.Outcome.LOSE_COUNTER, 12), false), 11)
	assert_eq(MatchRewards.cleared(_res(SimConst.Outcome.LOSE_BOSS_TIMEOUT, 10), false), 9, "보스에서 지면 그 웨이브는 못 깬 것")
	assert_eq(MatchRewards.cleared(_res(SimConst.Outcome.LOSE_COUNTER, 0), false), 0)
	assert_eq(MatchRewards.cleared(_res(SimConst.Outcome.NONE, 6), true), 5, "포기: 깬 웨이브 5부터")
	assert_eq(MatchRewards.cleared(_res(SimConst.Outcome.NONE, 5), true), 0, "보상 없는 포기")
	assert_eq(MatchRewards.step_waves(MatchRewards.pending_milestones(meta, 0, 4)), [])
	assert_eq(MatchRewards.step_waves(MatchRewards.pending_milestones(meta, 0, 11)), [5, 10])
	assert_eq(MatchRewards.step_waves(MatchRewards.pending_milestones(meta, 10, 11)), [])
	assert_eq(MatchRewards.step_waves(MatchRewards.pending_milestones(meta, 10, 50)), [15, 20, 25, 30, 35, 40, 45, 50])
	assert_eq(MatchRewards.next_milestone(meta, 0)["wave"], 5)
	assert_eq(MatchRewards.next_milestone(meta, 10)["wave"], 15)
	assert_eq(MatchRewards.next_milestone(meta, 12)["wave"], 15)
	assert_eq(MatchRewards.next_milestone(meta, 50), {})
	assert_eq(MatchRewards.step_waves(MatchRewards.steps_for(meta, [10, 5, 7])), [5, 10], "표 순서, 없는 웨이브는 뺀다")
	assert_eq(MatchRewards.milestones_of([{"kind": "gold", "amount": 1}, {"kind": "diamonds", "amount": 40, "milestone": 10},
		{"kind": "cards", "amount": 5, "unit_id": "x", "milestone": 5}, {"kind": "cards", "amount": 1, "unit_id": "y", "milestone": 10}]), [5, 10])


func test_grant_milestones_once() -> void:
	var defs := DefsLoader.build(DataFiles.load_raw())
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var d0 := p.diamonds
	var c0 := p.cores
	assert_eq(MatchRewards.grant_milestones(p, meta, defs, 4, rng), [])
	var got := MatchRewards.grant_milestones(p, meta, defs, 11, rng)
	assert_eq(MatchRewards.milestones_of(got), [5, 10])
	assert_eq(p.milestone_wave, 10)
	assert_eq(p.diamonds, d0 + 60)
	for it: Dictionary in got:
		assert_true(it.has("milestone"))
		if it["kind"] == "cards":
			assert_eq(defs.unit_by_id[it["unit_id"]].grade, 4 if it["milestone"] == 10 else 0)
	assert_eq(MatchRewards.grant_milestones(p, meta, defs, 11, rng), [], "한 번만")
	MatchRewards.grant_milestones(p, meta, defs, 50, rng)
	assert_eq(p.milestone_wave, 50)
	assert_eq(p.diamonds, d0 + 600)
	assert_eq(p.cores, c0 + 3)
	assert_eq(Profile.from_dict(p.to_dict(), meta).milestone_wave, 50, "프로필 왕복")
	assert_eq(Profile.from_dict({"milestone_wave": -4}, meta).milestone_wave, 0)


func test_estimate_predicts_milestones() -> void:
	var e := MatchRewards.estimate(p, meta, "2026-11-14", _res(SimConst.Outcome.LOSE_COUNTER, 21), false, false)
	assert_eq(e["milestones"], [5, 10, 15, 20])
	assert_eq(e["cleared"], 20)
	p.milestone_wave = 20
	assert_eq(MatchRewards.estimate(p, meta, "2026-11-14", _res(SimConst.Outcome.LOSE_COUNTER, 21), false, false)["milestones"], [])
	p.milestone_wave = 0
	assert_eq(MatchRewards.estimate(p, meta, "2026-11-14", _res(SimConst.Outcome.LOSE_COUNTER, 21), false, false, true)["milestones"], [],
		"튜토리얼 판")
	assert_eq(p.milestone_wave, 0, "추정은 프로필을 바꾸지 않는다")
