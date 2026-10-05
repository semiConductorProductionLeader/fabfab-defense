extends GutTest
## 구현사항 07 §2~§4 스킬. 유닛은 (3,1), 주 대상은 위 루프 (3,0) 에 둔다.
## 위 루프 경로: 스폰 (7,0) → 왼쪽 → (0,0) → 아래 → (0,4) → 오른쪽 → (7,4) → 위

var sim: Simulation


func before_each() -> void:
	sim = TestSim.make()


func _enemy_at(col: int, row: int, hp: int = 10000) -> EnemyState:
	return TestSim.add_enemy(sim, "basic", 0, TestSim.progress_at(sim, 0, col, row), hp)


func _put(def: UnitDef, player: int = 0, col: int = 3, row: int = 1) -> UnitState:
	return TestSim.put_def(sim, player, def, TestSim.tile(sim, col, row))


func _combat() -> void:
	CombatSystem.step(sim.state, sim.defs)


func _triggered(skill_id: String) -> int:
	var n := 0
	for ev in sim.state.events:
		if ev["type"] == SimConst.Ev.SKILL_TRIGGERED and ev["skill_id"] == skill_id:
			n += 1
	return n


func test_burst_damage() -> void:
	_put(TestSim.with_skill("transistor", "transistor_overclock"))  # 35, ×1.0
	var e := _enemy_at(3, 0)
	_combat()
	assert_eq(e.hp, 10000 - 35 - 35)


func test_burst_does_not_fire_when_proc_fails() -> void:
	_put(TestSim.with_skill("transistor", "transistor_overclock", {"proc_bp": 0}))
	var e := _enemy_at(3, 0)
	_combat()
	assert_eq(e.hp, 10000 - 35)
	assert_eq(_triggered("transistor_overclock"), 0)


func test_on_attack_always_draws_once() -> void:
	_put(TestSim.with_skill("transistor", "transistor_overclock"))
	_enemy_at(3, 0)
	_combat()
	var ref := DetRng.new(7, 3)
	ref.next_int(SimConst.BP)
	assert_eq(sim.state.combat_rng.state(), ref.state())


func test_crit_adds_difference() -> void:
	_put(TestSim.with_skill("cpu", "cpu_critical"))  # 84 (282), ×3.0
	var e := _enemy_at(3, 0)
	_combat()
	assert_eq(e.hp, 10000 - 84 - 168)


func test_aoe_burst_hits_radius() -> void:
	_put(TestSim.with_skill("server", "server_dataflood"))  # 600, ×0.4, 반경 1000 (307: 500·×1.0·1500 → 600·×0.4·1000)
	var target := _enemy_at(3, 0)
	var near := _enemy_at(4, 0)
	var far := _enemy_at(5, 0)
	_combat()
	assert_eq([target.hp, near.hp, far.hp], [10000 - 600 - 240, 10000 - 120, 10000], "307: 가장자리(1000) 적 240 × 50%")


## 282 §2: 전체 피해는 유닛 둘레 반경(2.5칸) 안의 적만 — 전에는 판 위 모두
func test_global_damage_hits_only_within_radius() -> void:
	_put(TestSim.with_skill("silicon", "gaming_pc_bsod", {"interval_ticks": 1, "mult_bp": 10000}))  # 실리콘 10, ×1.0, 반경 2500
	var a := _enemy_at(1, 0)  # (3,1)에서 2.24칸 — 실리콘 사거리(2칸) 밖, 반경 안
	var b := _enemy_at(0, 4)  # 4.24칸
	_combat()
	assert_eq(a.hp, 10000 - 5, "반경 안 — 301: 2236/2500 떨어져 55%")
	assert_eq(b.hp, 10000, "반경 밖은 안 맞는다")


