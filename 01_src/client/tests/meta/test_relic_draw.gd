extends GutTest
## 구현사항 149 §4: 유물 뽑기 (다이아로 유물 하나 고르게 + 조각 min~max, 9h에서 골드 → 다이아)

var meta: MetaDefs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)


func _rng(s: int = 1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func _ids() -> Array:
	return meta.raw["facilities"].map(func(f: Dictionary) -> String: return f["id"])


func test_draw_data() -> void:
	assert_eq(meta.raw["relic_draw"], {"cost_kind": "diamonds", "cost": 50, "min": 3, "max": 6})
	assert_eq(RelicDraw.price(meta, 10), 500)


func test_short_changes_nothing() -> void:
	p.diamonds = 49
	var before := p.to_dict()
	assert_eq(RelicDraw.draw(p, meta, _rng(), 1), [])
	assert_eq(p.to_dict(), before)
	p.diamonds = 499
	assert_eq(RelicDraw.draw(p, meta, _rng(), 10), [], "10회는 값 × 10이 있어야 (일부만 안 뽑음)")
	assert_eq(RelicDraw.draw(p, meta, _rng(), 3), [], "1·10회만")
	assert_eq(p.diamonds, 499)


func test_draw_one_pays_and_adds_shards() -> void:
	p.diamonds = 80
	p.gold = 1000
	var got := RelicDraw.draw(p, meta, _rng(4), 1)
	assert_eq(got.size(), 1)
	var it: Dictionary = got[0]
	assert_eq(it["kind"], "relic_shards")
	assert_has(_ids(), it["facility_id"])
	assert_between(it["amount"], 3, 6)
	assert_eq(p.diamonds, 30)
	assert_eq(p.gold, 1000, "골드는 안 씀")
	assert_eq(p.shard_count(it["facility_id"]), it["amount"])


func test_draw_ten_sums_and_covers_relics() -> void:
	p.diamonds = 500
	var got := RelicDraw.draw(p, meta, _rng(7), 10)
	assert_eq(got.size(), 10)
	assert_eq(p.diamonds, 0)
	var sums := {}
	for it in got:
		sums[it["facility_id"]] = sums.get(it["facility_id"], 0) + it["amount"]
	for id in sums:
		assert_eq(p.shard_count(id), sums[id])


func test_every_relic_can_come_out() -> void:
	p.diamonds = 50 * 200
	var seen := {}
	for i in 20:
		for it in RelicDraw.draw(p, meta, _rng(100 + i), 10):
			seen[it["facility_id"]] = true
	assert_eq(seen.keys().size(), _ids().size())


func test_gold_cost_kind_still_works() -> void:
	var m := MetaDefs.new(meta.raw.duplicate(true))
	m.raw["relic_draw"]["cost_kind"] = "gold"
	m.raw["relic_draw"]["cost"] = 1000
	p.diamonds = 0
	p.gold = 1200
	assert_eq(RelicDraw.draw(p, m, _rng(), 1).size(), 1)
	assert_eq(p.gold, 200)
