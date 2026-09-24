extends GutTest
## 구현사항 13 §6: 설비

const ID := "cleanroom_filter"

var meta: MetaDefs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)


func test_facility_acquire_and_level_cost() -> void:
	assert_eq(Facility.cost(meta, ID, 0), {"parts": 5, "gold": 200})
	assert_eq(Facility.cost(meta, ID, 10), {"parts": 15, "gold": 700})
	p.parts = 5
	p.gold = 200
	assert_true(Facility.level_up(p, meta, ID))
	assert_eq([p.facility_level(ID), p.parts, p.gold], [1, 0, 0])


func test_facility_short_rejected() -> void:
	p.parts = 4
	p.gold = 1000
	assert_false(Facility.level_up(p, meta, ID))
	assert_eq([p.facility_level(ID), p.parts, p.gold], [0, 4, 1000])
	assert_false(Facility.level_up(p, meta, "no_such"))


func test_facility_max_level() -> void:
	p.facility_levels[ID] = 50
	p.parts = 9999
	p.gold = 99999
	assert_eq(Facility.cost(meta, ID, 50), {})
	assert_false(Facility.level_up(p, meta, ID))
	assert_eq(p.facility_level(ID), 50)


func test_counter_bonus() -> void:
	assert_eq(Facility.counter_bonus(p, meta), 0)
	p.facility_levels[ID] = 12
	assert_eq(Facility.counter_bonus(p, meta), 12)