func test_self_haste_shortens_next_interval() -> void:
	var u := _put(TestSim.with_skill("cpu", "cpu_burst", {"n": 1}))  # 22틱, 속도 ×2, 30틱
	_enemy_at(3, 0)
	_combat()
	assert_eq([u.buff_dmg_bp, u.buff_spd_bp, u.buff_ticks], [10000, 20000, 30])
	assert_eq(u.cooldown, 11)


func test_lifesteal_pays_owner_only() -> void:
	_put(TestSim.with_skill("silicon_wafer", "silicon_wafer_byproduct"), 1)
	_enemy_at(3, 0)
	var c0 := sim.state.players[0].coins
	var c1 := sim.state.players[1].coins
	_combat()
	assert_eq([sim.state.players[0].coins, sim.state.players[1].coins], [c0, c1 + 2])


func test_every_n_fires_on_nth_attack() -> void:
	var u := _put(TestSim.with_skill("capacitor", "capacitor_charge"))  # 24 (301), n=4, ×1.5
	var e := _enemy_at(3, 0)
	for i in 3:
		u.cooldown = 0
		_combat()
	assert_eq(e.hp, 10000 - 72)
	u.cooldown = 0
	_combat()
	assert_eq(e.hp, 10000 - 96 - 36)
	assert_eq(u.atk_count, 4)


func test_periodic_ally_buff_reaches_partner_units() -> void:
	var sup := _put(TestSim.with_skill("substrate", "substrate_assist", {"interval_ticks": 1}))  # 반경 2000
	var partner := _put(TestSim.defs().unit_by_id["silicon"], 1, 4, 1)
	var far := _put(TestSim.defs().unit_by_id["silicon"], 0, 6, 1)
	_combat()
	assert_eq([partner.buff_dmg_bp, partner.buff_spd_bp, partner.buff_ticks], [11000, 11000, 60])
	assert_eq(far.buff_ticks, 0)
	assert_eq(sup.buff_ticks, 0, "자기 자신은 제외")


func test_periodic_fires_on_interval() -> void:
	var u := _put(TestSim.with_skill("substrate", "substrate_assist"))  # 100틱 (141)
	var partner := _put(TestSim.defs().unit_by_id["silicon"], 1, 4, 1)
	for i in 99:
		_combat()
	assert_eq(partner.buff_ticks, 0)
	assert_eq(u.periodic_acc[0], 99)
	_combat()
	assert_eq(partner.buff_ticks, 60)
	assert_eq(u.periodic_acc[0], 0)


func test_periodic_slow_and_stun_radius() -> void:
	_put(TestSim.with_skills("cooling_sys", ["cooling_cryofield", "cooling_flashfreeze"], {"interval_ticks": 1}))
	var near := _enemy_at(3, 0)
	var far := _enemy_at(7, 4)
	_combat()
	assert_eq([near.slow_bp, near.slow_ticks, near.stun_ticks], [6000, 36, 18])
	assert_eq([far.slow_ticks, far.stun_ticks], [0, 0])


func test_on_attack_slow_and_stun_target() -> void:
	_put(TestSim.with_skills("silicon", ["resistor_strike", "diode_pulse"]))
	var e := _enemy_at(3, 0)
	var other := _enemy_at(4, 0)
	_combat()
	assert_eq([e.slow_bp, e.slow_ticks, e.stun_ticks], [6500, 40, 10])
	assert_eq([other.slow_ticks, other.stun_ticks], [0, 0])


func test_on_attack_stun_with_radius_hits_around_target() -> void:
	_put(TestSim.with_skill("silicon", "diode_pulse", {"radius": 1000}))
	var e := _enemy_at(3, 0)
	var near := _enemy_at(4, 0)
	var far := _enemy_at(5, 0)
	_combat()
	assert_eq([e.stun_ticks, near.stun_ticks, far.stun_ticks], [10, 10, 0])


