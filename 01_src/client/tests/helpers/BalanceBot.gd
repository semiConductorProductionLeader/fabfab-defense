class_name BalanceBot
extends RefCounted
## 밸런스 확인용 자동 플레이 (구현사항 111 §4). 사람 흉내 욕심쟁이:
## 슬롯 결과는 가장 센 것, 조합은 되는 대로, 칩은 배치가 가장 많은 등급에, 남는 코인은 칩 뽑기(129), 빈 칸은 경로가 많이 보이는 칸부터,
## 칸이 다 차면 보관함의 더 센 유닛과 가장 약한 배치 유닛을 바꾼다. Sim 명령만 쓴다 (규칙을 건너뛰지 않음).

## 결정 주기 (틱). 20틱 = 1초, 사람이 누르는 빠르기 정도
const THINK_TICKS := 10

var sim: Simulation
## 웨이브마다 끝날 때의 기록 [{wave, alive, kills, spawned}]
var waves: Array[Dictionary] = []
var kills := 0
## 판 동안 살아 있던 적 수의 최대 (카운터 최고치)
var peak_alive := 0
## 웨이브 번호 → 그 웨이브 동안 살아 있던 적 수의 최대
var wave_peak := {}
var spawned := 0
## 웨이브 번호 → 그 웨이브에 태어난 적 중 처치 수 / 태어난 수
var wave_kills := {}
var wave_spawned := {}
var _tile_rank: Array = []
## 적 id → 태어난 웨이브
var _born := {}


## grade_levels: 등급(커먼~전설)마다 레벨 [5개]. 비어 있으면 모든 유닛 levels
static func config(seed_value: int, solo: bool, levels: int = 1, difficulty: int = 0, grade_levels: Array = []) -> MatchConfig:
	var c := MatchConfig.new()
	c.seed_value = seed_value
	c.solo = solo
	c.difficulty = difficulty
	if levels > 1 or not grade_levels.is_empty():
		var lv := {}
		for u in DataFiles.load_raw()["units"]:
			lv[u["id"]] = levels if grade_levels.is_empty() else int(grade_levels[int(u["grade"])])
		c.unit_meta_levels = [lv, lv.duplicate()]
	return c


func _init(config: MatchConfig, defs: Defs) -> void:
	sim = Simulation.new()
	sim.init(config, defs)
	for z in sim.defs.map.zone_tiles.size():
		_tile_rank.append(_rank_tiles(z))


## 판이 끝나거나 max_wave 웨이브가 끝날 때까지 돌린다 (−1 = 끝까지, rules.wave_count). 도달 웨이브를 돌려준다.
func run(max_wave: int = -1) -> int:
	if max_wave < 0:
		max_wave = sim.defs.rules.wave_count
	var last_wave := 0
	while sim.state.outcome == SimConst.Outcome.NONE:
		var cmds: Array = []
		if sim.state.tick % THINK_TICKS == 0:
			for p in sim.state.players:
				if p.controlled_by >= 0 and p.id < sim.defs.map.zone_tiles.size():
					var c := _think(p)
					if not c.is_empty():
						cmds.append(c)
		sim.step_tick(cmds)
		var alive := sim.state.enemies.size()
		peak_alive = maxi(peak_alive, alive)
		wave_peak[sim.state.wave.number] = maxi(wave_peak.get(sim.state.wave.number, 0), alive)
		for e in sim.state.events:
			match e["type"]:
				SimConst.Ev.ENEMY_SPAWNED:
					spawned += 1
					_born[e["enemy_id"]] = sim.state.wave.number
					wave_spawned[sim.state.wave.number] = wave_spawned.get(sim.state.wave.number, 0) + 1
				SimConst.Ev.ENEMY_KILLED:
					kills += 1
					var w: int = _born.get(e["enemy_id"], sim.state.wave.number)
					wave_kills[w] = wave_kills.get(w, 0) + 1
		if sim.state.wave.number != last_wave:
			if last_wave > 0:
				waves.append({"wave": last_wave, "alive": sim.state.enemies.size(), "kills": kills, "spawned": spawned})
			last_wave = sim.state.wave.number
			if last_wave > max_wave:
				break
	if sim.state.outcome != SimConst.Outcome.NONE:
		waves.append({"wave": sim.state.wave.number, "alive": sim.state.enemies.size(), "kills": kills, "spawned": spawned})
	return sim.state.wave.number


