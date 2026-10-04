extends GutTest
## 구현사항 13 §3, 113 §1: 영구 강화 효과 (Sim). 레벨마다 피해 ×1.1 (복리), 구간 보너스는 그 위에 곱한다


func _sim(levels0: Dictionary, levels1: Dictionary = {}, solo: bool = false) -> Simulation:
	var c := TestSim.config(5, solo)
	c.unit_meta_levels = [levels0, levels1]
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	return sim


func _bonus(sim: Simulation, p: int, id: String) -> Array:
	return sim.state.players[p].meta_bonus[(sim.defs.unit_by_id[id] as UnitDef).index]


func test_level_one_has_no_bonus() -> void:
	var sim := _sim({})
	assert_eq(_bonus(sim, 0, "silicon"), [0, 0, 0, 0])
	assert_eq(_bonus(_sim({"silicon": 1}), 0, "silicon"), [0, 0, 0, 0])


## 113 §1: 레벨 몫은 복리 1.1^(L−1) (정수, 단계마다 버림), 구간 피해는 (1 + 구간 합)으로 곱한다
func test_every_level_raises_damage() -> void:
	assert_eq(_bonus(_sim({"silicon": 2}), 0, "silicon"), [1000, 0, 0, 0])
	assert_eq(_bonus(_sim({"silicon": 4}), 0, "silicon"), [4641, 0, 0, 0], "13310 × 1.1 (4레벨 구간, 161)")
	assert_eq(_bonus(_sim({"silicon": 5}), 0, "silicon"), [6105, 0, 0, 0], "14641 × 1.1")


## 최종 리뷰 I-1: 피해가 낮은 유닛(copper 8, gold 9)도 레벨마다 피해가 적어도 1 오른다 (정수 나눗셈 버림)
func test_every_level_raises_damage_even_for_weak_units() -> void:
	for id in ["copper", "gold", "silicon"]:
		var prev := -1
		for lv in range(1, 21):
			var sim := _sim({id: lv})
			var d := CombatSystem.unit_damage(sim.state, sim.defs, TestSim.give(sim, 0, id))
			assert_gt(d, prev, "%s Lv %d" % [id, lv])
			prev = d


func test_milestones_accumulate() -> void:
	# (1 + 레벨 복리) × (1 + 구간 피해) − 1. 구간 (161 §1): 4 피해 1000, 8 스킬 해금(숫자 없음), 12 속도, 16 커먼 위력 2000, 20 피해·속도 (143 §2)
	assert_eq(_bonus(_sim({"silicon": 3}), 0, "silicon"), [2100, 0, 0, 0], "3레벨은 구간 없음")
	assert_eq(_bonus(_sim({"silicon": 4}), 0, "silicon"), [4641, 0, 0, 0])
	assert_eq(_bonus(_sim({"silicon": 8}), 0, "silicon"), [11434, 0, 0, 0], "8레벨은 스킬 해금만")
	assert_eq(_bonus(_sim({"silicon": 12}), 0, "silicon"), [21379, 1000, 0, 0])
	assert_eq(_bonus(_sim({"silicon": 16}), 0, "silicon"), [35939, 1000, 2000, 0], "16레벨 스킬 위력 +20%")
	assert_eq(_bonus(_sim({"silicon": 20}), 0, "silicon"), [63371, 2000, 2000, 0])


func test_legendary_unique_bonus() -> void:
	# 143 §2, 161 §1: 전설의 8·16레벨은 둘 다 스킬 해금 (숫자 보너스 없음)
	assert_eq(_bonus(_sim({"server": 8}), 0, "server"), [11434, 0, 0, 0])
	assert_eq(_bonus(_sim({"server": 16}), 0, "server"), [21664, 1000, 0, 0], "297: 9레벨부터 ×1.05")
	assert_eq(_bonus(_sim({"drone": 20}), 0, "drone"), [31985, 2000, 0, 0], "297: 9레벨부터 ×1.05")


