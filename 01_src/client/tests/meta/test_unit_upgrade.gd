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
	assert_eq(UnitUpgrade.cost(meta, _u("silicon"), 14), {"gold": 5800, "cards": 130, "cores": 0})
	assert_eq(UnitUpgrade.cost(meta, _u("cpu"), 1)["gold"], 200, "유니크 ×2.0")
	assert_eq(UnitUpgrade.cost(meta, _u("server"), 1), {"gold": 300, "cards": 0, "cores": 1})
	assert_eq(UnitUpgrade.cost(meta, _u("server"), 14)["cores"], 30)


## 131 §2: 카드 수에 등급 배율 (커먼 1.0 · 언커먼 0.9 · 레어 0.75 · 유니크 0.6, 올림)
func test_card_grade_multiplier_rounds_up() -> void:
	assert_eq(UnitUpgrade.cost(meta, _u("alloy"), 14)["cards"], 117, "130 × 0.9")
	assert_eq(UnitUpgrade.cost(meta, _u("transistor"), 14)["cards"], 98, "130 × 0.75 = 97.5 → 98")
	assert_eq(UnitUpgrade.cost(meta, _u("cpu"), 14)["cards"], 78, "130 × 0.6")
	assert_eq(UnitUpgrade.cost(meta, _u("cpu"), 1)["cards"], 2, "2 × 0.6 = 1.2 → 2")
	assert_eq(UnitUpgrade.cost(meta, _u("transistor"), 2)["cards"], 3, "4 × 0.75")


## 131 §1: 15레벨까지 합 — 커먼 카드 592장, 전설 코어 162개
func test_totals_to_max_level() -> void:
	var cards := 0
	var cores := 0
	for lv in range(1, 20):
		cards += UnitUpgrade.cost(meta, _u("silicon"), lv)["cards"]
		cores += UnitUpgrade.cost(meta, _u("server"), lv)["cores"]
	assert_eq(cards, 1827, "161 §1: 1~15 592 + 15~20 1235")
	assert_eq(cores, 395, "162 + 233")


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
	p.unit_levels["silicon"] = 20
	p.gold = 999999
	p.cards["silicon"] = 999
	assert_eq(UnitUpgrade.cost(meta, _u("silicon"), 20), {})
	assert_false(UnitUpgrade.can_upgrade(p, meta, _u("silicon")))
	assert_false(UnitUpgrade.upgrade(p, meta, _u("silicon")))
	assert_eq(p.unit_level("silicon"), 20)


func test_bonus_lines_reached() -> void:
	var lines := UnitUpgrade.bonus_lines(meta, _u("server"), 8)
	assert_eq(lines.size(), 6)
	assert_eq(lines[0], {"level": 4, "kind": "dmg", "bp": 1000, "reached": true})
	# 143 §4: 스킬 해금 자리는 kind "skill"과 그 레벨의 해금 스킬 id
	assert_eq(lines[1], {"level": 8, "kind": "skill", "bp": 0, "reached": true, "skill_id": "server_balance"})
	assert_eq(lines[3], {"level": 16, "kind": "skill", "bp": 0, "reached": false, "skill_id": "server_cloud"})
	var si := UnitUpgrade.bonus_lines(meta, _u("silicon"), 1)
	assert_eq(si[1], {"level": 8, "kind": "skill", "bp": 0, "reached": false, "skill_id": "silicon_refine"})
	assert_eq(si[3], {"level": 16, "kind": "power", "bp": 2000, "reached": false})


## 246 §4-2: 비용 0인 재화는 음수여도 막지 않는다 (서버 MetaRules.lacks와 같음)
func test_negative_balance_blocks_only_needed_currency() -> void:
	p.gold = 100000
	p.cards["silicon"] = 1000
	p.cores = -5
	assert_true(UnitUpgrade.can_upgrade(p, meta, _u("silicon")), "코어 비용 0")
	assert_false(UnitUpgrade.can_upgrade(p, meta, _u("server")), "코어 필요")
	p.gold = -1
	assert_false(UnitUpgrade.can_upgrade(p, meta, _u("silicon")))
	assert_true(UnitUpgrade.lacks(-1, 1))
	assert_false(UnitUpgrade.lacks(-1, 0))