## 한 번에 명령 하나 (사람처럼)
func _think(p: PlayerState) -> PackedInt32Array:
	var s := p.controlled_by
	if not p.pending_slot.is_empty():
		var best := 0
		for i in p.pending_slot.size():
			if _score(sim.defs.unit_by_id[p.pending_slot[i]]) > _score(sim.defs.unit_by_id[p.pending_slot[best]]):
				best = i
		return Cmd.make(Cmd.PICK_SLOT, s, p.id, best)
	for r: RecipeDef in sim.defs.recipes:
		if not RecipeSystem.is_locked(sim.state, sim.defs, r) and RecipeSystem.find_ingredients(p, r).size() == r.ingredients.size():  # 303 잠금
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
			return Cmd.make(Cmd.SELL, s, p.id, weak)
	# 칩 뽑기가 슬롯보다 싸면 칩부터 (129 §4) — 코인을 유닛과 강화에 고루 쓴다
	if ChipSystem.cost(sim.defs, p) < SlotSystem.cost(sim.defs, p) and p.coins >= ChipSystem.cost(sim.defs, p):
		return Cmd.make(Cmd.DRAW_CHIPS, s, p.id)
	if p.coins >= SlotSystem.cost(sim.defs, p) and p.first_empty_bench() >= 0:
		return Cmd.make(Cmd.SPIN_SLOT, s, p.id)
	# 보관함이 가득하고 둘 곳도 없으면 가장 약한 보관함 유닛을 판다 (다음 슬롯을 위해)
	if p.first_empty_bench() < 0:
		var wi := -1
		for i in p.bench.size():
			if p.bench[i] != null and (wi < 0 or _score(p.bench[i].def) < _score(p.bench[wi].def)):
				wi = i
		if wi >= 0 and not _is_recipe_material(p, p.bench[wi].def):
			return Cmd.make(Cmd.SELL, s, p.id, Cmd.bench_location(wi))
	# 칩 뽑기 (129 §4): 할 일이 없을 때, 다음 슬롯 값은 남기고 (보관함이 가득하면 다 쓴다)
	var keep := SlotSystem.cost(sim.defs, p) if p.first_empty_bench() >= 0 else 0
	if p.coins >= ChipSystem.cost(sim.defs, p) + keep:
		return Cmd.make(Cmd.DRAW_CHIPS, s, p.id)
	return PackedInt32Array()


## 유닛 세기: 등급이 먼저, 같은 등급이면 초당 피해
func _score(d: UnitDef) -> float:
	var dps := float(d.damage) * maxi(1, d.pierce_chain) / maxf(1.0, d.attack_interval_ticks) * SimConst.TICKS_PER_SEC
	return d.grade * 1000.0 + dps


func _upgrade_grade(p: PlayerState) -> int:
	var count := [0, 0, 0, 0, 0]
	for t in p.tiles:
		count[p.tiles[t].def.grade] += 1
	var best := -1
	for gr in 5:
		if count[gr] == 0 or p.grade_levels[gr] >= sim.defs.rules.grade_upgrade_max:
			continue
		if p.chips < sim.defs.rules.grade_upgrade_chip_costs[gr][p.grade_levels[gr]]:
			continue
		if best < 0 or count[gr] > count[best]:
			best = gr
	return best


func _best_bench(p: PlayerState) -> int:
	var bi := -1
	for i in p.bench.size():
		if p.bench[i] != null and (bi < 0 or _score(p.bench[i].def) > _score(p.bench[bi].def)):
			bi = i
	return bi


func _weakest_tile(p: PlayerState) -> int:
	var wt := -1
	for t in p.tiles:
		if wt < 0 or _score(p.tiles[t].def) < _score(p.tiles[wt].def):
			wt = t
	return wt


## 조합 재료로 쓰일 수 있는 유닛은 팔지 않는다 (커먼·언커먼은 거의 모두 재료라 등급 0만 판다)
func _is_recipe_material(_p: PlayerState, d: UnitDef) -> bool:
	return d.grade > 0


## 구역 칸을 경로(두 루프)가 사거리 2칸 안에 많이 보이는 순서로
func _rank_tiles(zone: int) -> Array:
	var map := sim.defs.map
	var pts: Array[Vector2i] = []
	for li in map.loop_paths.size():
		for cell in map.loop_paths[li]:
			pts.append(Vector2i(cell.x * SimConst.TILE + SimConst.TILE / 2, cell.y * SimConst.TILE + SimConst.TILE / 2))
	var scored: Array = []
	for t in map.zone_tiles[zone]:
		var c := map.tile_center(t)
		var n := 0
		for q in pts:
			if MapModel.dist2(c, q) <= 2000 * 2000:
				n += 1
		scored.append([-n, t])
	scored.sort()
	return scored.map(func(x: Array) -> int: return x[1])


## 표 한 줄씩 (도구용)
func report() -> String:
	var lines: Array[String] = []
	for w in waves:
		var wn: int = w["wave"]
		lines.append("W%02d  alive %3d  wave_kill %3d/%3d  total_kill %4d/%4d" % [wn, w["alive"], wave_kills.get(wn, 0), wave_spawned.get(wn, 0), w["kills"], w["spawned"]])
	lines.append("outcome %d  wave %d" % [sim.state.outcome, sim.state.wave.number])
	return "\n".join(lines)


## 한 줄 요약 (도구용): 도달 웨이브, 결과, 1~3웨이브 최고 카운터, 판 최고 카운터
func summary() -> String:
	return "reach W%02d outcome %d  peak W1 %3d W2 %3d W3 %3d  peak %3d/%d" % [sim.state.wave.number, sim.state.outcome,
		wave_peak.get(1, 0), wave_peak.get(2, 0), wave_peak.get(3, 0), peak_alive, sim.state.counter_limit]