## 282 §2: 연쇄가 한 번 튀는 거리는 rules.range_max(2500) 안 — 전에는 제한 없음
func test_chain_hops_within_range_max() -> void:
	_put(TestSim.with_skill("server", "drone_chain_missile", {"proc_bp": 10000, "hops": 5, "decay_bp": 7500}))  # 600 (307), 5번, ×0.75 (301 데이터는 3번 ×0.35)
	var target := _enemy_at(3, 0)
	var a := _enemy_at(1, 0)  # (3,0)에서 2칸
	var b := _enemy_at(0, 2)  # a(1,0)에서 거리² 5 → 2.24칸
	var far := _enemy_at(0, 4)  # b(0,2)에서 2칸
	var c := _enemy_at(7, 4)  # 어디서든 2.5칸 밖
	_combat()
	assert_eq(target.hp, 10000 - 600, "대상은 주 공격만")
	assert_eq(a.hp, 10000 - 450)
	assert_eq(b.hp, 10000 - 337)
	assert_eq(far.hp, 10000 - 252)
	assert_eq(c.hp, 10000, "2.5칸 넘게 떨어진 적에게는 튀지 않는다")


func test_execute_threshold() -> void:
	_put(TestSim.with_skill("silicon", "ssd_force_format"))  # 15% (141)
	var e := _enemy_at(3, 0, 1000)
	e.hp = 110
	_combat()
	assert_eq(e.hp, 0)
	var u2 := _put(TestSim.with_skill("silicon", "ssd_force_format"), 1, 4, 1)
	var e2 := _enemy_at(4, 0, 1000)
	e2.hp = 170
	u2.cooldown = 0
	e.hp = -1
	sim.state.events.clear()
	_combat()
	assert_eq(e2.hp, 160)


func test_on_kill_fires_once_per_attack() -> void:
	_put(TestSim.with_skills("silicon", ["transistor_overclock", "ssd_rebate"]))
	var e := _enemy_at(3, 0, 5)
	var c0 := sim.state.players[0].coins
	_combat()
	assert_eq(e.hp, -5, "죽은 뒤 스킬 피해는 무시")
	assert_eq(sim.state.players[0].coins, c0 + 2)
	assert_eq(_triggered("ssd_rebate"), 1)


func test_on_kill_not_fired_when_target_survives() -> void:
	_put(TestSim.with_skill("silicon", "ssd_rebate"))
	_enemy_at(3, 0)
	var c0 := sim.state.players[0].coins
	_combat()
	assert_eq(sim.state.players[0].coins, c0)


func test_proc_and_power_scale_with_grade_level() -> void:
	var u := _put(TestSim.defs().unit_by_id["conductor"])  # 등급 1, 2500 (141)
	var s: SkillDef = u.def.skills[0]
	assert_eq(SkillSystem.proc_chance(sim.state, sim.defs, u, s), 2500)
	assert_eq(SkillSystem.power_bp(sim.state, sim.defs, u), 10000)
	sim.state.players[0].grade_levels[1] = 2
	assert_eq(SkillSystem.proc_chance(sim.state, sim.defs, u, s), 2750)
	assert_eq(SkillSystem.power_bp(sim.state, sim.defs, u), 12000)


func test_power_scales_skill_damage() -> void:
	sim.state.players[0].grade_levels[2] = 2
	_put(TestSim.with_skill("transistor", "transistor_overclock"))  # 35 → 42, ×1.2
	var e := _enemy_at(3, 0)
	_combat()
	assert_eq(e.hp, 10000 - 42 - 50)


func test_skill_triggered_event() -> void:
	var u := _put(TestSim.with_skill("transistor", "transistor_overclock"))
	_enemy_at(3, 0)
	_combat()
	var found := false
	for ev in sim.state.events:
		if ev["type"] == SimConst.Ev.SKILL_TRIGGERED:
			assert_eq([ev["unit_id"], ev["skill_id"]], [u.id, "transistor_overclock"])
			found = true
	assert_true(found)


