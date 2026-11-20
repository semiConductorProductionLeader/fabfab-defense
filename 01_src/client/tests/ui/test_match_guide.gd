extends GutTest
## 구현사항 89 §2: 첫 판 안내 규칙 (MatchGuide)

var sim: Simulation
var st: MatchState
var defs: Defs


func before_each() -> void:
	sim = TestSim.make(7, true)
	st = sim.state
	defs = sim.defs
	# 코인이 있으면 칩을 뽑을 수 있어 강화 안내가 뜬다 (129) — 칩 규칙만 보려고 0에서 시작
	st.players[0].coins = 0


func _up(g: MatchGuide, dt := 0.1) -> String:
	return g.update(st, defs, 0, dt)


## 조합할 수 있게 첫 레시피 재료를 넣는다 (재료 셋, 보관함 다섯 칸)
func _give_recipe() -> void:
	for ing in defs.recipes[0].ingredients:
		TestSim.give(sim, 0, ing)


func test_order_slot_then_place() -> void:
	var g := MatchGuide.new([])
	assert_eq(_up(g), "slot", "판 시작부터 슬롯")
	TestSim.give(sim, 0, "silicon")
	assert_eq(_up(g), "place", "보관함에 유닛 → 배치")
	assert_eq(g.take_done(), ["slot"])
	assert_eq(g.take_done(), [], "한 번만")
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	assert_eq(_up(g), "", "조합·강화·카운터 조건 전이면 없음")
	assert_eq(g.take_done(), ["place"])


func test_pending_slot_ends_slot_step() -> void:
	var g := MatchGuide.new([])
	st.players[0].pending_slot = ["silicon", "copper", "gold"] as Array[String]
	assert_ne(_up(g), "slot")
	assert_true(g.take_done().has("slot"))


## 338 §1-5: 고르기 창을 닫아 버려 보관함이 비었어도 고르지 않은 슬롯이 있으면 배치 안내가 보인다 (전: 아무 안내 없음)
func test_place_shows_with_unpicked_slot() -> void:
	for tut in [false, true]:
		var g := MatchGuide.new(["slot"], tut)
		st.players[0].pending_slot = ["silicon", "copper", "gold"] as Array[String]
		assert_eq(_up(g), "place", "튜토리얼 %s" % tut)
		assert_true(MatchGuide.needs_pick(st.players[0]))
		st.players[0].pending_slot = [] as Array[String]
		assert_false(MatchGuide.needs_pick(st.players[0]))


func test_already_met_steps_are_skipped() -> void:
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	var g := MatchGuide.new([])
	assert_eq(_up(g), "", "이어서 하는 판: 슬롯·배치 조건이 이미 맞음")
	assert_eq(g.take_done(), ["slot", "place"])


func test_place_waits_for_bench_unit() -> void:
	var g := MatchGuide.new(["slot"])
	assert_eq(_up(g), "", "보관함이 비면 배치 안내 없음")
	TestSim.give(sim, 0, "silicon")
	assert_eq(_up(g), "place")


func test_combine_shows_when_possible_and_times_out() -> void:
	var g := MatchGuide.new(["slot", "place"])
	assert_eq(_up(g), "")
	_give_recipe()
	assert_eq(_up(g), "combine")
	for i in 99:
		assert_eq(_up(g), "combine")
	assert_eq(_up(g, 0.2), "", "보인 뒤 10초")
	assert_eq(g.take_done(), ["combine"])


func test_combine_ends_when_higher_grade_unit_exists() -> void:
	var g := MatchGuide.new(["slot", "place"])
	_give_recipe()
	assert_eq(_up(g), "combine")
	TestSim.give(sim, 0, "silicon_wafer")
	assert_eq(_up(g), "combine", "등급 1은 슬롯에서도 나온다")
	TestSim.put(sim, 0, "transistor", sim.defs.map.zone_tiles[0][0])
	assert_ne(_up(g), "combine", "등급 2 = 조합 결과")
	assert_eq(g.take_done(), ["combine"])


