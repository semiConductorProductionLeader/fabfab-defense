extends GutTest
## 구현사항 91 §2: 첫 판 슬롯 — 처음 3번은 트랜지스터 재료 중 없는 것만

const MATS := ["silicon", "germanium", "silicon_wafer"]


func _sim(tutorial: bool, solo := true, seed_value := 7) -> Simulation:
	var c := TestSim.config(seed_value, solo)
	c.tutorial = tutorial
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	sim.state.players[0].coins = 999
	return sim


func _spin(sim: Simulation) -> Array:
	var p := sim.state.players[0]
	assert_true(SlotSystem.spin(sim.state, sim.defs, p))
	return Array(p.pending_slot)


func _pick(sim: Simulation, idx: int) -> void:
	assert_true(SlotSystem.pick(sim.state, sim.defs, sim.state.players[0], idx))


func _transistor() -> RecipeDef:
	for r in TestSim.defs().recipes:
		if r.result == "transistor":
			return r
	return null


func test_recipe_is_what_we_expect() -> void:
	assert_eq(_transistor().ingredients, MATS)


func test_first_spin_offers_all_three() -> void:
	var sim := _sim(true)
	assert_true(sim.state.tutorial)
	var rng_before := sim.state.players[0].slot_rng.state()
	assert_eq(_spin(sim), MATS)
	assert_eq(sim.state.players[0].slot_rng.state(), rng_before, "slot_rng는 쓰지 않는다")


func test_three_spins_always_make_transistor() -> void:
	# 무엇을 골라도 (늘 첫 칸 / 늘 마지막 칸) 3번 뒤 조합 가능
	for idx in [0, 2]:
		var sim := _sim(true)
		for n in 3:
			var got := _spin(sim)
			assert_eq(got.size(), 3)
			for id in got:
				assert_true(MATS.has(id), "재료만: %s" % id)
			_pick(sim, idx)
		var p := sim.state.players[0]
		assert_true(RecipeBookModel.row(p, sim.defs, _transistor())["can_combine"], "고른 칸 %d" % idx)


func test_missing_ones_fill_three_reels() -> void:
	var sim := _sim(true)
	_spin(sim)
	_pick(sim, 1)  # germanium
	assert_eq(_spin(sim), ["silicon", "silicon_wafer", "silicon"])
	_pick(sim, 0)
	assert_eq(_spin(sim), ["silicon_wafer", "silicon_wafer", "silicon_wafer"])


func test_owned_on_tile_counts_and_none_missing_rolls_normally() -> void:
	var a := _sim(true)
	var b := _sim(false)
	for sim in [a, b]:
		TestSim.put(sim, 0, "silicon", sim.defs.map.zone_tiles[0][0])
		TestSim.give(sim, 0, "germanium")
		TestSim.give(sim, 0, "silicon_wafer")
	assert_eq(_spin(a), _spin(b), "다 가졌으면 보통 돌리기")


func test_fourth_spin_is_normal() -> void:
	var a := _sim(true)
	for n in 3:
		_spin(a)
		_pick(a, 0)
	# 재료를 다 팔아도 4번째는 보통
	var p := a.state.players[0]
	for i in p.bench.size():
		p.bench[i] = null
	var b := _sim(false)
	b.state.players[0].spin_count = 3
	assert_eq(_spin(a), _spin(b))


func test_off_is_normal() -> void:
	var a := _sim(false)
	assert_ne(_spin(a), MATS, "씨앗 7 보통 돌리기는 재료 셋이 아니다")


## 93 §2: 협동 설정에서도 켜지고 플레이어 0만
func test_coop_tutorial_player0_only() -> void:
	var on := _sim(true, false)
	var off := _sim(false, false)
	assert_true(on.state.tutorial)
	assert_eq(_spin(on), MATS)
	for sim in [on, off]:
		sim.state.players[1].coins = 999
	assert_true(SlotSystem.spin(on.state, on.defs, on.state.players[1]))
	assert_true(SlotSystem.spin(off.state, off.defs, off.state.players[1]))
	assert_eq(on.state.players[1].pending_slot, off.state.players[1].pending_slot, "플레이어 1은 보통")


## 93 §2: 시작 칩 = 첫 강화 값 (플레이어 0만). 344에서 강화 단계는 빠졌지만 Sim은 그대로 둔다 (0이어도 되나 PROTOCOL·고정 해시를 건드리지 않게)
func test_tutorial_start_chips() -> void:
	var cost: int = TestSim.defs().rules.grade_upgrade_chip_costs[0][0]
	assert_eq(_sim(true).state.players[0].chips, cost, "혼자 맵 튜토리얼")
	var on := _sim(true, false)
	assert_eq(on.state.players[0].chips, cost)
	assert_eq(on.state.players[1].chips, 0)
	assert_eq(_sim(false, false).state.players[0].chips, 0)


