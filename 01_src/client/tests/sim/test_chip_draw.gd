extends GutTest
## 구현사항 129 §2: 칩 뽑기 — 코인을 내고 표에서 칩 수를 뽑는다

var sim: Simulation
var p: PlayerState


func before_each() -> void:
	sim = TestSim.make()
	p = sim.state.players[0]


func _draw(player := 0) -> bool:
	return TestSim.apply(sim, Cmd.make(Cmd.DRAW_CHIPS, player, player))


func _amounts() -> Array:
	return sim.defs.rules.chip_draw_table.map(func(row: Array) -> int: return row[0])


func test_draw_spends_coins_and_adds_chips_from_table() -> void:
	var cost := ChipSystem.cost(sim.defs, p)
	assert_eq(cost, sim.defs.rules.chip_draw_cost_base)
	p.coins = cost
	assert_true(_draw())
	assert_eq(p.coins, 0)
	assert_eq(p.draw_count, 1)
	assert_true(_amounts().has(p.chips), "표에 있는 칩 수")


## 뽑을수록 비싸진다: base + (횟수 × 협동 step) / div (285 §2)
func test_cost_rises_per_draw() -> void:
	var r := sim.defs.rules
	p.coins = 10000
	for i in 3:
		var want: int = r.chip_draw_cost_base + i * int(r.chip_draw_cost_step[0]) / r.chip_draw_cost_step_div
		assert_eq(ChipSystem.cost(sim.defs, p), want)
		var before := p.coins
		_draw()
		assert_eq(before - p.coins, want)


func test_draw_event() -> void:
	p.coins = 1000
	_draw()
	var evs := sim.state.events.filter(func(e: Dictionary) -> bool: return e["type"] == SimConst.Ev.CHIPS_DRAWN)
	assert_eq(evs.size(), 1)
	assert_eq(evs[0]["player"], 0)
	assert_eq(evs[0]["chips"], p.chips)
	assert_eq(evs[0]["cost"], sim.defs.rules.chip_draw_cost_base)
	assert_eq(evs[0]["best"], p.chips == _amounts().max())


func test_draw_rejected_without_coins() -> void:
	p.coins = ChipSystem.cost(sim.defs, p) - 1
	assert_false(_draw())
	assert_eq(p.chips, 0)
	assert_eq(p.draw_count, 0)
	assert_eq(p.coins, ChipSystem.cost(sim.defs, p) - 1)


func test_draw_only_by_controller() -> void:
	p.coins = 1000
	assert_false(TestSim.apply(sim, Cmd.make(Cmd.DRAW_CHIPS, 1, 0)))
	assert_eq(p.chips, 0)


func test_table_weights_sum_to_bp_and_amounts_rise() -> void:
	var sum := 0
	var last := 0
	for row: Array in sim.defs.rules.chip_draw_table:
		sum += int(row[1])
		assert_gt(int(row[0]), last)
		last = row[0]
	assert_eq(sum, SimConst.BP)


## 많이 뽑으면 표의 모든 칸이 나오고, 평균이 표의 기댓값 근처
func test_distribution_follows_table() -> void:
	var seen := {}
	var total := 0
	var n := 2000
	for i in n:
		p.coins = ChipSystem.cost(sim.defs, p)
		var before := p.chips
		assert_true(ChipSystem.draw(sim.state, sim.defs, p))
		seen[p.chips - before] = true
		total += p.chips - before
	for a in _amounts():
		assert_true(seen.has(a), "칩 %d 나옴" % a)
	var expect := 0.0
	for row: Array in sim.defs.rules.chip_draw_table:
		expect += float(row[0]) * row[1] / SimConst.BP
	assert_almost_eq(float(total) / n, expect, expect * 0.1)


func test_same_seed_same_draws_and_players_differ() -> void:
	var a := TestSim.make(3)
	var b := TestSim.make(3)
	var ra := []
	var rb := []
	var r1 := []
	for s in [a, b]:
		for pl in s.state.players:
			pl.coins = 10000
	for i in 20:
		ChipSystem.draw(a.state, a.defs, a.state.players[0])
		ra.append(a.state.players[0].chips)
		ChipSystem.draw(b.state, b.defs, b.state.players[0])
		rb.append(b.state.players[0].chips)
		ChipSystem.draw(a.state, a.defs, a.state.players[1])
		r1.append(a.state.players[1].chips)
	assert_eq(ra, rb)
	assert_ne(ra, r1, "플레이어마다 다른 난수 줄")


## 칩 뽑기는 슬롯 결과를 바꾸지 않는다 (따로 난수 줄)
func test_draw_does_not_change_slot_results() -> void:
	var other := TestSim.make()
	p.coins = 1000
	_draw()
	p.coins = 25
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	TestSim.apply(other, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	assert_eq(p.pending_slot, other.state.players[0].pending_slot)


func test_chip_rng_is_in_hash() -> void:
	var other := TestSim.make()
	p.coins = 1000
	other.state.players[0].coins = 1000
	ChipSystem.draw(sim.state, sim.defs, p)
	p.coins = 1000
	p.chips = 0
	p.draw_count = 0
	assert_ne(sim.compute_hash(), other.compute_hash())


## 슬롯에서 고르지 않은 릴은 이제 칩이 되지 않는다 (129 §1)
func test_slot_pick_gives_no_chips() -> void:
	TestSim.apply(sim, Cmd.make(Cmd.SPIN_SLOT, 0, 0))
	assert_true(TestSim.apply(sim, Cmd.make(Cmd.PICK_SLOT, 0, 0, 1)))
	assert_eq(p.chips, 0)


# ── 칩 뽑기 오름폭: 협동 20, 혼자 하기 절반 10 (303 §5: 칩 수 4배와 함께 4배, 전 260 §2 5·2.5) ──

func test_solo_draw_cost_rises_half_step_rounded_down() -> void:
	var s := TestSim.make(7, true)
	var q := s.state.players[0]
	q.coins = 10000
	var got := []
	for i in 5:
		var c := ChipSystem.cost(s.defs, q)
		assert_eq(ChipSystem.cost(TestSim.defs(), q), c, "공통 defs로 불러도 같은 값 (화면)")
		var before := q.coins
		assert_true(TestSim.apply(s, Cmd.make(Cmd.DRAW_CHIPS, 0, 0)))
		assert_eq(before - q.coins, c)
		got.append(c)
	assert_eq(got, [20, 30, 40, 50, 60])  # 20 + (n × 20) / 2 (303 §5)
	q.draw_count = 100
	assert_eq(ChipSystem.cost(s.defs, q), 1020)


func test_coop_draw_cost_unchanged() -> void:
	p.draw_count = 100
	assert_eq(ChipSystem.cost(sim.defs, p), 2020)  # 20 + 100 × 40 / 2 (303 §5)


func test_cost_steps_are_in_hash() -> void:
	var a := TestSim.make(7, true)
	var b := TestSim.make(7, true)
	assert_eq(a.compute_hash(), b.compute_hash())
	b.state.players[0].slot_step += 1
	assert_ne(a.compute_hash(), b.compute_hash())
	var c := TestSim.make(7, true)
	c.state.players[0].chip_step += 1
	assert_ne(a.compute_hash(), c.compute_hash())
