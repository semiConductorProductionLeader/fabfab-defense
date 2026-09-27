extends GutTest
## 구현사항 13 §6, 149 §2·§3, 151 §2: 유물 (코드 이름 facility). 비용 = 그 유물의 조각 + 골드

const ID := "cleanroom_filter"

var meta: MetaDefs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)


## 226: 웨이퍼 이송 로봇만 최대 5 (레벨마다 보관함 +1칸)
func test_seven_relics_max_50() -> void:
	var ids := []
	for f in meta.raw["facilities"]:
		ids.append(f["id"])
		assert_eq(f["max_level"], 5 if f["id"] == "wafer_cassette" else 50, f["id"])
	assert_eq(ids, ["cleanroom_filter", "chiller", "probe_card", "ion_implanter", "etch_chamber", "wafer_cassette", "gold_wire"])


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
	assert_eq(Facility.cost(meta, "gold_wire", 50), {}, "골드 와이어 최대 50 (151)")
	assert_eq(Facility.cost(meta, "gold_wire", 49), {"shards": 54, "gold": 2650})


func test_counter_bonus() -> void:
	assert_eq(Facility.counter_bonus(p, meta), 0)
	p.facility_levels[ID] = 12
	p.facility_levels["gold_wire"] = 5
	assert_eq(Facility.counter_bonus(p, meta), 3, "5레벨마다 +1 올림 (151 §2), 골드 와이어는 무관")
	p.facility_levels[ID] = 1
	assert_eq(Facility.counter_bonus(p, meta), 1, "1레벨부터 +1")
	p.facility_levels[ID] = 50
	assert_eq(Facility.counter_bonus(p, meta), 10)


func test_gold_bonus_bp() -> void:
	assert_eq(Facility.gold_bp(p, meta), 0)
	p.facility_levels["gold_wire"] = 3
	p.facility_levels["probe_card"] = 10
	p.facility_levels[ID] = 7
	assert_eq(Facility.gold_bp(p, meta), 120, "레벨당 0.4%")


func test_no_xp_bonus() -> void:
	for f in meta.raw["facilities"]:
		assert_ne(f["effect"], "xp_bp", "패스 경험치 유물은 없앴다 (151)")
		assert_false(f.has("xp_bp_per_level"))


## 226 §2: 웨이퍼 이송 로봇 비용 20+30L 부품, 1000+1000L 골드, 5레벨 뒤 없음
func test_wafer_robot_five_levels() -> void:
	var id := "wafer_cassette"
	assert_eq(Facility.cost(meta, id, 0), {"shards": 20, "gold": 1000})
	assert_eq(Facility.cost(meta, id, 4), {"shards": 140, "gold": 5000})
	assert_eq(Facility.cost(meta, id, 5), {})
	p.facility_shards[id] = 400
	p.gold = 15000
	for i in 5:
		assert_true(Facility.level_up(p, meta, id))
	assert_eq([p.facility_level(id), p.shard_count(id), p.gold], [5, 0, 0])
	assert_false(Facility.level_up(p, meta, id))
