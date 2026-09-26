extends GutTest
## 구현사항 119 §2: 웨이퍼 (판 시작 에너지)

const T0 := 1788220800

var meta: MetaDefs
var p: Profile
var w: Dictionary


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)
	w = meta.raw["wafers"]


func test_meta_initial_values() -> void:
	assert_eq(w["max"], 30)
	assert_eq(w["cost"], 5)
	assert_eq(w["regen_sec"], 360)
	assert_eq(meta.raw["ads"]["daily"]["wafers"], 2)


func test_new_profile_is_full() -> void:
	assert_eq(p.wafers, -1, "아직 쓴 적 없음")
	assert_eq(Wafers.count(p, meta, T0), 30)
	assert_eq(Wafers.next_in(p, meta, T0), 0)
	assert_true(Wafers.can_play(p, meta, T0))


func test_spend_starts_clock_and_regens() -> void:
	assert_true(Wafers.spend(p, meta, T0))
	assert_eq(p.wafers, 25)
	assert_eq(p.wafer_at, T0)
	assert_eq(Wafers.next_in(p, meta, T0), 360)
	assert_eq(Wafers.count(p, meta, T0 + 359), 25)
	assert_eq(Wafers.count(p, meta, T0 + 360), 26)
	assert_eq(Wafers.count(p, meta, T0 + 15 * 60), 27)
	assert_eq(Wafers.next_in(p, meta, T0 + 15 * 60), 180, "나머지 3분은 이어진다")
	assert_eq(p.wafers, 25, "count는 저장을 바꾸지 않음")
	Wafers.sync(p, meta, T0 + 15 * 60)
	assert_eq(p.wafers, 27)
	assert_eq(p.wafer_at, T0 + 12 * 60)


func test_regen_stops_at_max() -> void:
	Wafers.spend(p, meta, T0)
	assert_eq(Wafers.count(p, meta, T0 + 100000), 30)
	Wafers.sync(p, meta, T0 + 100000)
	assert_eq(p.wafer_at, T0 + 100000, "가득이면 시계를 멈춤")
	assert_true(Wafers.spend(p, meta, T0 + 100010))
	assert_eq(Wafers.next_in(p, meta, T0 + 100010), 360, "가득에서 쓰면 그때부터")


func test_spend_fails_when_short() -> void:
	for i in 6:
		assert_true(Wafers.spend(p, meta, T0), str(i))
	assert_eq(p.wafers, 0)
	assert_false(Wafers.can_play(p, meta, T0))
	assert_false(Wafers.spend(p, meta, T0))
	assert_eq(p.wafers, 0, "그대로")
	assert_true(Wafers.can_play(p, meta, T0 + 5 * 360))


func test_clock_backwards_never_loses() -> void:
	Wafers.spend(p, meta, T0)
	assert_eq(Wafers.count(p, meta, T0 - 5000), 25)
	Wafers.sync(p, meta, T0 - 5000)
	assert_eq(p.wafers, 25)


func test_add_over_max_pauses_regen_and_caps() -> void:
	Wafers.spend(p, meta, T0)
	Wafers.add(p, meta, T0, 10)
	assert_eq(p.wafers, 35)
	assert_eq(Wafers.count(p, meta, T0 + 3600), 35, "넘치는 동안 충전 없음")
	assert_eq(Wafers.next_in(p, meta, T0 + 3600), 0)
	Wafers.add(p, meta, T0, 5000)
	assert_eq(p.wafers, w["cap"])


func test_refill_costs_diamonds() -> void:
	p.diamonds = w["refill_diamonds"] - 1
	assert_false(Wafers.refill(p, meta, T0))
	assert_eq(p.diamonds, w["refill_diamonds"] - 1)
	assert_eq(p.wafers, -1, "그대로")
	p.diamonds = w["refill_diamonds"]
	assert_true(Wafers.refill(p, meta, T0))
	assert_eq(p.diamonds, 0)
	assert_eq(p.wafers, 30 + w["refill_amount"])


func test_ad_grants_wafers() -> void:
	Wafers.spend(p, meta, T0)
	assert_eq(Shop.grant_ad(p, meta, TestSim.defs(), "wafers", "d", RandomNumberGenerator.new(), T0), [{"kind": "wafers", "amount": 5}])
	assert_eq(p.wafers, 30)
	Shop.grant_ad(p, meta, TestSim.defs(), "wafers", "d", RandomNumberGenerator.new(), T0)
	assert_eq(p.wafers, 35)
	assert_eq(Shop.grant_ad(p, meta, TestSim.defs(), "wafers", "d", RandomNumberGenerator.new(), T0), [], "하루 2번")


func test_save_round_trip_and_old_save_full() -> void:
	Wafers.spend(p, meta, T0)
	var q := Profile.from_dict(p.to_dict(), meta)
	assert_eq(q.wafers, 25)
	assert_eq(q.wafer_at, T0)
	var d := p.to_dict()
	d.erase("wafers")
	d.erase("wafer_at")
	var old := Profile.from_dict(d, meta)
	assert_eq(old.wafers, -1)
	assert_eq(Wafers.count(old, meta, T0), 30)
