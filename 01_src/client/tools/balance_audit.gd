extends SceneTree
## 밸런스 점검 (구현사항 284): BalanceBot으로 판을 돌리며 판 안 코인 흐름·보스 처치 시간·협동 처치 몫을 웨이브마다 잰다.
## balance_sim.gd는 도달 웨이브만 본다. 이 도구는 같은 봇 결정(_think)을 그대로 쓰고 기록만 더한다 (게임 코드는 안 바꿈).
## 사용: Godot --headless --path . -s tools/balance_audit.gd -- [--solo] [--grades=13,12,10,9,8] [--grades2=1,1,1,1,1]
##        [--afk2] [--relics=0] [--seeds=1,2,3] [--max=50] [--detail] [--recipe] [--target=gaming_pc] [--lv=gaming_pc:14,server:4]
## --recipe: 조합 봇 (전설 하나를 목표로 재료를 고르고 지킨다, 공격형 전설 5종을 돌아가며). 기본 봇(BalanceBot)은 거의 언커먼만 쌓는다
## --target: 조합 봇의 첫 목표 전설 (294, 그 뒤는 돌아가며). --lv: 유닛별 영구 레벨 덮어쓰기 (두 플레이어 모두, --grades 위에)
## --grades2: 협동에서 플레이어 1의 등급 레벨 (없으면 --grades와 같음). --afk2: 플레이어 1이 아무것도 안 함 (캐리 확인)
## --relics: 설비 7종 모두 이 레벨 (웨이퍼 이송 로봇은 5에서 자름)
## --set=경로=값 (여러 번): 데이터 파일은 그대로 두고 메모리에서만 바꿔 고칠 안을 잰다. 경로는 파일.항목.키 —
##   목록 항목은 id(units·enemies) 또는 wave 번호(waves)로 찾는다. 예: --set=waves.40.hp_bp=72000 --set=units.server.damage=520
##   --set=rules.boss_time_limit_ms=130000 --set=waves.28.hp_bp=110000
## 한 줄 요약: 도달, 결과, 보스 처치 초(10·20·30·40·50, -=시간 초과/못 감), 플레이어별 처치 몫(막타 기준)·동료 루프 처치 몫,
##   번 코인·웨이브 끝 평균 남은 코인·슬롯·칩 뽑기 횟수·칩 강화 단계·남은 칩·최고 등급 배치 수
## --detail: 웨이브마다 코인·칩·배치 등급 수·최고 카운터
## 301: --preset=f2p_d7 (서버 운영자 프리셋 admin/presets.json의 unit_levels를 두 플레이어 모두에 — 없는 유닛은 1, --lv가 그 위에),
##   --freeze=20 (그 웨이브부터 플레이어 0이 아무것도 안 함 — "20웨이브부터 슬롯을 안 돌림" 사용자 판),
##   요약 끝에 유닛별 처치 몫 top (막타 기준, 모든 플레이어 합)
## 342: --mods=rich_start,fast_waves (오늘의 도전 수정자 — config.modifiers, DailyRules)

const BOSS_WAVES := [10, 20, 30, 40, 50]


