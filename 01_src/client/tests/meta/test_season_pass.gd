extends GutTest
## 구현사항 13 §8: 시즌 패스

const E := 1788220800
const D := 30 * 86400

var meta: MetaDefs
var defs: Defs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 1
	return r


func test_season_index_and_seconds_left() -> void:
	assert_eq(SeasonPass.season_index(meta, E), 0)
	assert_eq(SeasonPass.season_index(meta, E + 5 * D + 17), 5)
	assert_eq(SeasonPass.season_index(meta, E - 1), -1)
	assert_eq(SeasonPass.seconds_left(meta, E + 100), D - 100)


func test_season_boundary_exact_second() -> void:
	SeasonPass.add_xp(p, meta, E + D - 1, 250)
	SeasonPass.buy_premium(p, meta, E + D - 1)
	assert_eq(p.pass_state["season"], 0)
	assert_eq(SeasonPass.tier(p, meta, E + D - 1), 2)
	assert_true(SeasonPass.has_premium(p, meta, E + D - 1))
	assert_eq(SeasonPass.tier(p, meta, E + D), 0, "경계 초에 새 시즌")
	assert_false(SeasonPass.has_premium(p, meta, E + D))
	assert_eq(p.pass_state["season"], 1)


func test_new_season_resets() -> void:
	SeasonPass.add_xp(p, meta, E, 500)
	p.gold = 0
	SeasonPass.claim(p, meta, defs, E, 1, false, _rng())
	assert_eq(p.pass_state["claimed_free"], [1])
	SeasonPass.refresh(p, meta, E + D)
	assert_eq(p.pass_state, {"season": 1, "xp": 0, "premium": false, "claimed_free": [], "claimed_premium": []})


func test_clock_back_keeps_state() -> void:
	SeasonPass.add_xp(p, meta, E + D, 300)
	SeasonPass.buy_premium(p, meta, E + D)
	assert_true(SeasonPass.has_premium(p, meta, E + D - 5), "시계를 뒤로 돌려도 산 프리미엄은 남는다")
	assert_eq(p.pass_state["season"], 1)
	assert_eq(p.pass_state["xp"], 300)


func test_tier_from_xp_capped() -> void:
	SeasonPass.add_xp(p, meta, E, 99)
	assert_eq(SeasonPass.tier(p, meta, E), 0)
	SeasonPass.add_xp(p, meta, E, 1)
	assert_eq(SeasonPass.tier(p, meta, E), 1)
	SeasonPass.add_xp(p, meta, E, 999999)
	assert_eq(SeasonPass.tier(p, meta, E), 30)


func test_claim_rules() -> void:
	SeasonPass.add_xp(p, meta, E, 200)
	assert_eq(SeasonPass.claim(p, meta, defs, E, 3, false, _rng()), [], "미도달")
	assert_eq(SeasonPass.claim(p, meta, defs, E, 0, false, _rng()), [], "없는 단계")
	var gold0 := p.gold
	assert_eq(SeasonPass.claim(p, meta, defs, E, 1, false, _rng()), [{"kind": "gold", "amount": 200}])
	assert_eq(p.gold, gold0 + 200)
	assert_eq(SeasonPass.claim(p, meta, defs, E, 1, false, _rng()), [], "중복")
	assert_eq(SeasonPass.claim(p, meta, defs, E, 1, true, _rng()), [], "프리미엄 없음")
	SeasonPass.buy_premium(p, meta, E)
	var d0 := p.diamonds
	assert_eq(SeasonPass.claim(p, meta, defs, E, 1, true, _rng()), [{"kind": "diamonds", "amount": 30}])
	assert_eq(p.diamonds, d0 + 30)
	assert_eq(p.pass_state["claimed_premium"], [1])


func test_claim_box_reward_opens_box() -> void:
	SeasonPass.add_xp(p, meta, E, 500)
	var got := SeasonPass.claim(p, meta, defs, E, 5, false, _rng())
	assert_eq(got.size(), 3, "5단계 무료 = 일반 상자 (뽑기 3)")


func test_premium_overrides_on_10_20_30() -> void:
	assert_eq(SeasonPass.reward(meta, 10, true), {"kind": "box", "id": "legendary"})
	assert_eq(SeasonPass.reward(meta, 30, true), {"kind": "box", "id": "legendary"})
	assert_eq(SeasonPass.reward(meta, 5, true), {"kind": "box", "id": "rare"})
	assert_eq(SeasonPass.reward(meta, 6, false), {"kind": "gold", "min": 200, "max": 200})


## 133 §2: 무료 줄 10·20·30단계는 코어 1개 (원래 일반 상자), 다른 단계는 순환 그대로
func test_free_overrides_cores_on_10_20_30() -> void:
	var core := {"kind": "cores", "min": 1, "max": 1}
	for t in [10, 20, 30]:
		assert_eq(SeasonPass.reward(meta, t, false), core, "무료 %d단계" % t)
	assert_eq(SeasonPass.reward(meta, 5, false), {"kind": "box", "id": "normal"}, "5단계는 여전히 일반 상자")
	assert_eq(SeasonPass.reward(meta, 10, true), {"kind": "box", "id": "legendary"}, "프리미엄은 그대로")


func test_max_speed_with_premium() -> void:
	var rules := defs.rules
	assert_eq(SeasonPass.max_speed(p, meta, rules, E), 2)
	SeasonPass.buy_premium(p, meta, E)
	assert_eq(SeasonPass.max_speed(p, meta, rules, E), 4)
	assert_eq(SeasonPass.max_speed(p, meta, rules, E + D), 2, "다음 시즌이면 끝")


## 175 §1: 패스에는 설비 부품이 없다. 부품 자리(4·9·14…단계)는 다이아
func test_pass_has_no_facility_parts() -> void:
	for t in range(1, 31):
		for prem in [false, true]:
			assert_ne(SeasonPass.reward(meta, t, prem)["kind"], "relic_shards", "%d단계 %s" % [t, prem])
	assert_eq(SeasonPass.reward(meta, 4, false), {"kind": "diamonds", "min": 30, "max": 30})
	assert_eq(SeasonPass.reward(meta, 4, true), {"kind": "diamonds", "min": 50, "max": 50})
