extends GutTest
## 구현사항 13 §5: 유닛 영구 강화

var meta: MetaDefs
var defs: Defs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)


func _u(id: String) -> UnitDef:
	return defs.unit_by_id[id]


func test_cost_curve_and_grade_multiplier() -> void:
	assert_eq(UnitUpgrade.cost(meta, _u("silicon"), 1), {"gold": 100, "cards": 2, "cores": 0})
	assert_eq(UnitUpgrade.cost(meta, _u("silicon"), 14), {"gold": 5800, "cards": 50, "cores": 0})
	assert_eq(UnitUpgrade.cost(meta, _u("cpu"), 1)["gold"], 200, "유니크 ×2.0")
	assert_eq(UnitUpgrade.cost(meta, _u("server"), 1), {"gold": 300, "cards": 0, "cores": 1})


func test_upgrade_exact_resources_then_zero() -> void:
	p.gold = 100
	p.cards["silicon"] = 2
	assert_true(UnitUpgrade.can_upgrade(p, meta, _u("silicon")))
	assert_true(UnitUpgrade.upgrade(p, meta, _u("silicon")))
	assert_eq([p.gold, p.card_count("silicon"), p.unit_level("silicon")], [0, 0, 2])


func test_upgrade_short_by_one_changes_nothing() -> void:
	p.gold = 99
	p.cards["silicon"] = 2
	assert_false(UnitUpgrade.upgrade(p, meta, _u("silicon")))
	p.gold = 100
	p.cards["silicon"] = 1
	assert_false(UnitUpgrade.can_upgrade(p, meta, _u("silicon")))
	assert_false(UnitUpgrade.upgrade(p, meta, _u("silicon")))
	assert_eq([p.gold, p.card_count("silicon"), p.unit_level("silicon")], [100, 1, 1])


func test_legendary_uses_cores() -> void:
	p.gold = 1000
	p.cards["server"] = 99
	assert_false(UnitUpgrade.upgrade(p, meta, _u("server")), "코어 없음")
	p.cores = 1
	assert_true(UnitUpgrade.upgrade(p, meta, _u("server")))
	assert_eq([p.gold, p.cores, p.card_count("server"), p.unit_level("server")], [700, 0, 99, 2])


func test_max_level_rejected() -> void:
	p.unit_levels["silicon"] = 15
	p.gold = 999999
	p.cards["silicon"] = 999
	assert_eq(UnitUpgrade.cost(meta, _u("silicon"), 15), {})
	assert_false(UnitUpgrade.can_upgrade(p, meta, _u("silicon")))
	assert_false(UnitUpgrade.upgrade(p, meta, _u("silicon")))
	assert_eq(p.unit_level("silicon"), 15)


func test_bonus_lines_reached() -> void:
	var lines := UnitUpgrade.bonus_lines(meta, _u("server"), 6)
	assert_eq(lines.size(), 6)
	assert_eq(lines[0], {"level": 3, "kind": "dmg", "bp": 1000, "reached": true})
	assert_eq(lines[1], {"level": 6, "kind": "power", "bp": 2000, "reached": true})
	assert_eq(lines[3], {"level": 12, "kind": "proc", "bp": 2000, "reached": false})
	assert_eq(UnitUpgrade.bonus_lines(meta, _u("silicon"), 1)[1], {"level": 6, "kind": "dmg", "bp": 1000, "reached": false})