class AuditBot extends BalanceBot:
	var afk: Array = []
	## true = 조합 봇: 전설 하나를 목표로 정해 그 재료 트리를 슬롯에서 고르고 지킨다 (기본 봇은 언커먼만 쌓는다)
	var recipe := false
	var _recipe_of := {}
	var _legends: Array = []
	var _built := [0, 0]
	## --target: 첫 목표를 이 전설로, 만든 뒤에는 돌아가며 (294 — 한 전설에 몰아 키운 사람)
	var fixed_target := ""
	## 301 --freeze: 이 웨이브부터 플레이어 0은 명령을 내지 않는다 (0 = 끔)
	var freeze_wave := 0

	func _init(config: MatchConfig, defs: Defs, afk_players: Array, recipe_mode: bool) -> void:
		super(config, defs)
		afk = afk_players
		recipe = recipe_mode
		for r: RecipeDef in sim.defs.recipes:
			_recipe_of[r.result] = r
		for u: UnitDef in sim.defs.units:
			if u.grade == 4 and u.attack_type != SimConst.AttackType.SUPPORT:
				_legends.append(u.id)

	func think_for(p: PlayerState) -> PackedInt32Array:
		if afk.has(p.id):
			return PackedInt32Array()
		if freeze_wave > 0 and p.id == 0 and sim.state.wave.number >= freeze_wave:
			return PackedInt32Array()
		return _think(p) if not recipe else _think_recipe(p)

	func target(p: PlayerState) -> String:
		if fixed_target != "" and _built[p.id] == 0:
			return fixed_target
		return _legends[(p.id * 2 + _built[p.id]) % _legends.size()]

	## 목표 전설까지 모자란 기본 재료 {id: 수}와 지킬 유닛 {unit_id: true}
	func plan(p: PlayerState) -> Dictionary:
		var inv := RecipeSystem._candidates(p)
		var used := {}
		var missing := {}
		var tree := {}
		_need(target(p), inv, used, missing, tree)
		# 294 §6 고침: 목표 전설을 실제로 가졌을 때만 다음 목표로 (전: 기본 재료만 모이면 조합 전에 넘어가 전설이 늦었다)
		if missing.is_empty() and tree.is_empty():
			_built[p.id] += 1
			used = {}
			missing = {}
			tree = {}
			_need(target(p), inv, used, missing, tree)
		## tree: 아직 없어 만들어야 하는 조합 결과 {id: 수}
		return {"missing": missing, "keep": used, "tree": tree}

	func _need(id: String, inv: Array, used: Dictionary, missing: Dictionary, tree: Dictionary) -> void:
		for u: UnitState in inv:
			if u.def.id == id and not used.has(u.id):
				used[u.id] = true
				return
		if _recipe_of.has(id):
			tree[id] = int(tree.get(id, 0)) + 1
			for ing in (_recipe_of[id] as RecipeDef).ingredients:
				_need(ing, inv, used, missing, tree)
		else:
			missing[id] = missing.get(id, 0) + 1

	func _think_recipe(p: PlayerState) -> PackedInt32Array:
		var s := p.controlled_by
		var pl := plan(p)
		var missing: Dictionary = pl["missing"]
		var keep: Dictionary = pl["keep"]
		if not p.pending_slot.is_empty():
			var best := -1
			var best_v := -1.0
			for i in p.pending_slot.size():
				var d: UnitDef = sim.defs.unit_by_id[p.pending_slot[i]]
				var v: float = int(missing.get(d.id, 0)) * 10000.0 + _score(d)
				if v > best_v:
					best_v = v
					best = i
			return Cmd.make(Cmd.PICK_SLOT, s, p.id, best)
		for r: RecipeDef in sim.defs.recipes:
			if (pl["tree"] as Dictionary).has(r.result) and not RecipeSystem.is_locked(sim.state, sim.defs, r) and RecipeSystem.find_ingredients(p, r).size() == r.ingredients.size():  # 303 잠금
				return Cmd.make(Cmd.COMBINE, s, p.id, r.index)
		var g := _upgrade_grade(p)
		if g >= 0:
			return Cmd.make(Cmd.UPGRADE_GRADE, s, p.id, g)
		var bi := _best_bench(p)
		if bi >= 0:
			for t in _tile_rank[p.id]:
				if not p.tiles.has(t):
					return Cmd.make(Cmd.PLACE, s, p.id, bi, t)
			var weak := _weakest_tile(p)
			if weak >= 0 and _score(p.bench[bi].def) > _score(p.tiles[weak].def):
				if p.first_empty_bench() >= 0:
					return Cmd.make(Cmd.UNPLACE, s, p.id, weak)
				var loc := _cheapest(p, keep, _score(p.bench[bi].def))
				if loc != 999999:
					return Cmd.make(Cmd.SELL, s, p.id, loc)
		if ChipSystem.cost(sim.defs, p) < SlotSystem.cost(sim.defs, p) and p.coins >= ChipSystem.cost(sim.defs, p):
			return Cmd.make(Cmd.DRAW_CHIPS, s, p.id)
		if p.coins >= SlotSystem.cost(sim.defs, p) and p.first_empty_bench() >= 0:
			return Cmd.make(Cmd.SPIN_SLOT, s, p.id)
		if p.first_empty_bench() < 0:
			var loc := _cheapest(p, keep, 1.0e9, true)
			# 다 지키는 재료로 막혔고 코인이 남으면 보관함의 가장 약한 커먼·언커먼을 판다 (사람도 재료를 갈아 끼운다)
			if loc == 999999 and p.coins >= 2 * SlotSystem.cost(sim.defs, p):
				loc = _cheapest(p, {}, 2000.0, true)
			if loc != 999999:
				return Cmd.make(Cmd.SELL, s, p.id, loc)
		var keep_c := SlotSystem.cost(sim.defs, p) if p.first_empty_bench() >= 0 else 0
		if p.coins >= ChipSystem.cost(sim.defs, p) + keep_c:
			return Cmd.make(Cmd.DRAW_CHIPS, s, p.id)
		return PackedInt32Array()

	## 지키지 않는 유닛 중 가장 약한 것의 위치 (보관함 = 음수). 유니크 이상은 팔지 않는다. 없으면 999999
	func _cheapest(p: PlayerState, keep: Dictionary, below: float, bench_only: bool = false) -> int:
		var loc := 999999
		var lo := below
		for i in p.bench.size():
			var u := p.bench[i]
			if u != null and not keep.has(u.id) and u.def.grade < 3 and _score(u.def) < lo:
				lo = _score(u.def)
				loc = Cmd.bench_location(i)
		if bench_only:
			return loc
		for t in p.tiles:
			var u: UnitState = p.tiles[t]
			if not keep.has(u.id) and u.def.grade < 3 and _score(u.def) < lo:
				lo = _score(u.def)
				loc = t
		return loc


