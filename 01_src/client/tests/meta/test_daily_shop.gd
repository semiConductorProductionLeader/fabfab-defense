extends GutTest
## 구현사항 85 §3: 일일 상점 규칙

## 2026-09-25 00:00 UTC = 날짜 번호 20721
const D0 := 20721 * 86400
const KST := 32400

var meta: MetaDefs
var defs: Defs
var p: Profile
## 221 §2 확인 표 (날짜 20721, 칸 0~5 — 코어 칸 ""). 서버 MetaRulesTest와 같은 값
const REFRESH_1 := ["gold", "indium", "silicon_wafer", "ic", "cpu", ""]  # 309: 유닛 34종으로 바뀜
const REFRESH_2 := ["gold", "gold", "doping", "ic", "psu", ""]


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)


func test_day_index_and_seconds_left() -> void:
	assert_eq(DailyShop.day_index(D0, 0), 20721)
	assert_eq(DailyShop.day_index(D0 - 1, 0), 20720)
	assert_eq(DailyShop.day_index(D0 - KST, KST), 20721, "KST 자정 = UTC 15시 전날")
	assert_eq(DailyShop.seconds_left(D0, 0), 86400)
	assert_eq(DailyShop.seconds_left(D0 + 86399, 0), 1)
	assert_eq(DailyShop.seconds_left(D0 - KST + 3600, KST), 86400 - 3600)


## §3 확인 표 — 서버 MetaRulesTest와 같은 값
func test_pick_reference_table() -> void:
	var want := {20721: ["gold", "germanium", "substrate", "transistor", "ssd"],  # 309: 유닛 34종
		20722: ["indium", "tungsten", "doping", "ic", "psu"]}
	for day: int in want:
		var got := []
		for o in DailyShop.offers(meta, defs, day):
			if o["kind"] == "cards":
				got.append(o["unit_id"])
		assert_eq(got, want[day], "날짜 %d" % day)


func test_pick_stays_in_range_and_varies() -> void:
	var seen := {}
	for day in range(20000, 20100):
		var i := DailyShop.pick(day, 1, 6)
		assert_between(i, 0, 5)
		seen[i] = true
	assert_eq(seen.size(), 6, "100일이면 여섯 유닛이 다 나온다")


func test_offers_shape() -> void:
	var os := DailyShop.offers(meta, defs, 20721)
	assert_eq(os.size(), 6)
	assert_eq(os[0]["cost_kind"], "free")
	assert_eq(os[5]["kind"], "cores")
	assert_false(os[5].has("unit_id"))
	for i in 5:
		var u: UnitDef = defs.unit_by_id[os[i]["unit_id"]]
		assert_eq(u.grade, os[i]["grade"], "등급 풀")
		assert_eq(os[i]["slot"], i)


func test_free_slot_once_a_day() -> void:
	var items := DailyShop.buy(p, meta, defs, D0, 0, 0)
	assert_eq(items, [{"kind": "cards", "amount": 5, "unit_id": "gold"}])
	assert_eq(p.card_count("gold"), 5)
	assert_eq(p.gold, 500, "무료")
	assert_eq(p.daily, {"day": "2026-09-25", "bought": [0], "refresh": 0})
	assert_eq(DailyShop.buy(p, meta, defs, D0 + 100, 0, 0), [], "같은 날 두 번")
	assert_eq(p.card_count("gold"), 5)
	var next := DailyShop.buy(p, meta, defs, D0 + 86400, 0, 0)
	assert_eq(next, [{"kind": "cards", "amount": 5, "unit_id": "indium"}], "다음 날 새 품목")
	assert_eq(p.daily, {"day": "2026-09-26", "bought": [0], "refresh": 0}, "날 바뀌면 산 칸 비움")


func test_gold_and_diamond_slots() -> void:
	p.gold = 1000
	assert_eq(DailyShop.buy(p, meta, defs, D0, 0, 1), [{"kind": "cards", "amount": 10, "unit_id": "germanium"}])
	assert_eq(p.gold, 750)
	assert_eq(DailyShop.buy(p, meta, defs, D0, 0, 5), [{"kind": "cores", "amount": 1}])
	assert_eq(p.diamonds, 0)
	assert_eq(p.cores, 1)
	assert_eq(p.daily["bought"], [1, 5])


func test_not_enough_changes_nothing() -> void:
	p.gold = 399
	var before := p.to_dict()
	assert_false(DailyShop.can_buy(p, meta, "2026-09-25", 2))
	assert_eq(DailyShop.buy(p, meta, defs, D0, 0, 2), [])
	assert_eq(p.to_dict(), before)
	p.diamonds = 99
	assert_eq(DailyShop.buy(p, meta, defs, D0, 0, 5), [])


func test_bad_slot_denied() -> void:
	var before := p.to_dict()
	for s in [-1, 6, 99]:
		assert_false(DailyShop.can_buy(p, meta, "2026-09-25", s))
		assert_eq(DailyShop.buy(p, meta, defs, D0, 0, s), [])
	assert_eq(p.to_dict(), before)


func test_bought_on_other_day_does_not_block() -> void:
	p.daily = {"day": "2026-09-24", "bought": [0, 1], "refresh": 0}
	assert_true(DailyShop.can_buy(p, meta, "2026-09-25", 0))
	assert_false(DailyShop.can_buy(p, meta, "2026-09-24", 0))


# ---- 221: 새로 고침 ----

