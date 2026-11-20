extends SceneTree
## 유닛 실효 DPS (구현사항 301 §2): 스킬까지 넣은 초당 피해를 두 판에서 잰다 — 게임 코드는 그대로.
##   무리(crowd) = 보통 웨이브 하나(--wave, 기본 25)의 구성을 루프마다 그대로 스폰(죽지 않는 HP, 한 바퀴 돌면 뺌), 웨이브 시간(60초) 동안 들어간 피해 / 초
##   보스(boss)  = 보스 하나(기본 boss_commander, 기믹 끔 — 회복이 피해를 가리지 않게)가 내 루프를 돈다, --secs초 동안 그 보스에 들어간 피해 / 초
## 값은 플레이어 0 구역 칸마다 유닛 하나를 놓고 잰 칸 평균. 공격 타입(0 단일·1 범위·2 관통)별로 등급 안 단일 평균 대비 % 도 보인다.
## 사용: Godot --headless --path . -s tools/eff_dps.gd -- [--level=1] [--solo] [--wave=25] [--boss=boss_commander] [--secs=60]
##        [--only=gaming_pc,server] [--set=units.gaming_pc.damage=250 ...] (balance_audit.gd와 같은 메모리 안 고칠 안)
## 지원형(3)은 건너뛴다. 등급 강화(칩)는 0단계, 설비 없음.

const HP := 1000000000
const Audit := preload("res://tools/balance_audit.gd")


func _init() -> void:
	var solo := false
	var level := 1
	var wave_no := 25
	var boss_id := "boss_commander"
	var secs := 60
	var only: Array = []
	var sets: Array = []
	for a in OS.get_cmdline_user_args():
		if a == "--solo": solo = true
		elif a.begins_with("--level="): level = int(a.substr(8))
		elif a.begins_with("--wave="): wave_no = int(a.substr(7))
		elif a.begins_with("--boss="): boss_id = a.substr(7)
		elif a.begins_with("--secs="): secs = int(a.substr(7))
		elif a.begins_with("--only="): only = Array(a.substr(7).split(","))
		elif a.begins_with("--set="): sets.append(a.substr(6))
	var raw := DataFiles.load_raw()
	for st: String in sets:
		Audit._apply_set(raw, st)
	var defs := DefsLoader.build(raw)
	var rows: Array = []
	for u: UnitDef in defs.units:
		if u.attack_type == SimConst.AttackType.SUPPORT:
			continue
		if not only.is_empty() and not only.has(u.id):
			continue
		var crowd := 0.0
		var boss := 0.0
		var mdefs := defs.for_match(solo)
		var tiles: Array = mdefs.map.zone_tiles[0]
		for t in tiles:
			crowd += measure_crowd(defs, u.id, t, solo, level, wave_no)
			boss += measure_boss(defs, u.id, t, solo, level, boss_id, secs)
		rows.append({"g": u.grade, "id": u.id, "type": u.attack_type, "crowd": crowd / tiles.size(), "boss": boss / tiles.size()})
	# 등급마다 단일(0) 평균
	var ref := {}
	for g in 5:
		var c := 0.0
		var b := 0.0
		var n := 0
		for r: Dictionary in rows:
			if r["g"] == g and r["type"] == SimConst.AttackType.SINGLE:
				c += r["crowd"]
				b += r["boss"]
				n += 1
		ref[g] = [c / n, b / n] if n > 0 else [0.0, 0.0]
	print("eff_dps %s Lv%d crowd=W%d boss=%s %ds" % ["solo" if solo else "coop", level, wave_no, boss_id, secs])
	print("g id               type  crowd     boss   crowd%  boss%   (% = 등급 안 단일 평균 대비)")
	for r: Dictionary in rows:
		var rf: Array = ref[r["g"]]
		var cp: float = 100.0 * r["crowd"] / rf[0] if rf[0] > 0 else 0.0
		var bp: float = 100.0 * r["boss"] / rf[1] if rf[1] > 0 else 0.0
		print("%d %-16s %s %8.1f %8.1f  %5.0f  %5.0f" % [r["g"], r["id"], ["single", "splash", "pierce"][r["type"]], r["crowd"], r["boss"], cp, bp])
	for g in 5:
		print("ref G%d single avg crowd %.1f boss %.1f" % [g, ref[g][0], ref[g][1]])
	quit()


