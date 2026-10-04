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
	assert_eq(p.pass_state, {"season": 1, "xp": 0, "premium": false, "claimed_free": [], "claimed_premium": [], "bonus_claimed": 0})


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
	assert_eq(SeasonPass.claim(p, meta, defs, E, 1, true, _rng()), [{"kind": "diamonds", "amount": 50}], "185 §2-2: 프리미엄 1단계 다이아 50")
	assert_eq(p.diamonds, d0 + 50)
	assert_eq(p.pass_state["claimed_premium"], [1])


func test_claim_box_reward_opens_box() -> void:
	SeasonPass.add_xp(p, meta, E, 500)
	var got := SeasonPass.claim(p, meta, defs, E, 5, false, _rng())
	assert_eq(got.size(), 4, "5단계 무료 = 일반 상자 (골드 확정 1 + 뽑기 3)")


## 185 §2-2: 프리미엄 30단계를 하나씩 — 10·20 전설 상자, 15 전용 이모트, 30 최종 묶음
func test_premium_track_185() -> void:
	assert_eq((meta.raw["pass"]["premium_cycle"] as Array).size(), 30)
	assert_eq(SeasonPass.reward(meta, 10, true), {"kind": "box", "id": "legendary"})
	assert_eq(SeasonPass.reward(meta, 20, true), {"kind": "box", "id": "legendary"})
	assert_eq(SeasonPass.reward(meta, 5, true), {"kind": "box", "id": "rare"})
	assert_eq(SeasonPass.reward(meta, 12, true), {"kind": "cards", "grade": 3, "count": 1})
	var e15 := SeasonPass.reward(meta, 15, true)
	assert_eq(e15["kind"], "emote")
	assert_eq(e15["id"], "cheer")
	assert_eq(e15["dup"], {"kind": "diamonds", "min": 100, "max": 100})
	var fin := SeasonPass.reward(meta, 30, true)
	assert_eq(fin["kind"], "bundle")
	var items: Array = fin["items"]
	assert_eq(items[0], {"kind": "box", "id": "legendary"})
	assert_eq(items[1], {"kind": "gold", "min": 5000, "max": 5000})
	assert_eq(items[2], {"kind": "diamonds", "min": 150, "max": 150})
	assert_eq(items[3]["kind"], "emote")
	assert_eq(items[3]["id"], "crown")
	assert_eq(SeasonPass.reward(meta, 6, false), {"kind": "gold", "min": 200, "max": 200})


## 133 §2·293 §4: 무료 줄 10·30단계는 전설 카드 4장, 20단계는 코어 1개 (원래 일반 상자), 다른 단계는 순환 그대로
func test_free_overrides_on_10_20_30() -> void:
	var legend := {"kind": "cards", "grade": 4, "count": 4}
	assert_eq(SeasonPass.reward(meta, 10, false), legend, "무료 10단계")
	assert_eq(SeasonPass.reward(meta, 20, false), {"kind": "cores", "min": 1, "max": 1}, "무료 20단계")
	assert_eq(SeasonPass.reward(meta, 30, false), legend, "무료 30단계")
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
	assert_eq(SeasonPass.reward(meta, 4, true), {"kind": "cards", "grade": 4, "count": 3}, "185 §2-2 코어 자리 → 293 §4 전설 카드")
	assert_eq(SeasonPass.reward(meta, 8, true), {"kind": "cores", "min": 1, "max": 1}, "8단계는 코어 그대로")


## 185 §2-1: 무료 줄은 한 칸도 안 바뀐다 (9y 전 값)
func test_free_track_unchanged() -> void:
	var g2 := {"kind": "gold", "min": 200, "max": 200}
	var c3 := {"kind": "cards", "grade": 0, "count": 3}
	var g3 := {"kind": "gold", "min": 300, "max": 300}
	var d3 := {"kind": "diamonds", "min": 30, "max": 30}
	var nb := {"kind": "box", "id": "normal"}
	var core := {"kind": "cores", "min": 1, "max": 1}
	var legend := {"kind": "cards", "grade": 4, "count": 4}
	var cyc := [g2, c3, g3, d3, nb]
	for t in range(1, 31):
		# 293 §4: 10·30단계 코어 자리만 전설 카드로
		var want: Dictionary = (core if t == 20 else legend) if t % 10 == 0 else cyc[(t - 1) % 5]
		assert_eq(SeasonPass.reward(meta, t, false), want, "무료 %d단계" % t)