func _init() -> void:
	var solo := false
	var seeds := [1, 2, 3]
	var max_wave := -1
	var grades := [1, 1, 1, 1, 1]
	var grades2 := []
	var afk2 := false
	var relics := 0
	var detail := false
	var recipe := false
	var sets: Array = []
	var lvs := {}
	var tgt := ""
	var freeze := 0
	var preset := ""
	var mods := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preset="):
			preset = a.substr(9)
			var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../server/src/main/resources/admin/presets.json"))
			for pr: Dictionary in doc["presets"]:
				if pr["name"] == a.substr(9):
					for u: Dictionary in DataFiles.load_raw()["units"]:
						if not lvs.has(u["id"]):
							lvs[u["id"]] = int((pr["unit_levels"] as Dictionary).get(u["id"], 1))
			assert(not lvs.is_empty(), "프리셋 없음: " + a)
	for a in OS.get_cmdline_user_args():
		if a == "--solo": solo = true
		elif a == "--afk2": afk2 = true
		elif a == "--detail": detail = true
		elif a == "--recipe": recipe = true
		elif a.begins_with("--set="): sets.append(a.substr(6))
		elif a.begins_with("--target="): tgt = a.substr(9)
		elif a.begins_with("--lv="):
			for kv in a.substr(5).split(","):
				lvs[kv.split(":")[0]] = int(kv.split(":")[1])
		elif a.begins_with("--freeze="): freeze = int(a.substr(9))
		elif a.begins_with("--max="): max_wave = int(a.substr(6))
		elif a.begins_with("--relics="): relics = int(a.substr(9))
		elif a.begins_with("--grades="): grades = _ints(a.substr(9))
		elif a.begins_with("--grades2="): grades2 = _ints(a.substr(10))
		elif a.begins_with("--seeds="): seeds = _ints(a.substr(8))
		elif a.begins_with("--mods="): mods = a.substr(7).split(",", false)
	if grades2.is_empty():
		grades2 = grades
	var raw := DataFiles.load_raw()
	for st: String in sets:
		_apply_set(raw, st)
	var defs := DefsLoader.build(raw)
	for sd in seeds:
		var c := BalanceBot.config(sd, solo, 1, 0, grades)
		c.modifiers = mods
		for k in lvs:
			c.unit_meta_levels[0][k] = lvs[k]
		var lv2 := {}
		for u: UnitDef in defs.units:
			lv2[u.id] = int(grades2[u.grade])
		for k in lvs:
			lv2[k] = lvs[k]
		if not solo:
			c.unit_meta_levels = [c.unit_meta_levels[0], lv2]
		if relics > 0:
			for i in 2:
				var rl := {}
				for f in defs.relics:
					rl[f["id"]] = mini(relics, int(f["max_level"]))
				c.relic_levels[i] = rl
		var bot := AuditBot.new(c, defs, [1] if afk2 and not solo else [], recipe)
		bot.fixed_target = tgt
		bot.freeze_wave = freeze
		var r := run(bot, max_wave)
		var tag := "%s%s s%d G%s%s%s R%d%s%s%s" % ["solo" if solo else "coop", "/recipe" if recipe else "", sd, _g(grades), "" if solo else "/" + _g(grades2),
				" afk2" if afk2 else "", relics, "" if sets.is_empty() else " set" + str(sets), "" if lvs.is_empty() else (" preset " + preset if preset != "" else " lv" + str(lvs)),
				"" if tgt == "" else " target " + tgt, ]
		if freeze > 0:
			tag += " freeze W%d" % freeze
		if not mods.is_empty():
			tag += " mods " + ",".join(mods)
		print(tag + "  " + r["summary"])
		if detail:
			print(r["detail"])
	quit()