static func _sim(defs: Defs, id: String, tile: int, solo: bool, level: int) -> Simulation:
	var c := MatchConfig.new()
	c.seed_value = 1
	c.solo = solo
	c.unit_meta_levels = [{id: level}, {id: level}]
	var sim := Simulation.new()
	sim.init(c, defs)
	var u := sim.state.new_unit(sim.defs.unit_by_id[id], 0)
	u.tile = tile
	sim.state.players[0].tiles[u.tile] = u
	return sim


## 한 틱: 이동 → 기믹(과열 틱 포함) → 전투. 살아 있는 적의 HP 줄어든 합을 돌려준다 (only가 있으면 그 적만)
static func _tick(st: MatchState, md: Defs, only: EnemyState = null) -> int:
	var before: Array[int] = []
	for e in st.enemies:
		before.append(e.hp)
	st.events.clear()
	MovementSystem.step(st)
	GimmickSystem.step(st, md)
	CombatSystem.step(st, md)
	CarSystem.step(st, md)  # 345: 미니카 피해도 센다
	var d := 0
	for i in before.size():
		if only == null or st.enemies[i] == only:
			d += maxi(0, before[i] - st.enemies[i].hp)
	st.tick += 1
	return d


static func measure_crowd(defs: Defs, id: String, tile: int, solo: bool, level: int, wave_no: int) -> float:
	var sim := _sim(defs, id, tile, solo, level)
	var st := sim.state
	var md := sim.defs
	var wd: WaveDef = md.waves[wave_no - 1]
	var plan: Array = []  # [틱, 적 def]
	var ticks := md.rules.normal_wave_ticks
	# 307: 혼자 하기 맵(루프 하나)은 실제 판처럼 같은 적을 반 간격 늦게 한 줄 더 낸다 (WaveSystem.start_wave와 같은 규칙).
	# 전에는 한 줄만 내서 혼자 하기 무리가 실제의 절반 밀도였다 — 범위·관통 유닛 무리 값이 낮게 나왔다
	var extra := maxi(0, SimConst.SPAWN_STREAMS - md.map.loop_paths.size())
	for en: Dictionary in wd.entries:
		var ed: EnemyDef = md.enemies[int(en["enemy_index"])]
		var half := maxi(1, int(en["interval_ticks"]) / 2)
		for k in int(en["count"]):
			var t := int(en["delay_ticks"]) + k * int(en["interval_ticks"])
			plan.append([t, ed])
			for x in extra:
				plan.append([mini(t + (x + 1) * half, ticks - 1) if t < ticks else t + (x + 1) * half, ed])
	var total := 0
	for t in ticks:
		for p: Array in plan:
			if p[0] == t:
				for li in md.map.loop_paths.size():
					var e := WaveSystem.spawn_enemy(st, md, p[1], li, SimConst.BP, 1)
					e.hp = HP
					e.max_hp = HP
		total += _tick(st, md)
		# 한 바퀴를 돈 적은 뺀다 — 실제 판에서는 대개 한 번 지나가며 죽거나 줄어든다 (죽지 않는 적이 쌓여 무리가 끝없이 짙어지지 않게)
		var keep: Array[EnemyState] = []
		for e in st.enemies:
			if e.progress < md.map.loop_length[e.loop_id]:
				keep.append(e)
		st.enemies = keep
	return float(total) * SimConst.TICKS_PER_SEC / ticks


static func measure_boss(defs: Defs, id: String, tile: int, solo: bool, level: int, boss_id: String, secs: int) -> float:
	var sim := _sim(defs, id, tile, solo, level)
	var st := sim.state
	var md := sim.defs
	var src: EnemyDef = md.enemy_by_id[boss_id]
	var ed := EnemyDef.new()
	ed.index = src.index
	ed.id = src.id
	ed.max_hp = src.max_hp
	ed.speed_per_tick = src.speed_per_tick
	ed.reward = src.reward
	ed.is_boss = true
	var b := WaveSystem.spawn_enemy(st, md, ed, 0, SimConst.BP, 1)
	b.hp = HP
	b.max_hp = HP
	var total := 0
	for t in secs * SimConst.TICKS_PER_SEC:
		total += _tick(st, md, b)
	return float(total) / secs