## 185 §3-1: 이모트 — 처음이면 프로필에, 가졌으면 dup
func test_grant_emote_and_dup() -> void:
	var it := {"kind": "emote", "id": "cheer", "dup": {"kind": "diamonds", "min": 100, "max": 100}}
	var d0 := p.diamonds
	assert_eq(BoxOpener.grant_item(p, meta, defs, it, _rng()), [{"kind": "emote", "id": "cheer"}])
	assert_eq(p.emotes, ["cheer"])
	assert_eq(p.diamonds, d0)
	assert_eq(BoxOpener.grant_item(p, meta, defs, it, _rng()), [{"kind": "diamonds", "amount": 100}], "두 번째는 다이아")
	assert_eq(p.emotes, ["cheer"])
	assert_eq(p.diamonds, d0 + 100)


## 185 §3-2: 묶음 — 안 항목을 차례로, 결과를 이어 붙인다
func test_grant_bundle() -> void:
	var it := {"kind": "bundle", "items": [{"kind": "gold", "min": 5000, "max": 5000}, {"kind": "box", "id": "legendary"},
			{"kind": "emote", "id": "crown", "dup": {"kind": "diamonds", "min": 200, "max": 200}}]}
	var g0 := p.gold
	var got := BoxOpener.grant_item(p, meta, defs, it, _rng())
	assert_eq(got[0], {"kind": "gold", "amount": 5000})
	assert_eq(got[got.size() - 1], {"kind": "emote", "id": "crown"})
	assert_eq(got.size(), 1 + 10 + 1, "골드 1 + 전설 상자(확정 골드·전설 카드·코어·유니크 4 + 뽑기 6) + 이모트 1")
	assert_gte(p.gold, g0 + 5000)
	assert_true(p.emotes.has("crown"))


## 185 §3-1: 30단계 최종 보상을 받으면 전용 이모트가 생긴다
func test_claim_final_bundle() -> void:
	SeasonPass.add_xp(p, meta, E, 3000)
	SeasonPass.buy_premium(p, meta, E)
	var got := SeasonPass.claim(p, meta, defs, E, 30, true, _rng())
	assert_gt(got.size(), 3)
	assert_true(p.emotes.has("crown"))
	assert_eq(SeasonPass.claim(p, meta, defs, E, 15, true, _rng()), [{"kind": "emote", "id": "cheer"}])
	assert_eq(p.emotes, ["crown", "cheer"])


## 리뷰 9: 최종 묶음 안 이모트를 이미 가졌으면 dup 다이아 200 (묶음 다이아 150과 따로)
func test_claim_final_bundle_owned_emote() -> void:
	SeasonPass.add_xp(p, meta, E, 3000)
	SeasonPass.buy_premium(p, meta, E)
	p.emotes = ["crown"]
	var d0 := p.diamonds
	var got := SeasonPass.claim(p, meta, defs, E, 30, true, _rng())
	assert_eq(p.diamonds, d0 + 350)
	assert_eq(p.emotes, ["crown"])
	for it: Dictionary in got:
		assert_ne(it["kind"], "emote")



## 189 §4-1: 모두 받기 — 단계 순서, 같은 단계는 무료 → 프리미엄, 한 칸 받기와 같은 지급
func test_claim_all_order_and_grants() -> void:
	SeasonPass.add_xp(p, meta, E, 350)
	SeasonPass.buy_premium(p, meta, E)
	p.pass_state["claimed_free"] = [2]
	assert_eq(SeasonPass.claimable_count(p, meta, E), 5, "무료 1·3 + 프리미엄 1·2·3")
	var twin := Profile.from_dict(p.to_dict(), meta)
	var got := SeasonPass.claim_all(p, meta, defs, E, _rng())
	# 같은 씨앗·같은 순서(1무 1프 2프 3무 3프)로 한 칸씩 받은 것과 같다
	var r2 := _rng()
	var seq := []
	for t in [1, 2, 3]:
		for prem in [false, true]:
			if not SeasonPass.is_claimed(twin, t, prem):
				seq.append_array(SeasonPass.claim(twin, meta, defs, E, t, prem, r2))
	assert_eq(got, seq)
	assert_eq(p.pass_state["claimed_free"], twin.pass_state["claimed_free"])
	assert_eq(p.pass_state["claimed_premium"], [1, 2, 3])
	assert_eq(SeasonPass.claimable_count(p, meta, E), 0)
	assert_eq(SeasonPass.claim_all(p, meta, defs, E, _rng()), [], "받을 것이 없으면 빈 목록")