func test_support_unit_runs_periodic_only() -> void:
	_put(TestSim.with_skill("psu", "psu_overdrive", {"interval_ticks": 1}))  # 기절 반경 2500
	var e := _enemy_at(3, 0)
	_combat()
	assert_eq(e.hp, 10000)
	assert_eq(e.stun_ticks, 16)
	assert_false(TestSim.event_types(sim).has(SimConst.Ev.UNIT_ATTACK))


# ── 8r (121 §2): 연출용 이벤트 필드 ──

func _ev(skill_id: String) -> Dictionary:
	for ev in sim.state.events:
		if ev["type"] == SimConst.Ev.SKILL_TRIGGERED and ev["skill_id"] == skill_id:
			return ev
	return {}


func test_event_single_target_fields() -> void:
	_put(TestSim.with_skill("transistor", "transistor_overclock"))
	var e := _enemy_at(3, 0)
	_combat()
	var ev := _ev("transistor_overclock")
	assert_eq(ev["effect"], SimConst.Effect.BURST_DAMAGE)
	assert_eq(ev["target_id"], e.id)
	assert_eq(ev["hit_ids"], [e.id])
	assert_eq(ev["ally_ids"], [])


func test_event_aoe_hits_only_radius() -> void:
	_put(TestSim.with_skill("server", "server_dataflood"))
	var target := _enemy_at(3, 0)
	var near := _enemy_at(4, 0)
	_enemy_at(5, 0)
	_combat()
	var ev := _ev("server_dataflood")
	assert_eq(ev["hit_ids"], [target.id, near.id])
	assert_eq(ev["radius"], 1000)


func test_event_chain_hit_order() -> void:
	_put(TestSim.with_skill("server", "drone_chain_missile", {"proc_bp": 10000}))
	var target := _enemy_at(3, 0)
	var b := _enemy_at(0, 2)
	var a := _enemy_at(1, 0)
	_combat()
	assert_eq(_ev("drone_chain_missile")["hit_ids"], [target.id, a.id, b.id])


func test_event_global_hits_all_and_periodic_has_no_target() -> void:
	_put(TestSim.with_skill("silicon", "gaming_pc_bsod", {"interval_ticks": 1}))
	var a := _enemy_at(1, 0)
	_enemy_at(7, 4)
	var b := _enemy_at(5, 0)
	_combat()
	var ev := _ev("gaming_pc_bsod")
	assert_eq(ev["target_id"], -1)
	assert_eq(ev["hit_ids"], [a.id, b.id], "반경 2.5칸 안만 (282)")


func test_event_ally_buff_lists_allies() -> void:
	_put(TestSim.with_skill("substrate", "substrate_assist", {"interval_ticks": 1}))
	var partner := _put(TestSim.defs().unit_by_id["silicon"], 1, 4, 1)
	_put(TestSim.defs().unit_by_id["silicon"], 0, 6, 1)
	_combat()
	var ev := _ev("substrate_assist")
	assert_eq(ev["ally_ids"], [partner.id])
	assert_eq(ev["hit_ids"], [])


func test_event_periodic_area_status_hits() -> void:
	_put(TestSim.with_skills("cooling_sys", ["cooling_cryofield", "cooling_flashfreeze"], {"interval_ticks": 1}))
	var near := _enemy_at(3, 0)
	_enemy_at(7, 4)
	_combat()
	assert_eq(_ev("cooling_cryofield")["hit_ids"], [near.id])
	assert_eq(_ev("cooling_flashfreeze")["hit_ids"], [near.id])


func test_event_boost_and_coin_have_no_hits() -> void:
	_put(TestSim.with_skill("cpu", "cpu_burst", {"n": 1}))
	_put(TestSim.with_skill("silicon_wafer", "silicon_wafer_byproduct"), 1, 4, 1)
	var e := _enemy_at(3, 0)
	_combat()
	assert_eq(_ev("cpu_burst")["hit_ids"], [])
	assert_eq(_ev("cpu_burst")["target_id"], e.id)
	assert_eq(_ev("silicon_wafer_byproduct")["hit_ids"], [])
