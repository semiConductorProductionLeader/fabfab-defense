extends GutTest
## 같은 설정 + 같은 입력 → 매 틱 같은 해시 (구현사항 05 §2 결정론)


## 입력 생성기: 테스트 전용 DetRng로 그럴듯한 명령을 만든다 (두 플레이어).
static func random_commands(sim: Simulation, rng: DetRng) -> Array:
	var cmds := []
	for player in 2:
		if rng.next_int(4) != 0:
			continue
		var zone := player
		var p := sim.state.players[zone]
		var zone_tiles: Array = sim.defs.map.zone_tiles[zone]
		match rng.next_int(8):
			0, 1:
				cmds.append(Cmd.make(Cmd.SPIN_SLOT, player, zone))
			2:
				cmds.append(Cmd.make(Cmd.PICK_SLOT, player, zone, rng.next_int(3)))
			3, 4:
				cmds.append(Cmd.make(Cmd.PLACE, player, zone, rng.next_int(p.bench.size()), zone_tiles[rng.next_int(zone_tiles.size())]))
			5:
				cmds.append(Cmd.make(Cmd.MOVE, player, zone, zone_tiles[rng.next_int(zone_tiles.size())], zone_tiles[rng.next_int(zone_tiles.size())]))
			6:
				cmds.append(Cmd.make(Cmd.COMBINE, player, zone, rng.next_int(sim.defs.recipes.size())))
			7:
				cmds.append(Cmd.make(Cmd.UPGRADE_GRADE, player, zone, rng.next_int(2)))
	return cmds


func test_two_runs_match_every_tick() -> void:
	var a := TestSim.make(31337)
	var b := TestSim.make(31337)
	a.state.counter_limit = 100000  # 판이 끝나지 않게 해서 2000틱 전체를 비교한다
	b.state.counter_limit = 100000
	var rng_a := DetRng.new(555, 0)
	var rng_b := DetRng.new(555, 0)
	for t in 2000:
		a.step_tick(random_commands(a, rng_a))
		b.step_tick(random_commands(b, rng_b))
		if a.compute_hash() != b.compute_hash():
			fail_test("tick %d 해시 불일치" % t)
			return
	assert_eq(a.state.tick, 2000)
	assert_gt(a.state.players[0].tiles.size() + a.state.players[1].tiles.size(), 0, "입력이 실제로 적용되었다")


func test_different_seed_diverges() -> void:
	var a := TestSim.make(1)
	var b := TestSim.make(2)
	var cmds := [Cmd.make(Cmd.SPIN_SLOT, 0, 0)]
	a.step_tick(cmds)
	b.step_tick(cmds)
	assert_ne(a.compute_hash(), b.compute_hash())


func test_long_run_keeps_invariants() -> void:
	var sim := TestSim.make(4242)
	var rng := DetRng.new(77, 0)
	for t in 3000:
		sim.step_tick(random_commands(sim, rng))
		if sim.state.outcome != SimConst.Outcome.NONE:
			break
	for p in sim.state.players:
		assert_true(p.coins >= 0 and p.chips >= 0)
		for k in p.tiles:
			assert_eq(p.tiles[k].tile, k)
			assert_eq(sim.defs.map.tile_owner[k], p.id)
		for u in p.bench:
			if u != null:
				assert_eq(u.tile, -1)
	var ids := {}
	for i in sim.state.enemies.size():
		var e := sim.state.enemies[i]
		assert_false(ids.has(e.id))
		ids[e.id] = true
		if i > 0:
			assert_lt(sim.state.enemies[i - 1].id, e.id, "적은 ID 오름차순")


const SKILL_UNITS := ["cpu", "gpu", "ram", "ssd", "mainboard", "psu", "gaming_pc", "server", "supercomp", "smartphone", "drone", "cooling_sys", "substrate", "capacitor", "resistor", "diode"]


## 강한 스킬 유닛을 두 구역에 깔고 start_wave 직전 웨이브에서 시작한다 (보스·분열·오라·해킹까지 빨리 가기 위해).
static func _skill_heavy_sim(seed_value: int, start_wave: int) -> Simulation:
	var sim := TestSim.make(seed_value)
	sim.state.counter_limit = 100000
	WaveSystem.start_wave(sim.state, sim.defs, start_wave)
	for zone in 2:
		var tiles: Array = sim.defs.map.zone_tiles[zone]
		for i in mini(tiles.size(), SKILL_UNITS.size()):
			TestSim.put(sim, zone, SKILL_UNITS[(i + zone * 5) % SKILL_UNITS.size()], tiles[i])
	return sim


## 두 번 돌려 매 틱 해시를 비교하고, 나온 이벤트 종류를 돌려준다.
func _run_pair(start_wave: int, ticks: int) -> Dictionary:
	var a := _skill_heavy_sim(2024, start_wave)
	var b := _skill_heavy_sim(2024, start_wave)
	var rng_a := DetRng.new(99, 0)
	var rng_b := DetRng.new(99, 0)
	var seen := {}
	for t in ticks:
		a.step_tick(random_commands(a, rng_a))
		b.step_tick(random_commands(b, rng_b))
		for ev in a.state.events:
			seen[ev["type"]] = true
		if a.compute_hash() != b.compute_hash():
			fail_test("tick %d 해시 불일치" % t)
			return seen
		if a.state.outcome != SimConst.Outcome.NONE:
			break
	gut.p("시작 %d → 틱 %d, 웨이브 %d, 결과 %d, 이벤트 %s" % [start_wave, a.state.tick, a.state.wave.number, a.state.outcome, seen.keys()])
	return seen


func test_skill_heavy_runs_match_every_tick() -> void:
	var seen := _run_pair(19, 3000)
	for ev_type in [SimConst.Ev.SKILL_TRIGGERED, SimConst.Ev.ENEMY_KILLED, SimConst.Ev.BOSS_CLEARED]:
		assert_true(seen.has(ev_type), "이벤트 %d 가 한 번은 나와야 한다" % ev_type)


## 211 §3: 해커 보스는 40웨이브 (30웨이브는 사령관)
func test_hacker_boss_run_matches_every_tick() -> void:
	var seen := _run_pair(39, 3000)
	assert_true(seen.has(SimConst.Ev.UNIT_HACKED))


## 211 §3: 30웨이브 사령관(오라 회복)도 매 틱 같다 — 10l 전에는 웨이브에 없던 보스
func test_commander_boss_run_matches_every_tick() -> void:
	var seen := _run_pair(29, 2400)
	assert_true(seen.has(SimConst.Ev.WAVE_STARTED))
