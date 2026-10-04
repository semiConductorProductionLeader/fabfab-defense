class_name PartnerBot
extends RefCounted
## 가짜 동료 녹화를 만드는 단순한 봇 (구현사항 11 §8). 한 턴에 명령 최대 하나.
## 우선순위: 슬롯 결과 고르기 → 조합 → 보관함 유닛 배치 → 슬롯 돌리기 → 등급 강화.

const ASSET_PATH := "res://assets/replays/partner_bot.json"


static func commands(state: MatchState, defs: Defs, player: int) -> Array:
	var p := state.players[player]
	if p.controlled_by != player:
		return []
	var has_space := p.empty_bench_count() > 0
	if p.pending_slot.size() > 0:
		return [Cmd.make(Cmd.PICK_SLOT, player, player, 0)] if has_space else []
	for r in defs.recipes:
		if RecipeSystem.is_locked(state, defs, r):
			continue  # 13웨이브 전 전설 (303 §2) — 보내도 무시되므로 다른 일을 한다
		var used := RecipeSystem.find_ingredients(p, r)
		if used.is_empty():
			continue
		var freed := used.filter(func(u: UnitState) -> bool: return u.tile < 0).size()
		if p.empty_bench_count() + freed > 0:
			return [Cmd.make(Cmd.COMBINE, player, player, r.index)]
	var tile := _first_empty_tile(defs, p)
	if tile >= 0:
		for i in p.bench.size():
			if p.bench[i] != null:
				return [Cmd.make(Cmd.PLACE, player, player, i, tile)]
	if has_space and p.coins >= SlotSystem.cost(defs, p):
		return [Cmd.make(Cmd.SPIN_SLOT, player, player)]
	for g in p.grade_levels.size():
		var lv := p.grade_levels[g]
		if lv < defs.rules.grade_upgrade_max and p.chips >= defs.rules.grade_upgrade_chip_costs[g][lv]:
			return [Cmd.make(Cmd.UPGRADE_GRADE, player, player, g)]
	# 남는 코인으로 칩 뽑기 (129 리뷰 I2): 다음 슬롯 값은 남긴다 (보관함이 가득하면 다 쓴다)
	var keep := SlotSystem.cost(defs, p) if has_space else 0
	if p.coins >= ChipSystem.cost(defs, p) + keep:
		return [Cmd.make(Cmd.DRAW_CHIPS, player, player)]
	return []


## 봇 둘이 협동 한 판을 turns턴(또는 판이 끝날 때)까지 둔 녹화. [Recording, Simulation]
static func play(config: MatchConfig, defs: Defs, turns: int) -> Array:
	var sim := Simulation.new()
	sim.init(config, defs)
	var rec := Recording.new()
	rec.config = config
	var ev := []
	var t := 0
	while t < turns and sim.state.outcome == SimConst.Outcome.NONE:
		var cmds := []
		for p in SimConst.PLAYER_COUNT:
			var mine := commands(sim.state, defs, p)
			var flat := PackedInt32Array()
			for c in mine:
				flat.append_array(c)
			rec.add(t, p, flat)
			cmds.append_array(mine)
		LockstepDriver.execute_turn(sim, cmds, ev)
		ev.clear()
		t += 1
	rec.final_turn = t
	rec.final_hash = sim.compute_hash()
	return [rec, sim]


static func _first_empty_tile(defs: Defs, p: PlayerState) -> int:
	for t in defs.map.zone_tiles[p.id]:
		if not p.tiles.has(t):
			return t
	return -1
