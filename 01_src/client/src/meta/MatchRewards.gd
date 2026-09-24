class_name MatchRewards
extends RefCounted
## 판 종료 보상 (구현사항 13 §9).


## result = {outcome, wave_reached, fast_boss_kills, difficulty} → {gold, xp}
static func compute(meta: MetaDefs, result: Dictionary) -> Dictionary:
	var r: Dictionary = meta.raw["match_rewards"]
	var win: bool = result["outcome"] == SimConst.Outcome.WIN
	var wave: int = result["wave_reached"]
	var gold: int = r["gold_per_wave"] * wave + (r["win_gold"] if win else 0) + r["fast_kill_gold"] * result["fast_boss_kills"]
	gold = gold * r["difficulty_bp"][result["difficulty"]] / 10000
	var xp: int = r["xp_per_wave"] * wave + (r["win_xp"] if win else 0)
	return {"gold": gold, "xp": xp}


static func result_from_state(state: MatchState) -> Dictionary:
	return {"outcome": state.outcome, "wave_reached": state.wave.number, "fast_boss_kills": state.fast_boss_kills, "difficulty": state.difficulty}


## 지급. doubled(광고 2배)는 골드만 두 배. 경험치는 패스에 더한다. 실제 지급한 값을 돌려준다
static func apply(p: Profile, meta: MetaDefs, now: int, reward: Dictionary, doubled: bool) -> Dictionary:
	var gold: int = reward["gold"] * (2 if doubled else 1)
	p.gold += gold
	SeasonPass.add_xp(p, meta, now, reward["xp"])
	return {"gold": gold, "xp": reward["xp"]}