func test_upgrade_needs_chips_and_ends_on_level() -> void:
	var g := MatchGuide.new(["slot", "place", "combine"])
	var cost: int = defs.rules.grade_upgrade_chip_costs[0][0]
	st.players[0].chips = cost - 1
	assert_eq(_up(g), "")
	st.players[0].chips = cost
	assert_eq(_up(g), "upgrade")
	st.players[0].grade_levels[2] = 1
	assert_eq(_up(g), "")
	assert_eq(g.take_done(), ["upgrade"])


func test_counter_at_20_percent_for_6_seconds() -> void:
	var g := MatchGuide.new(["slot", "place", "combine", "upgrade"])
	st.counter_limit = 100
	for i in 19:
		TestSim.add_enemy(sim, "basic", 0, i * 100)
	assert_eq(_up(g), "")
	TestSim.add_enemy(sim, "basic", 0, 2000)
	assert_eq(_up(g), "counter")
	assert_eq(_up(g, 5.8), "counter")
	assert_eq(_up(g, 0.3), "counter", "보인 시간 5.9초")
	assert_eq(_up(g), "", "6초 넘음")
	assert_true(g.finished())
	assert_eq(g.take_done(), ["counter"])


func test_later_step_waits_for_earlier() -> void:
	var g := MatchGuide.new(["slot"])
	st.players[0].chips = 999
	assert_eq(_up(g), "", "배치 전에는 강화 안내도 기다린다")


func test_done_steps_not_shown() -> void:
	var g := MatchGuide.new(["slot", "place", "combine", "upgrade", "counter"])
	assert_true(g.finished())
	assert_eq(_up(g), "")


func test_skip_all() -> void:
	var g := MatchGuide.new(["slot"])
	g.skip_all()
	assert_true(g.finished())
	assert_eq(_up(g), "")
	assert_eq(g.take_done(), ["place", "combine", "upgrade", "counter"])


func test_nothing_after_match_end() -> void:
	var g := MatchGuide.new([])
	st.outcome = SimConst.Outcome.WIN
	assert_eq(_up(g), "")
	assert_eq(g.take_done(), [], "보던 단계는 끝나지 않은 것으로")


## 344 §3: 튜토리얼은 다섯 단계 — 강화·카운터(혼자 판 팁으로)·동료 구역 안내는 없다
func test_tutorial_five_steps() -> void:
	var g := MatchGuide.new([], true)
	assert_eq(_up(g), "slot")
	assert_eq(g.steps(), ["slot", "place", "more", "combine", "deploy"])
	assert_eq(MatchGuide.TUTORIAL_STEPS, g.steps())
	for id in ["upgrade", "counter", "partner"]:
		assert_false(g.steps().has(id), id)
	var h := MatchGuide.new(["slot", "place", "more", "combine", "deploy"], true)
	assert_true(h.finished())
	assert_eq(_up(h), "")


## 344 §3: 튜토리얼 판에서는 적이 쌓여도·칩이 있어도 카운터·강화 안내가 없다 (보통 판 안내는 그대로)
func test_tutorial_no_counter_or_upgrade() -> void:
	var g := MatchGuide.new(["slot", "place", "more", "combine", "deploy"], true)
	st.counter_limit = 100
	for i in 30:
		TestSim.add_enemy(sim, "basic", 0, i * 100)
	st.players[0].chips = 999
	assert_eq(_up(g), "")
	var n := MatchGuide.new(["slot", "place", "combine"])
	assert_eq(_up(n), "upgrade", "보통 판 안내는 그대로")


func test_normal_mode_has_no_partner_step() -> void:
	var g := MatchGuide.new([])
	assert_eq(_up(g), "slot")
	assert_eq(g.steps(), ["slot", "place", "combine", "upgrade", "counter"])


## 99 §2: 튜토리얼은 배치 뒤 1.5초 쉬고 "더 뽑기", 조합할 수 있으면 끝 → 조합
func test_tutorial_more_after_pause() -> void:
	var g := MatchGuide.new(["slot"], true)
	TestSim.give(sim, 0, "silicon")
	assert_eq(_up(g), "place")
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	for i in 3:
		assert_eq(_up(g, 0.5), "", "1.5초 쉼 %d" % i)
	assert_eq(_up(g), "more")
	_give_recipe()
	assert_eq(_up(g), "combine", "재료가 모이면 조합")
	assert_true(g.take_done().has("more"))