func _cards(os: Array) -> Array:
	return os.map(func(o: Dictionary) -> String: return o.get("unit_id", ""))


## r = 0은 85 확인 표 그대로, r 확인 표 — 서버 MetaRulesTest와 같은 값
func test_pick_with_refresh() -> void:
	assert_eq(DailyShop.pick(20721, 1, 6, 0), DailyShop.pick(20721, 1, 6))
	assert_eq(DailyShop.offers(meta, defs, 20721, 0), DailyShop.offers(meta, defs, 20721))
	var r0 := _cards(DailyShop.offers(meta, defs, 20721, 0))
	var r1 := _cards(DailyShop.offers(meta, defs, 20721, 1))
	var r2 := _cards(DailyShop.offers(meta, defs, 20721, 2))
	assert_eq(r1[0], r0[0], "무료 칸은 그대로")
	assert_eq(r1[5], "", "코어 칸")
	assert_ne(r1.slice(1, 5), r0.slice(1, 5), "골드 칸이 바뀐다")
	assert_eq(r1, REFRESH_1, "확인 표 r=1")
	assert_eq(r2, REFRESH_2, "확인 표 r=2")


## 221 바뀜 2: 값 없음(다이아 그대로), 하루 최대 = 무료 1 + 광고 ads.daily.shop_refresh 2 = 3
func test_refresh_limit_no_cost() -> void:
	var key := "2026-09-25"
	p.diamonds = 60
	assert_eq([DailyShop.refresh_free(meta), DailyShop.refresh_ads(meta), DailyShop.refresh_max(meta)], [1, 2, 3])
	for k in 3:
		assert_true(DailyShop.can_refresh(p, meta, key))
		assert_true(DailyShop.refresh(p, meta, D0, 0))
		assert_eq([p.diamonds, DailyShop.refresh_count(p, key)], [60, k + 1], "다이아를 쓰지 않는다")
	var before := p.to_dict()
	assert_false(DailyShop.can_refresh(p, meta, key))
	assert_false(DailyShop.refresh(p, meta, D0, 0), "하루 최대")
	assert_eq(p.to_dict(), before)
	assert_eq(DailyShop.refresh_count(p, "2026-09-26"), 0, "날 바뀌면 0")
	assert_true(DailyShop.refresh(p, meta, D0 + 86400, 0), "다음 날 다시")
	assert_eq(p.daily, {"day": "2026-09-26", "bought": [], "refresh": 1})


## 다이아가 0이어도 새로 고친다. 첫 번째는 무료 차례(광고 아님), 그 뒤 광고 차례.
## 광고 쪽 규칙: Shop.ad_available·LobbyModel.ad_left가 같은 횟수를 본다
func test_refresh_zero_diamonds_and_ad_rules() -> void:
	var key := "2026-09-25"
	p.diamonds = 0
	assert_true(DailyShop.next_refresh_free(p, meta, key))
	assert_false(DailyShop.can_refresh_ad(p, meta, key))
	assert_false(Shop.ad_available(p, meta, DailyShop.AD_KIND, key), "무료 차례엔 광고 없음")
	assert_eq(LobbyModel.ad_left(p, meta, DailyShop.AD_KIND, key), 2)
	assert_true(DailyShop.refresh(p, meta, D0, 0))
	assert_false(DailyShop.next_refresh_free(p, meta, key))
	assert_true(Shop.ad_available(p, meta, DailyShop.AD_KIND, key))
	assert_eq(LobbyModel.ad_left(p, meta, DailyShop.AD_KIND, key), 2)
	assert_true(DailyShop.refresh(p, meta, D0, 0))
	assert_eq(LobbyModel.ad_left(p, meta, DailyShop.AD_KIND, key), 1)
	p.daily["refresh"] = 3
	assert_false(Shop.ad_available(p, meta, DailyShop.AD_KIND, key))
	assert_eq(LobbyModel.ad_left(p, meta, DailyShop.AD_KIND, key), 0)
	var before := p.to_dict()
	var rng := RandomNumberGenerator.new()
	assert_eq(Shop.grant_ad(p, meta, defs, DailyShop.AD_KIND, key, rng), [], "grant_ad로는 새로 고치지 않는다")
	p.daily["refresh"] = 0
	assert_eq(Shop.grant_ad(p, meta, defs, DailyShop.AD_KIND, key, rng), [])
	p.daily["refresh"] = 3
	assert_eq(p.to_dict(), before, "광고 횟수 표(ads.counts)에도 안 남는다")


## 골드 칸 산 표시만 지운다 — 무료·코어 칸은 하루 한 번 그대로. 새로 고친 뒤 사면 새 품목
func test_refresh_clears_gold_slots_only() -> void:
	p.gold = 5000
	p.diamonds = 200
	for s in [0, 1, 2, 5]:
		assert_false(DailyShop.buy(p, meta, defs, D0, 0, s).is_empty())
	assert_true(DailyShop.refresh(p, meta, D0, 0))
	assert_eq(p.daily["bought"], [0, 5])
	assert_false(DailyShop.can_buy(p, meta, "2026-09-25", 0), "무료 칸 다시 못 받음")
	assert_false(DailyShop.can_buy(p, meta, "2026-09-25", 5), "코어 칸 다시 못 삼")
	var got := DailyShop.buy(p, meta, defs, D0, 0, 1)
	assert_eq(got[0]["unit_id"], REFRESH_1[1], "새 품목")
