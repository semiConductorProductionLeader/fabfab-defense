extends SceneTree
## 유닛별 실제 초당 피해 재기 (구현사항 141 §2): 스킬까지 넣은 DPS를 등급·유닛마다 한 줄씩 찍는다.
## 사용: Godot --headless --path . -s tools/unit_dps.gd -- [--hp=3000] [--secs=60] [--level=1] [--grade-up=0] [--only=cpu,gpu] [--ref=transistor]
## 판: 혼자 하기 맵, 유닛 하나를 (1,1)에 놓고 바로 옆 경로 칸 (0,1)에 적을 1마리(단일) / 5마리(무리) 세운다.
## 적은 움직이지 않고(매 틱 기절), 죽으면 같은 자리에서 HP가 다시 찬다 (처치 스킬·즉사도 잰다). 웨이브는 돌리지 않는다.
## 지원형은 옆 칸 기준 유닛(transistor)의 DPS가 몇 % 느는지 (buff%)를 찍는다.

const REF_ALLY := "transistor"


func _init() -> void:
	var hp := 3000
	var secs := 60
	var level := 1
	var grade_up := 0
	var only: Array = []
	var ref := REF_ALLY
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hp="): hp = int(a.substr(5))
		elif a.begins_with("--secs="): secs = int(a.substr(7))
		elif a.begins_with("--level="): level = int(a.substr(8))
		elif a.begins_with("--grade-up="): grade_up = int(a.substr(11))
		elif a.begins_with("--only="): only = Array(a.substr(7).split(","))
		elif a.begins_with("--ref="): ref = a.substr(6)
	var defs := DefsLoader.build(DataFiles.load_raw())
	print("grade id              single    group5   (hp %d, %ds, Lv%d, grade+%d)" % [hp, secs, level, grade_up])
	for u: UnitDef in defs.units:
		if not only.is_empty() and not only.has(u.id):
			continue
		if u.attack_type == SimConst.AttackType.SUPPORT:
			var base := measure(defs, [ref], 1, hp, secs, level, grade_up)
			var with := measure(defs, [ref, u.id], 1, hp, secs, level, grade_up)
			var base5 := measure(defs, [ref], 5, hp, secs, level, grade_up)
			var with5 := measure(defs, [ref, u.id], 5, hp, secs, level, grade_up)
			print("%d %-16s buff %+5.1f%%  %+5.1f%%" % [u.grade, u.id, 100.0 * (with - base) / base, 100.0 * (with5 - base5) / base5])
		else:
			print("%d %-16s %8.1f  %8.1f" % [u.grade, u.id, measure(defs, [u.id], 1, hp, secs, level, grade_up), measure(defs, [u.id], 5, hp, secs, level, grade_up)])
	quit()


## ids[0]은 (1,1), ids[1]은 (2,1). 적 n마리를 (0,1)에. 초당 들어간 피해 (넘친 피해는 뺌)
static func measure(defs: Defs, ids: Array, n: int, hp: int, secs: int, level: int, grade_up: int) -> float:
	var c := MatchConfig.new()
	c.seed_value = 1
	c.solo = true
	var levels := {}
	for u: UnitDef in defs.units:
		levels[u.id] = level
	c.unit_meta_levels = [levels, levels]
	var sim := Simulation.new()
	sim.init(c, defs)
	var st := sim.state
	for g in st.players[0].grade_levels.size():
		st.players[0].grade_levels[g] = grade_up
	var tiles := [defs.map.tile_index(1, 1), defs.map.tile_index(2, 1)]
	for i in ids.size():
		var u := st.new_unit(defs.unit_by_id[ids[i]], 0)
		u.tile = tiles[i]
		st.players[0].tiles[u.tile] = u
	var path: Array = defs.map.loop_paths[0]
	var prog := posmod(path.find(Vector2i(0, 1)) - defs.map.loop_spawn_index[0], path.size()) * SimConst.TILE
	for i in n:
		var e := EnemyState.new()
		e.id = st.next_entity_id
		st.next_entity_id += 1
		e.def = defs.enemy_by_id["basic"]
		e.progress = prog
		e.hp = hp
		e.max_hp = hp
		st.enemies.append(e)
	var total := 0
	for t in secs * SimConst.TICKS_PER_SEC:
		var before: Array[int] = []
		for e in st.enemies:
			e.stun_ticks = 2
			before.append(e.hp)
		st.events.clear()
		MovementSystem.step(st)
		GimmickSystem.step(st, defs)
		CombatSystem.step(st, defs)
		CarSystem.step(st, defs)  # 345: 미니카 피해도 센다
		for i in st.enemies.size():
			var e := st.enemies[i]
			total += before[i] - maxi(e.hp, 0)
			if e.hp <= 0:
				e.hp = e.max_hp
		st.tick += 1
	return float(total) / secs
