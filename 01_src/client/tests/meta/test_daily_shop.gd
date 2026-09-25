extends GutTest
## 구현사항 85 §3: 일일 상점 규칙

## 2026-09-25 00:00 UTC = 날짜 번호 20721
const D0 := 20721 * 86400
const KST := 32400

var meta: MetaDefs
var defs: Defs
var p: Profile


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
	var want := {20721: ["gold", "germanium", "substrate", "transistor", "psu"],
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
	assert_eq(p.daily, {"day": "2026-09-25", "bought": [0]})
	assert_eq(DailyShop.buy(p, meta, defs, D0 + 100, 0, 0), [], "같은 날 두 번")
	assert_eq(p.card_count("gold"), 5)
	var next := DailyShop.buy(p, meta, defs, D0 + 86400, 0, 0)
	assert_eq(next, [{"kind": "cards", "amount": 5, "unit_id": "indium"}], "다음 날 새 품목")
	assert_eq(p.daily, {"day": "2026-09-26", "bought": [0]}, "날 바뀌면 산 칸 비움")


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
	p.daily = {"day": "2026-09-24", "bought": [0, 1]}
	assert_true(DailyShop.can_buy(p, meta, "2026-09-25", 0))
	assert_false(DailyShop.can_buy(p, meta, "2026-09-24", 0))