## 129 리뷰 I3: 튜토리얼 플레이어 0은 재료 슬롯 3번을 시작 코인으로 돌릴 수 있다 (344 §2: 혼자 맵 — 튜토리얼 판, 협동 설정도 Sim 규칙 그대로)
func test_tutorial_start_coins_cover_three_spins() -> void:
	for solo in [true, false]:
		var c := TestSim.config(7, solo)
		c.tutorial = true
		var sim := Simulation.new()
		sim.init(c, TestSim.defs())
		var p := sim.state.players[0]
		for i in SlotSystem.TUTORIAL_SPINS:
			assert_true(SlotSystem.spin(sim.state, sim.defs, p), "혼자 %s 슬롯 %d" % [solo, i])
			assert_eq(Array(p.pending_slot).filter(func(id: String) -> bool: return MATS.has(id)).size(), 3, "재료만")
			assert_true(SlotSystem.pick(sim.state, sim.defs, p, 0))
		assert_true(RecipeBookModel.row(p, sim.defs, _transistor())["can_combine"], "혼자 %s: 3번 뒤 조합" % solo)
		if not solo:
			assert_eq(sim.state.players[1].coins, sim.defs.rules.start_coins, "플레이어 1은 보통")


## 97 §2 (344 §2: 혼자 맵): 튜토리얼은 플레이어 0이 처음 슬롯을 돌리기 전엔 적·웨이브 시간이 멈춘다
func test_no_enemies_before_first_spin() -> void:
	var on := _sim(true)
	for i in 200:
		on.step_tick([])
	assert_eq(on.state.enemies.size(), 0)
	assert_eq(on.state.wave.number, 0)
	assert_eq(on.state.wave.elapsed, 0)
	assert_eq(on.state.outcome, SimConst.Outcome.NONE)
	_spin(on)
	_pick(on, 0)
	_place_first(on)
	on.step_tick([])
	assert_eq(on.state.wave.number, 1, "첫 슬롯 뒤 놓으면 웨이브 시작")
	var off := _sim(false)
	off.step_tick([])
	assert_eq(off.state.wave.number, 1, "튜토리얼 아니면 바로")


## 338 §1-1: 첫 슬롯을 돌려도 판에 유닛을 놓기 전에는 적·웨이브 시간이 멈춘다 (보관함에만 두면 지지 않는다)
func test_no_enemies_until_first_unit_placed() -> void:
	var on := _sim(true)
	_spin(on)
	_pick(on, 0)
	for i in 3000:
		on.step_tick([])
	assert_eq(on.state.enemies.size(), 0, "보관함에만 있으면 적 없음")
	assert_eq(on.state.wave.number, 0)
	assert_eq(on.state.wave.elapsed, 0)
	assert_eq(on.state.outcome, SimConst.Outcome.NONE)
	var tile := _place_first(on)
	for i in 200:
		on.step_tick([])
	assert_eq(on.state.wave.number, 1, "놓으면 웨이브 1")
	assert_gt(on.state.enemies.size(), 0)
	# 다시 모두 보관함으로 되돌리면 멈춘다: 웨이브 시간이 흐르지 않고 끝 판정도 없다
	assert_true(PlacementSystem.unplace(on.state, on.state.players[0], tile))
	var elapsed := on.state.wave.elapsed
	on.state.counter_limit = 0  # 끝 판정이 돌면 바로 질 값
	for i in 50:
		on.step_tick([])
	assert_eq(on.state.wave.elapsed, elapsed, "되돌리면 웨이브 시간 멈춤")
	assert_eq(on.state.outcome, SimConst.Outcome.NONE, "멈춘 동안 지지 않는다")
	# 튜토리얼이 아니면 놓지 않아도 그대로 흐른다
	var off := _sim(false)
	_spin(off)
	_pick(off, 0)
	for i in 200:
		off.step_tick([])
	assert_gt(off.state.enemies.size(), 0, "튜토리얼 아니면 놓지 않아도 적")


## 보관함 첫 유닛을 내 구역 첫 빈 칸에 놓는다. 놓은 칸
func _place_first(sim: Simulation) -> int:
	var p := sim.state.players[0]
	var tile: int = sim.defs.map.zone_tiles[0][0]
	for i in p.bench.size():
		if p.bench[i] != null:
			assert_true(PlacementSystem.place(sim.state, sim.defs, p, i, tile))
			return tile
	fail_test("보관함에 유닛이 없다")
	return -1


## 97 최종 리뷰 I-1: 동료가 첫 슬롯을 돌리기 전엔 동료 루프(1)에 적을 내지 않는다 (붙잡힌 동료 쪽에 적이 쌓여 지지 않게)
func test_partner_loop_waits_for_partner_spin() -> void:
	var sim := _sim(true, false)
	_spin(sim)
	_pick(sim, 0)
	_place_first(sim)
	for i in 300:
		sim.step_tick([])
	assert_gt(sim.state.enemies.size(), 0, "내 루프엔 적")
	for e in sim.state.enemies:
		assert_eq(e.loop_id, 0, "동료 루프는 비어 있음")
	sim.state.players[1].coins = 999
	assert_true(SlotSystem.spin(sim.state, sim.defs, sim.state.players[1]))
	for i in 300:
		sim.step_tick([])
	assert_true(sim.state.enemies.any(func(e: EnemyState) -> bool: return e.loop_id == 1), "동료가 돌리면 동료 루프에도")
	var off := _sim(false, false)
	for i in 300:
		off.step_tick([])
	assert_true(off.state.enemies.any(func(e: EnemyState) -> bool: return e.loop_id == 1), "튜토리얼 아니면 두 루프")