## "파일.항목.키=값" 하나를 raw에 쓴다 (정수 값)
static func _apply_set(raw: Dictionary, spec: String) -> void:
	var kv := spec.split("=")
	var path := kv[0].split(".")
	var node: Variant = raw
	for i in path.size() - 1:
		node = _child(node, path[i])
		assert(node != null, "--set 경로 없음: " + spec)
	var last := path[path.size() - 1]
	if node is Array:
		node[int(last)] = int(kv[1])
	else:
		assert((node as Dictionary).has(last), "--set 키 없음: " + spec)
		node[last] = int(kv[1])


static func _child(node: Variant, key: String) -> Variant:
	if node is Dictionary:
		return node.get(key)
	for it in node:
		if it is Dictionary and (str(it.get("id", "")) == key or (it.has("wave") and str(it["wave"]) == key)):
			return it
	return node[int(key)] if key.is_valid_int() and int(key) < node.size() else null


static func _ints(s: String) -> Array:
	return Array(s.split(",")).map(func(x: String) -> int: return int(x))


static func _g(a: Array) -> String:
	return ".".join(a.map(func(x: int) -> String: return str(x)))


## 판 하나를 끝까지 (또는 max_wave 끝까지). BalanceBot.run과 같은 순서로 명령을 낸다
static func run(bot: AuditBot, max_wave: int) -> Dictionary:
	var sim := bot.sim
	var st := sim.state
	var md := sim.defs
	if max_wave < 0:
		max_wave = md.rules.wave_count
	var n_p := st.players.size()
	var earned := [0, 0]
	var spins0 := [0, 0]
	var kills_by := [0, 0]
	var cross := [0, 0]  # 내 유닛이 동료 루프 적을 막타
	var kills_loop := [0, 0]
	var owner_of := {}
	var last_hit := {}
	var last_unit := {}
	var unit_def := {}
	var kills_unit := {}
	var boss_start := -1
	var boss_secs := {}
	var coin_end_sum := [0, 0]
	var waves_seen := 0
	var rows: Array[String] = []
	var wave_peak := 0
	var last_wave := 0
	var first_legend_wave := 0
	var spend_slot := [0, 0]
	var spend_chip := [0, 0]
	while st.outcome == SimConst.Outcome.NONE:
		var cmds: Array = []
		var pre_cost := []
		if st.tick % BalanceBot.THINK_TICKS == 0:
			for p in st.players:
				if p.controlled_by >= 0 and p.id < md.map.zone_tiles.size():
					var cm := bot.think_for(p)
					if not cm.is_empty():
						cmds.append(cm)
		for p in st.players:
			pre_cost.append([p.spin_count, p.draw_count, SlotSystem.cost(md, p), ChipSystem.cost(md, p)])
		sim.step_tick(cmds)
		for i in n_p:
			var p := st.players[i]
			if p.spin_count > pre_cost[i][0]:
				spend_slot[i] += pre_cost[i][2]
			if p.draw_count > pre_cost[i][1]:
				spend_chip[i] += pre_cost[i][3]
		wave_peak = maxi(wave_peak, st.enemies.size())
		for e in st.events:
			match e["type"]:
				SimConst.Ev.UNIT_ATTACK:
					last_hit[e["target_id"]] = _owner(st, owner_of, e["unit_id"])
					last_unit[e["target_id"]] = _def_id(st, unit_def, e["unit_id"])
				SimConst.Ev.SKILL_TRIGGERED:
					var o := _owner(st, owner_of, e["unit_id"])
					var du := _def_id(st, unit_def, e["unit_id"])
					for hid in e.get("hit_ids", []):
						last_hit[hid] = o
						last_unit[hid] = du
				SimConst.Ev.ENEMY_KILLED:
					var ed: EnemyDef = md.enemy_by_id[e["def_id"]]
					# 코인: 협동은 각자 한 몫, 혼자 하기는 플레이어 0이 두 몫
					if sim.state.players[1].controlled_by < 0:
						earned[0] += ed.reward * 2
					else:
						earned[0] += ed.reward
						earned[1] += ed.reward
					var lp: int = e["loop"]
					kills_loop[mini(lp, 1)] += 1
					var o: int = last_hit.get(e["enemy_id"], -1)
					var ku: String = last_unit.get(e["enemy_id"], "")
					if ku != "":
						kills_unit[ku] = int(kills_unit.get(ku, 0)) + 1
					if o >= 0:
						kills_by[o] += 1
						if md.map.loop_paths.size() > 1 and o != lp:
							cross[o] += 1
				SimConst.Ev.WAVE_STARTED:
					if e["boss"]:
						boss_start = st.tick
				SimConst.Ev.BOSS_CLEARED:
					boss_secs[e["wave"]] = float(st.tick - boss_start) / SimConst.TICKS_PER_SEC
		if first_legend_wave == 0:
			for p in st.players:
				for u in p.tiles.values():
					if u.def.grade == 4:
						first_legend_wave = st.wave.number
		if st.wave.number != last_wave:
			if last_wave > 0:
				waves_seen += 1
				for i in n_p:
					coin_end_sum[i] += st.players[i].coins
				rows.append(_row(st, last_wave, wave_peak))
			wave_peak = 0
			last_wave = st.wave.number
			if last_wave > max_wave:
				break
	if st.outcome != SimConst.Outcome.NONE:
		rows.append(_row(st, st.wave.number, wave_peak))
	var bs: Array[String] = []
	for w: int in BOSS_WAVES:
		bs.append("%d" % int(boss_secs[w]) if boss_secs.has(w) else "-")
	var tot_k: int = maxi(1, kills_by[0] + kills_by[1])
	var ps: Array[String] = []
	var players := [0] if st.players[1].controlled_by < 0 else [0, 1]
	for i: int in players:
		var p := st.players[i]
		var top := 0
		var top_n := 0
		for u in p.tiles.values():
			if u.def.grade > top:
				top = u.def.grade
				top_n = 0
			if u.def.grade == top:
				top_n += 1
		ps.append("P%d kill%3d%% cross%3d%% earn %5d avg_left %3d slot %3d(%5d) chip %3d(%5d) up%s chips_left %3d top G%dx%d" % [
				i, 100 * kills_by[i] / tot_k, 100 * cross[i] / maxi(1, kills_by[i]), earned[i] + md.rules.start_coins * (2 if players.size() == 1 else 1),
				coin_end_sum[i] / maxi(1, waves_seen), p.spin_count, spend_slot[i], p.draw_count, spend_chip[i], str(p.grade_levels).replace(" ", ""),
				p.chips, top, top_n])
	# 294: 보스 시간 초과로 졌으면 남은 보스 체력 % (사람이 깬 판과 봇을 견주는 여유 — 낮을수록 아깝게 짐)
	var left := ""
	if st.outcome == SimConst.Outcome.LOSE_BOSS_TIMEOUT:
		var hp := 0
		var mx := 0
		for e in st.enemies:
			if e.def.is_boss:
				hp += maxi(0, e.hp)
				mx += e.max_hp
		left = " boss_left %d%%" % (100 * hp / maxi(1, mx))
	var ku_all := 0
	for k in kills_unit:
		ku_all += int(kills_unit[k])
	var ku_ids := kills_unit.keys()
	ku_ids.sort_custom(func(a: String, b: String) -> bool: return int(kills_unit[a]) > int(kills_unit[b]) or (kills_unit[a] == kills_unit[b] and a < b))
	var ku_s: Array[String] = []
	for k: String in ku_ids.slice(0, 4):
		ku_s.append("%s %d%%" % [k, 100 * int(kills_unit[k]) / maxi(1, ku_all)])
	var summary := "reach W%02d out %d boss[%s]%s fast %d legend@W%d | %s | kills %s" % [st.wave.number, st.outcome, " ".join(bs), left,
			st.fast_boss_kills, first_legend_wave, " | ".join(ps), ", ".join(ku_s)]
	return {"summary": summary, "detail": "\n".join(rows)}


static func _owner(st: MatchState, cache: Dictionary, unit_id: int) -> int:
	if cache.has(unit_id):
		return cache[unit_id]
	for p in st.players:
		for u in p.tiles.values():
			if u.id == unit_id:
				cache[unit_id] = u.owner
				return u.owner
	return -1


static func _def_id(st: MatchState, cache: Dictionary, unit_id: int) -> String:
	if cache.has(unit_id):
		return cache[unit_id]
	for p in st.players:
		for u in p.tiles.values():
			if u.id == unit_id:
				cache[unit_id] = u.def.id
				return u.def.id
	return ""


static func _row(st: MatchState, wave: int, peak: int) -> String:
	var parts: Array[String] = []
	for p in st.players:
		if p.controlled_by < 0:
			continue
		var g := [0, 0, 0, 0, 0]
		for u in p.tiles.values():
			g[u.def.grade] += 1
		parts.append("P%d coins %4d chips %3d up%s board%s bench %d" % [p.id, p.coins, p.chips, str(p.grade_levels).replace(" ", ""),
				str(g).replace(" ", ""), p.bench.size() - p.empty_bench_count()])
	return "W%02d peak %3d  %s" % [wave, peak, "  ".join(parts)]
