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
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.WIN, 50, 5)), {"gold": 1300, "xp": 110}, "211 §5: 골드 식 그대로 (10 × 50 + 300 + 100 × 5), 경험치 2 × 50 + 10")
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.WIN, 50)), {"gold": 800, "xp": 110})
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.LOSE_COUNTER, 12, 0, 1)), {"gold": 180, "xp": 24})
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.LOSE_BOSS_TIMEOUT, 20, 2)), {"gold": 400, "xp": 40}, "211 §5: 경험치 웨이브당 2")
	assert_eq(MatchRewards.compute(meta, _res(SimConst.Outcome.LOSE_COUNTER, 0)), {"gold": 0, "xp": 0})


func test_result_from_state() -> void:
	var sim := TestSim.make(3, true)
	sim.state.wave.number = 7
	sim.state.fast_boss_kills = 1
	sim.state.outcome = SimConst.Outcome.LOSE_COUNTER
	assert_eq(MatchRewards.result_from_state(sim.state), _res(SimConst.Outcome.LOSE_COUNTER, 7, 1, 0))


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
