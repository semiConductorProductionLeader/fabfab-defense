extends GutTest
## 구현사항 13 §11: 프로필 → 판 설정

const E := 1788220800

var meta: MetaDefs
var defs: Defs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)


func test_solo_config_from_profile() -> void:
	p.difficulty = 1
	p.facility_levels["cleanroom_filter"] = 7
	p.unit_levels["cpu"] = 9
	SeasonPass.buy_premium(p, meta, E)
	var c := MatchSetup.solo(p, meta, defs, E, 1234)
	assert_true(c.solo)
	assert_eq(c.seed_value, 1234)
	assert_eq(c.difficulty, 1)
	assert_eq(c.facility_bonus[0], 2, "클린룸 7레벨 = +2 (151 §2)")
	assert_eq(c.relic_levels[0], {"cleanroom_filter": 7}, "유물 레벨 사본 (151 §3)")
	assert_eq(c.max_speed[0], 4)
	assert_eq(c.unit_meta_levels[0], {"cpu": 9})
	p.unit_levels["cpu"] = 10
	assert_eq(c.unit_meta_levels[0], {"cpu": 9}, "사본이라 판 도중 바뀌지 않는다")
	var sim := Simulation.new()
	sim.init(c, defs)
	assert_eq(sim.state.counter_limit, 102)
	p.facility_levels["cleanroom_filter"] = 8
	assert_eq(c.relic_levels[0], {"cleanroom_filter": 7}, "사본")
	assert_eq(sim.state.max_speed, 4)


## 344 §2: 튜토리얼 = 혼자 하기 설정 + tutorial, 씨앗 고정
func test_tutorial_is_solo_with_fixed_seed() -> void:
	p.unit_levels["cpu"] = 4
	var c := MatchSetup.tutorial(p, meta, defs, E)
	assert_true(c.solo)
	assert_true(c.tutorial)
	assert_eq(c.seed_value, MatchSetup.TUTORIAL_SEED)
	assert_eq(c.unit_meta_levels[0], {"cpu": 4}, "내 레벨 그대로")
	assert_false(MatchSetup.solo(p, meta, defs, E, 5).tutorial, "보통 혼자 판은 아님")


func test_fake_coop_replaces_local_slot_only() -> void:
	var rec := TestSim.config(99, false)
	rec.facility_bonus = [50, 50]
	rec.max_speed = [2, 2]
	rec.unit_meta_levels = [{"silicon": 3}, {"silicon": 5}]
	rec.relic_levels = [{"chiller": 3}, {"chiller": 9}]
	p.facility_levels["cleanroom_filter"] = 10
	p.unit_levels["cpu"] = 4
	var c := MatchSetup.fake_coop(p, meta, defs, E, rec, 1)
	assert_false(c.solo)
	assert_eq(c.seed_value, 99)
	assert_eq(c.facility_bonus, [50, 2] as Array[int])
	assert_eq(c.relic_levels, [{"chiller": 3}, {"cleanroom_filter": 10}] as Array[Dictionary])
	assert_eq(rec.relic_levels, [{"chiller": 3}, {"chiller": 9}] as Array[Dictionary], "녹화 설정은 그대로")
	assert_eq(c.unit_meta_levels, [{"silicon": 3}, {"cpu": 4}] as Array[Dictionary])
	assert_eq(rec.facility_bonus, [50, 50] as Array[int], "녹화 설정은 그대로")


func test_solo_bonus_applies_in_both_zones() -> void:
	p.unit_levels = {"tungsten": 20}
	var sim := Simulation.new()
	sim.init(MatchSetup.solo(p, meta, defs, E, 5), defs)
	var idx: int = defs.unit_by_id["tungsten"].index
	assert_eq(sim.state.players[1].meta_bonus[idx], sim.state.players[0].meta_bonus[idx], "혼자 하기: 두 번째 구역 유닛도 내 레벨")
	assert_eq(sim.state.players[1].meta_bonus[idx][0], 63371)


func _run(levels: Dictionary) -> Array:
	p.unit_levels = levels
	var sim := Simulation.new()
	sim.init(MatchSetup.solo(p, meta, defs, E, 77), defs)
	for col in [1, 3, 5]:
		TestSim.put(sim, 0, "tungsten", TestSim.tile(sim, col, 3))
	var kills := 0
	for i in 1200:
		sim.step_tick([])
		for ev in sim.state.events:
			if ev["type"] == SimConst.Ev.ENEMY_KILLED:
				kills += 1
	var hp := 0
	for e in sim.state.enemies:
		hp += e.hp
	return [kills, hp]


func test_meta_levels_change_real_damage() -> void:
	var base := _run({})
	var up := _run({"tungsten": 15})
	assert_true(up[0] > base[0] or (up[0] == base[0] and up[1] < base[1]), "레벨 15가 더 잘 잡는다 %s vs %s" % [up, base])
