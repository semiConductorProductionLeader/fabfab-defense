extends GutTest
## 구현사항 13 §6, 149 §2·§3: 유물 (코드 이름 facility). 비용 = 그 유물의 조각 + 골드

const ID := "cleanroom_filter"

var meta: MetaDefs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)


func test_three_relics() -> void:
	var ids := []
	for f in meta.raw["facilities"]:
		ids.append(f["id"])
	assert_eq(ids, ["cleanroom_filter", "gold_wire", "probe_card"])


func test_facility_acquire_and_level_cost() -> void:
	assert_eq(Facility.cost(meta, ID, 0), {"shards": 5, "gold": 200})
	assert_eq(Facility.cost(meta, ID, 10), {"shards": 15, "gold": 700})
	p.facility_shards[ID] = 5
	p.gold = 200
	assert_true(Facility.level_up(p, meta, ID))
	assert_eq([p.facility_level(ID), p.shard_count(ID), p.gold], [1, 0, 0])


func test_other_relic_shards_do_not_count() -> void:
	p.facility_shards["gold_wire"] = 99
	p.gold = 1000
	assert_false(Facility.level_up(p, meta, ID))
	assert_eq([p.facility_level(ID), p.shard_count("gold_wire"), p.gold], [0, 99, 1000])


func test_facility_short_rejected() -> void:
	p.facility_shards[ID] = 4
	p.gold = 1000
	assert_false(Facility.level_up(p, meta, ID))
	assert_eq([p.facility_level(ID), p.shard_count(ID), p.gold], [0, 4, 1000])
	assert_false(Facility.level_up(p, meta, "no_such"))


func test_facility_max_level() -> void:
	p.facility_levels[ID] = 50
	p.facility_shards[ID] = 9999
	p.gold = 99999
	assert_eq(Facility.cost(meta, ID, 50), {})
	assert_false(Facility.level_up(p, meta, ID))
	assert_eq(p.facility_level(ID), 50)
	assert_eq(Facility.cost(meta, "gold_wire", 25), {}, "골드 와이어 최대 25")


func test_counter_bonus() -> void:
	assert_eq(Facility.counter_bonus(p, meta), 0)
	p.facility_levels[ID] = 12
	p.facility_levels["gold_wire"] = 5
	assert_eq(Facility.counter_bonus(p, meta), 12, "골드 와이어는 카운터와 무관")


func test_gold_and_xp_bonus_bp() -> void:
	assert_eq([Facility.gold_bp(p, meta), Facility.xp_bp(p, meta)], [0, 0])
	p.facility_levels["gold_wire"] = 3
	p.facility_levels["probe_card"] = 10
	p.facility_levels[ID] = 7
	assert_eq(Facility.gold_bp(p, meta), 600)
	assert_eq(Facility.xp_bp(p, meta), 2000)
