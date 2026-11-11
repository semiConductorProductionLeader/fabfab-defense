extends GutTest
## 7u 혼자 하기 6×6 맵 (구현사항 75)

var solo: MapModel


func before_all() -> void:
	solo = TestSim.defs().solo_map


func test_solo_map_size_and_single_zone() -> void:
	assert_eq(solo.cols, 8)
	assert_eq(solo.rows, 8)
	assert_eq(solo.loop_paths.size(), 1)
	assert_eq(solo.zone_tiles.size(), 1)
	assert_eq(solo.zone_tiles[0].size(), 36)
	for c in range(1, 7):
		for r in range(1, 7):
			assert_eq(solo.tile_owner.get(solo.tile_index(c, r), -1), 0)


func test_solo_loop_is_closed_clockwise_ring() -> void:
	var path: Array = solo.loop_paths[0]
	assert_eq(path.size(), 28)
	assert_eq(path[0], Vector2i(7, 7))
	assert_eq(path[1], Vector2i(6, 7), "아래 줄은 왼쪽으로 (화면 시계 방향)")
	var seen := {}
	for i in path.size():
		var a: Vector2i = path[i]
		var b: Vector2i = path[(i + 1) % path.size()]
		assert_eq(absi(a.x - b.x) + absi(a.y - b.y), 1, "이웃 칸 %s → %s" % [a, b])
		assert_true(a.x == 0 or a.x == 7 or a.y == 0 or a.y == 7, "둘레 칸 %s" % a)
		assert_false(solo.tile_owner.has(solo.tile_index(a.x, a.y)), "경로는 배치 칸이 아니다")
		seen[a] = true
	assert_eq(seen.size(), 28, "칸이 겹치지 않는다")


func test_for_match_picks_map_and_is_cached() -> void:
	var d := TestSim.defs()
	assert_same(d.for_match(false), d)
	var s := d.for_match(true)
	assert_same(s.map, d.solo_map)
	assert_same(s.units, d.units)
	assert_same(d.for_match(true), s)


func test_solo_sim_uses_solo_map_and_coop_uses_fig8() -> void:
	assert_same(TestSim.make(7, true).defs.map, TestSim.defs().solo_map)
	assert_same(TestSim.make(7, false).defs.map, TestSim.defs().map)
	assert_eq(TestSim.defs().map.rows, 9)


func test_solo_player_2_zone_commands_are_rejected() -> void:
	var sim := TestSim.make(7, true)
	sim.state.players[1].coins = 1000
	assert_false(CommandApplier.apply(sim.state, sim.defs, Cmd.make(Cmd.SPIN_SLOT, 0, 1)))
	assert_false(CommandApplier.apply(sim.state, sim.defs, Cmd.make(Cmd.SPIN_SLOT, 1, 1)))


func test_solo_wave_spawns_same_count_as_coop_all_on_loop_0() -> void:
	var s := TestSim.make(7, true)
	var c := TestSim.make(7, false)
	s.state.counter_limit = 100000
	c.state.counter_limit = 100000
	var s_count := 0
	var c_count := 0
	for i in 1300:
		s.step_tick([])
		c.step_tick([])
		for ev in s.state.events:
			if ev["type"] == SimConst.Ev.ENEMY_SPAWNED and s.state.wave.number == 1:
				s_count += 1
				assert_eq(ev["loop"], 0)
		for ev in c.state.events:
			if ev["type"] == SimConst.Ev.ENEMY_SPAWNED and c.state.wave.number == 1:
				c_count += 1
	assert_eq(c_count, 2 * int(c.defs.waves[0].entries[0]["count"]), "두 루프에 1웨이브 수만큼씩")
	assert_eq(s_count, c_count)


func test_solo_second_stream_is_half_interval_later() -> void:
	var s := TestSim.make(7, true)
	WaveSystem.start_wave(s.state, s.defs, 1)
	var e: Dictionary = s.defs.waves[0].entries[0]
	var half: int = maxi(1, e["interval_ticks"] / 2)
	var times := []
	for row in s.state.wave.schedule:
		times.append(row[0])
	assert_eq(times.size(), 2 * int(e["count"]))
	assert_eq(times.slice(0, 4), [0, half, e["interval_ticks"], e["interval_ticks"] + half])


func test_solo_boss_wave_has_two_bosses_per_boss_entry() -> void:
	var s := TestSim.make(7, true)
	var c := TestSim.make(7, false)
	WaveSystem.start_wave(s.state, s.defs, 10)
	WaveSystem.start_wave(c.state, c.defs, 10)
	assert_eq(s.state.wave.schedule.size(), c.state.wave.schedule.size() * 2)


## 7u 리뷰 I-1: 두 번째 줄도 일반 웨이브 제한 시간 안에 모두 나온다 (모든 웨이브 적 수 = 협동)
func test_solo_second_stream_fits_every_normal_wave() -> void:
	var s := TestSim.make(7, true)
	var c := TestSim.make(7, false)
	var limit: int = s.defs.rules.normal_wave_ticks
	for n in range(1, s.defs.waves.size() + 1):
		WaveSystem.start_wave(s.state, s.defs, n)
		WaveSystem.start_wave(c.state, c.defs, n)
		assert_eq(s.state.wave.schedule.size(), c.state.wave.schedule.size() * 2, "웨이브 %d" % n)
		if s.defs.waves[n - 1].is_boss:
			continue
		var c_max := 0
		for row in c.state.wave.schedule:
			c_max = maxi(c_max, row[0])
		if c_max >= limit:
			continue
		for row in s.state.wave.schedule:
			assert_lt(row[0], limit, "웨이브 %d 두 번째 줄 시각 %d" % [n, row[0]])
