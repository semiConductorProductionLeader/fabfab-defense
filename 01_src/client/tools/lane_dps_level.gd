extends SceneTree
## 영구 레벨별 길 위 초당 피해 (구현사항 284 §1): lane_dps.gd(282 §4)와 같은 판에 영구 레벨(--level, 스킬 해금·구간 보너스 포함)을 넣는다.
## lane_dps.gd는 1레벨만 잰다. 게임 코드는 그대로.
## 사용: Godot --headless --path . -s tools/lane_dps_level.gd -- [--level=1] [--solo] [--gap=1000] [--secs=120] [--only=cpu,gpu]
##        [--set=skills.gaming_pc_gpu_flare.mult_bp=20000 ...] (balance_audit.gd와 같은 메모리 안 고칠 안)
## 판: 협동 맵(기본) 또는 혼자 하기 맵. 유닛 하나를 플레이어 0 구역의 칸마다 놓고, 모든 루프에 `gap` ms마다
## 첫 한 바퀴 동안 기본 적(죽지 않는 HP)을 스폰해 길에 고르게 깔고, 그 뒤 `secs`초 동안 들어간 피해를 잰다.
## 줄마다: 구역 칸 평균 DPS, 가장 좋은 칸 DPS, 가장 좋은 칸. 지원형은 건너뛴다 (버프는 unit_dps.gd).

const HP := 1000000000
const Audit := preload("res://tools/balance_audit.gd")


func _init() -> void:
	var solo := false
	var gap_ms := 1000
	var secs := 120
	var only: Array = []
	var level := 1
	var sets: Array = []
	for a in OS.get_cmdline_user_args():
		if a == "--solo": solo = true
		elif a.begins_with("--gap="): gap_ms = int(a.substr(6))
		elif a.begins_with("--secs="): secs = int(a.substr(7))
		elif a.begins_with("--only="): only = Array(a.substr(7).split(","))
		elif a.begins_with("--level="): level = int(a.substr(8))
		elif a.begins_with("--set="): sets.append(a.substr(6))
	var raw := DataFiles.load_raw()
	for st: String in sets:
		Audit._apply_set(raw, st)
	var defs := DefsLoader.build(raw)
	print("grade id              avg_dps   best_dps  best_tile  (%s, gap %dms, %ds, Lv%d)" % ["solo" if solo else "coop", gap_ms, secs, level])
	for u: UnitDef in defs.units:
		if u.attack_type == SimConst.AttackType.SUPPORT:
			continue
		if not only.is_empty() and not only.has(u.id):
			continue
		var sum := 0.0
		var best := -1.0
		var best_tile := Vector2i.ZERO
		var mdefs := defs.for_match(solo)
		var tiles: Array = mdefs.map.zone_tiles[0]
		for t in tiles:
			var v := measure(defs, u.id, t, solo, gap_ms, secs, level)
			sum += v
			if v > best:
				best = v
				best_tile = Vector2i(t % mdefs.map.cols, t / mdefs.map.cols)
		print("%d %-16s %8.1f  %8.1f  %s" % [u.grade, u.id, sum / tiles.size(), best, str(best_tile)])
	quit()


## 유닛 id(영구 레벨 level)를 칸 tile에 놓고 길 흐름에 넣은 피해 / 초
static func measure(defs: Defs, id: String, tile: int, solo: bool, gap_ms: int, secs: int, level: int) -> float:
	var c := MatchConfig.new()
	c.seed_value = 1
	c.solo = solo
	c.unit_meta_levels = [{id: level}, {id: level}]
	var sim := Simulation.new()
	sim.init(c, defs)
	var st := sim.state
	var md := sim.defs
	var u := st.new_unit(md.unit_by_id[id], 0)
	u.tile = tile
	st.players[0].tiles[u.tile] = u
	var basic: EnemyDef = md.enemy_by_id["basic"]
	var gap := maxi(1, DefsLoader.ms_to_ticks(gap_ms))
	var lap_ticks: int = md.map.loop_length[0] / maxi(1, basic.speed_per_tick)
	var total := 0
	for t in lap_ticks + secs * SimConst.TICKS_PER_SEC:
		if t < lap_ticks and t % gap == 0:
			for li in md.map.loop_paths.size():
				var e := WaveSystem.spawn_enemy(st, md, basic, li, SimConst.BP, 1)
				e.hp = HP
				e.max_hp = HP
		var before: Array[int] = []
		for e in st.enemies:
			before.append(e.hp)
		st.events.clear()
		MovementSystem.step(st)
		GimmickSystem.step(st, md)
		CombatSystem.step(st, md)
		CarSystem.step(st, md)  # 345: 미니카 피해도 센다
		if t >= lap_ticks:
			for i in before.size():
				total += before[i] - st.enemies[i].hp
		st.tick += 1
	return float(total) / secs