func test_claim_all_free_only_without_premium() -> void:
	SeasonPass.add_xp(p, meta, E, 250)
	assert_eq(SeasonPass.claimable_count(p, meta, E), 2)
	var got := SeasonPass.claim_all(p, meta, defs, E, _rng())
	assert_false(got.is_empty())
	assert_eq(p.pass_state["claimed_free"], [1, 2])
	assert_eq(p.pass_state["claimed_premium"], [], "프리미엄 없으면 무료만")


## 219 §2: 30단계 뒤 경험치 500마다 보너스 상자 (최대 30)
func test_bonus_earned_boundaries() -> void:
	SeasonPass.add_xp(p, meta, E, 2999)
	assert_eq(SeasonPass.bonus_earned(p, meta, E), 0, "30단계 전")
	SeasonPass.add_xp(p, meta, E, 1 + 499)
	assert_eq(SeasonPass.bonus_earned(p, meta, E), 0, "3499")
	assert_eq(SeasonPass.bonus_progress(p, meta, E), {"xp": 499, "need": 500})
	SeasonPass.add_xp(p, meta, E, 1)
	assert_eq(SeasonPass.bonus_earned(p, meta, E), 1, "3500")
	assert_eq(SeasonPass.bonus_pending(p, meta, E), 1)
	SeasonPass.add_xp(p, meta, E, 100000)
	assert_eq(SeasonPass.bonus_earned(p, meta, E), 30, "최대 30")
	assert_eq(SeasonPass.bonus_progress(p, meta, E), {"xp": 0, "need": 0}, "최대면 need 0")


func test_claim_all_opens_bonus_after_tiers() -> void:
	SeasonPass.add_xp(p, meta, E, 3000 + 1000)
	var n_tiers := SeasonPass.claimable_count(p, meta, E) - 2
	assert_eq(n_tiers, 30, "무료 30칸 + 보너스 2")
	var got := SeasonPass.claim_all(p, meta, defs, E, _rng())
	assert_eq(p.pass_state["bonus_claimed"], 2)
	assert_eq(SeasonPass.bonus_pending(p, meta, E), 0)
	assert_eq(SeasonPass.claimable_count(p, meta, E), 0)
	assert_gt(got.size(), 30)
	# 보너스만 남았을 때
	SeasonPass.add_xp(p, meta, E, 500)
	var c0 := p.cores
	var d0 := p.diamonds
	var bonus := SeasonPass.claim_all(p, meta, defs, E, _rng())
	assert_eq(bonus.size(), 2, "굴림 2번")
	for it in bonus:
		assert_true(it["kind"] in ["gold", "cards"], "코어·다이아 없음")
	assert_eq([p.cores, p.diamonds], [c0, d0])
	assert_eq(p.pass_state["bonus_claimed"], 3)


func test_bonus_resets_with_season() -> void:
	SeasonPass.add_xp(p, meta, E, 5000)
	SeasonPass.claim_all(p, meta, defs, E, _rng())
	assert_eq(p.pass_state["bonus_claimed"], 4)
	assert_eq(SeasonPass.bonus_pending(p, meta, E + D), 0)
	assert_eq(p.pass_state["bonus_claimed"], 0, "새 시즌")


func test_bonus_absent_in_old_data() -> void:
	var raw: Dictionary = meta.raw.duplicate(true)
	raw["pass"].erase("bonus")
	var m2 := MetaDefs.new(raw)
	SeasonPass.add_xp(p, m2, E, 9000)
	assert_eq(SeasonPass.bonus_earned(p, m2, E), 0)
	p.pass_state["bonus_claimed"] = 5
	assert_eq(SeasonPass.bonus_pending(p, meta, E), 7, "받을 수 = 12 − 5")