func test_normal_mode_has_no_more_step() -> void:
	assert_false(MatchGuide.new([]).steps().has("more"))


## 99 최종 리뷰 I1: 재료를 팔아 조합이 안 돼도 "더 뽑기"는 15초 뒤 끝 (튜토리얼이 멈추지 않게)
func test_tutorial_more_times_out() -> void:
	var g := MatchGuide.new(["slot", "place"], true)
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	for i in 4:
		_up(g, 0.5)
	assert_eq(_up(g), "more")
	_up(g, 14.95)
	assert_ne(_up(g), "more", "15초 뒤 끝")
	assert_true(g.take_done().has("more"))


## 103 §2: 튜토리얼은 조합 뒤 보관함의 조합 유닛을 배치하라고 안내, 판에 놓으면 끝
func test_tutorial_deploy_after_combine() -> void:
	var g := MatchGuide.new(["slot", "place", "more"], true)
	TestSim.put(sim, 0, "copper", sim.defs.map.zone_tiles[0][0])
	TestSim.give(sim, 0, "transistor")
	assert_eq(_up(g), "deploy", "조합 결과가 보관함에 → 배치 안내")
	assert_true(g.take_done().has("combine"))
	st.players[0].chips = 999
	for i in 50:
		assert_eq(_up(g, 1.0), "deploy", "시간이 지나도 놓을 때까지 %d" % i)
	var p := st.players[0]
	var u: UnitState = p.bench[p.bench.find_custom(func(x: UnitState) -> bool: return x != null and x.def.grade >= 2)]
	p.bench[p.bench.find(u)] = null
	TestSim.put(sim, 0, "transistor", sim.defs.map.zone_tiles[0][1])
	assert_eq(_up(g), "", "놓으면 끝 (344: 강화 단계 없음)")
	assert_eq(g.take_done(), ["deploy"])
	assert_true(g.finished())


## 팔아서 보관함에 등급 2 이상이 없어도 끝 (튜토리얼이 멈추지 않게)
func test_tutorial_deploy_ends_when_sold() -> void:
	var g := MatchGuide.new(["slot", "place", "more", "combine"], true)
	TestSim.give(sim, 0, "transistor")
	assert_eq(_up(g), "deploy")
	for i in st.players[0].bench.size():
		st.players[0].bench[i] = null
	assert_ne(_up(g), "deploy")
	assert_true(g.take_done().has("deploy"))


func test_normal_mode_has_no_deploy_step() -> void:
	assert_false(MatchGuide.new([]).steps().has("deploy"))
	var g := MatchGuide.new(["slot", "place"])
	TestSim.give(sim, 0, "transistor")
	st.players[0].chips = 999
	assert_eq(_up(g), "upgrade", "보통 판은 바로 강화")


## 8i 최종 리뷰 M1: 내 구역에 빈 칸이 없으면 놓을 수 없으니 deploy는 끝 (튜토리얼이 멈추지 않게)
func test_tutorial_deploy_ends_when_zone_full() -> void:
	var g := MatchGuide.new(["slot", "place", "more", "combine"], true)
	TestSim.give(sim, 0, "transistor")
	assert_eq(_up(g), "deploy")
	for t in defs.map.zone_tiles[0]:
		TestSim.put(sim, 0, "copper", t)
	assert_ne(_up(g), "deploy")
	assert_true(g.take_done().has("deploy"))


## 129 리뷰 I1: 칩이 없어도 뽑을 코인이 있으면 강화 안내 (칩은 이제 코인으로 뽑는다)
func test_upgrade_visible_with_coins_to_draw() -> void:
	var g := MatchGuide.new(["slot", "place", "combine"])
	st.players[0].chips = 0
	st.players[0].coins = ChipSystem.cost(defs, st.players[0]) - 1
	assert_eq(_up(g), "")
	st.players[0].coins = ChipSystem.cost(defs, st.players[0])
	assert_eq(_up(g), "upgrade")
