extends GutTest
## 구현사항 143 §3: 레벨 해금 스킬. 해금은 유닛 주인의 레벨로 정하고, 기본 스킬 뒤 순서로 발동한다.
## 위 루프 경로: (7,0) → (0,0) → (0,4) → (7,4). 유닛은 (3,1).


func _sim(levels0: Dictionary, levels1: Dictionary = {}, solo := false) -> Simulation:
	var c := TestSim.config(5, solo)
	c.unit_meta_levels = [levels0, levels1]
	var sim := Simulation.new()
	sim.init(c, TestSim.defs())
	return sim


func _unlocks(sim: Simulation, p: int, id: String) -> int:
	return sim.state.players[p].unlock_counts[(sim.defs.unit_by_id[id] as UnitDef).index]


func test_unlock_counts_by_level() -> void:
	assert_eq(_unlocks(_sim({"silicon": 7}), 0, "silicon"), 0)
	assert_eq(_unlocks(_sim({"silicon": 8}), 0, "silicon"), 1)
	assert_eq(_unlocks(_sim({"gaming_pc": 15}), 0, "gaming_pc"), 1)
	assert_eq(_unlocks(_sim({"gaming_pc": 16}), 0, "gaming_pc"), 2)
	assert_eq(_unlocks(_sim({"gaming_pc": 99}), 0, "gaming_pc"), 2, "20으로 자름 (157)")


func test_solo_uses_first_levels_for_both() -> void:
	var sim := _sim({"silicon": 8}, {}, true)
	assert_eq(_unlocks(sim, 1, "silicon"), 1)


func test_active_skill_count_is_owner_based() -> void:
	var sim := _sim({"gaming_pc": 16}, {"gaming_pc": 8})
	var a := TestSim.give(sim, 0, "gaming_pc")
	var b := TestSim.give(sim, 1, "gaming_pc")
	assert_eq(CombatSystem.active_skill_count(sim.state, a), 5)
	assert_eq(CombatSystem.active_skill_count(sim.state, b), 4)
	var c := TestSim.give(_sim({}), 0, "gaming_pc")
	assert_eq(c.periodic_acc.size(), 5, "주기 칸은 전체 스킬 수")


## 해금된 주기 스킬(ram_dump, 7초마다 전체 피해)만 돈다: Lv8 주인 것은 발동, Lv7은 (157) 발동하지 않는다
func _ram_dump_fires(level: int) -> int:
	var sim := _sim({"ram": level})
	var u := TestSim.put(sim, 0, "ram", TestSim.tile(sim, 3, 1))
	var e := TestSim.add_enemy(sim, "basic", 0, TestSim.progress_at(sim, 0, 7, 4), 100000)
	var n := 0
	for i in 140:
		sim.state.events.clear()
		CombatSystem.step(sim.state, sim.defs)
		for ev in sim.state.events:
			if ev["type"] == SimConst.Ev.SKILL_TRIGGERED and ev["skill_id"] == "ram_dump":
				n += 1
	assert_not_null(u)
	assert_not_null(e)
	return n


func test_unlocked_periodic_skill_fires() -> void:
	assert_eq(_ram_dump_fires(7), 0)
	assert_eq(_ram_dump_fires(8), 1)


## 해금 수가 다르면 해시가 다르다 (143 §3)
func test_unlock_counts_in_hash() -> void:
	var a := _sim({"silicon": 7})
	var b := _sim({"silicon": 8})
	# 레벨이 다르면 meta_bonus도 다르니, 보너스를 같게 맞추고 해금 수만 다르게 한다
	b.state.players[0].meta_bonus = a.state.players[0].meta_bonus.duplicate(true)
	assert_ne(a.compute_hash(), b.compute_hash())