## 297: 전설만 9레벨부터 레벨마다 ×1.05 (8레벨까지·다른 등급은 ×1.1 그대로). 단계마다 버림
func test_legendary_late_growth() -> void:
	# 1.1^7 = 19486 (8레벨까지 같음) → × 1.05: 20460 (9) · 23684 (12) · 26111 (14). 4레벨 구간 ×1.1, 12레벨 공격속도 +10% 그대로
	assert_eq(_bonus(_sim({"gaming_pc": 9}), 0, "gaming_pc"), [12506, 0, 0, 0])
	assert_eq(_bonus(_sim({"gaming_pc": 12}), 0, "gaming_pc"), [16052, 1000, 0, 0])
	assert_eq(_bonus(_sim({"gaming_pc": 14}), 0, "gaming_pc"), [18722, 1000, 0, 0], "Lv14 ≈ 2.87배 (전 3.80배)")
	assert_eq(_bonus(_sim({"silicon": 14}), 0, "silicon"), _bonus(_sim({"tungsten": 14}), 0, "tungsten"), "커먼·언커먼은 그대로")
	assert_eq(_bonus(_sim({"tungsten": 14}), 0, "tungsten")[0], 27967, "1.1^13 단계마다 버림 → × 1.1 − 1")
	# 레벨마다 피해가 오르는 것은 그대로 (전설도)
	var prev := -1
	for lv in range(1, 21):
		var b: int = _bonus(_sim({"gaming_pc": lv}), 0, "gaming_pc")[0]
		assert_gt(b, prev, "gaming_pc Lv %d" % lv)
		prev = b


func test_damage_and_interval_apply_bonus() -> void:
	var base := _sim({})
	var up := _sim({"tungsten": 20})
	var u0 := TestSim.give(base, 0, "tungsten")
	var u1 := TestSim.give(up, 0, "tungsten")
	var d0 := CombatSystem.unit_damage(base.state, base.defs, u0)
	assert_eq(CombatSystem.unit_damage(up.state, up.defs, u1), d0 * 73371 / 10000)
	var i0 := CombatSystem.attack_interval(base.state, u0)
	assert_eq(i0, u0.def.attack_interval_ticks)
	assert_eq(CombatSystem.attack_interval(up.state, u1), i0 * 10000 / 12000)


func test_skill_power_and_proc_apply_bonus() -> void:
	var sim := _sim({"doping": 16})
	var u := TestSim.give(sim, 0, "doping")
	var s: SkillDef = u.def.skills[0]
	assert_eq(SkillSystem.power_bp(sim.state, sim.defs, u), 12000)
	assert_eq(SkillSystem.proc_chance(sim.state, sim.defs, u, s), s.proc_bp, "확률 보너스는 없다 (143)")


func test_bonus_uses_owner_levels() -> void:
	var sim := _sim({"tungsten": 15}, {})
	var mine := TestSim.give(sim, 0, "tungsten")
	var theirs := TestSim.give(sim, 1, "tungsten")
	assert_gt(CombatSystem.unit_damage(sim.state, sim.defs, mine), CombatSystem.unit_damage(sim.state, sim.defs, theirs))
	var rev := _sim({}, {"tungsten": 15})
	var a := TestSim.give(rev, 0, "tungsten")
	assert_eq(CombatSystem.unit_damage(rev.state, rev.defs, a), a.def.damage)


func test_meta_bonus_in_hash() -> void:
	assert_ne(_sim({"tungsten": 3}).compute_hash(), _sim({}).compute_hash())
	assert_ne(_sim({}, {"tungsten": 3}).compute_hash(), _sim({}).compute_hash())
	assert_eq(_sim({"tungsten": 3}).compute_hash(), _sim({"tungsten": 3}).compute_hash())


func test_levels_clamped_and_unknown_ignored() -> void:
	assert_eq(_bonus(_sim({"silicon": 99}), 0, "silicon"), [63371, 2000, 2000, 0])
	assert_eq(_bonus(_sim({"silicon": -4}), 0, "silicon"), [0, 0, 0, 0])
	var sim := _sim({"no_such_unit": 10})
	assert_eq(_bonus(sim, 0, "silicon"), [0, 0, 0, 0])
