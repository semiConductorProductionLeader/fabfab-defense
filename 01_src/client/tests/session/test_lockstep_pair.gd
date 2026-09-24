extends GutTest
## 구현사항 05 §2 Desync: 드라이버 둘 + LoopbackPairTransport + 랜덤 입력 → 해시 일치


func test_random_inputs_thousands_of_turns_stay_in_sync() -> void:
	var cfg := TestSim.config(2024, false)
	cfg.facility_bonus = [100000, 100000]  # 판이 끝나지 않게
	var tr := LoopbackPairTransport.create_pair(2, 99)
	var d: Array[LockstepDriver] = [LockstepDriver.new(), LockstepDriver.new()]
	for p in 2:
		d[p].init(cfg, TestSim.defs(), p, tr[p], 3)
	var gen := preload("res://tests/sim/test_determinism_run.gd")
	var rngs := [DetRng.new(11, 0), DetRng.new(22, 0)]
	var frame := 0
	while d[0].turn < 2000 and frame < 6000:
		frame += 1
		for p in 2:
			for c in gen.random_commands(d[p].sim, rngs[p]):
				if c[1] == p:
					d[p].submit(c)
			# 프레임 시간을 조금씩 다르게 (한쪽이 느린 기기)
			d[p].advance(0.05 if p == 0 else 0.045)
	assert_gte(d[0].turn, 2000)
	assert_gt(d[0].hashes_compared, 90)
	assert_false(d[0].desynced or d[1].desynced)
	var placed := 0
	for p in d[0].sim.state.players:
		placed += p.tiles.size()
	assert_gt(placed, 0, "입력이 실제로 적용되었다")
