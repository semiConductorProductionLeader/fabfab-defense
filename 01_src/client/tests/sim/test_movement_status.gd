extends GutTest
## 구현사항 07 §5 이동: 기절, 감속, 대시, 2페이즈

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _step() -> void:
	MovementSystem.step(sim.state)


func test_normal_speed() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	_step()
	assert_eq(e.progress, 62)


func test_stun_stops_exact_ticks() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	EnemyOps.stun(e, 8)
	for i in 8:
		_step()
	assert_eq(e.progress, 0, "8틱 정지")
	assert_eq(e.stun_ticks, 0)
	_step()
	assert_eq(e.progress, 62)


func test_slow_scales_speed_until_expiry() -> void:
	var e := TestSim.add_enemy(sim, "basic", 0, 0)
	EnemyOps.slow(e, 7000, 2)
	_step()
	_step()
	assert_eq(e.progress, 43 * 2)
	assert_eq(e.slow_bp, SimConst.BP, "끝나면 배율 복귀")
	_step()
	assert_eq(e.progress, 43 * 2 + 62)


func test_dash_speed_for_duration() -> void:
	var e := TestSim.add_enemy(sim, "fast", 0, 0)
	EnemyOps.damage(e, 1)
	for i in 6:
		_step()
	assert_eq(e.progress, 312 * 6)
	_step()
	assert_eq(e.progress, 312 * 6 + 125)


func test_phase2_speed() -> void:
	var e := TestSim.add_enemy(sim, "overheat", 0, 0)
	e.phase2 = true
	_step()
	assert_eq(e.progress, 140)


func test_stunned_enemy_timers_still_run() -> void:
	var e := TestSim.add_enemy(sim, "fast", 0, 0)
	EnemyOps.damage(e, 1)
	EnemyOps.slow(e, 5000, 3)
	EnemyOps.stun(e, 3)
	for i in 3:
		_step()
	assert_eq(e.progress, 0)
	assert_eq([e.dash_ticks, e.slow_ticks], [3, 0])
