class_name MatchRewards
extends RefCounted
## 판 종료 보상 (구현사항 13 §9).

## 포기 보상을 받는 최소 깬 웨이브 (19 §4: 포기·다시 하기 반복 방지). 서버 Economy.FORFEIT_MIN_CLEARED와 같다
const FORFEIT_MIN_CLEARED := 5


## result = {outcome, wave_reached, fast_boss_kills, difficulty} → {gold, xp}
static func compute(meta: MetaDefs, result: Dictionary) -> Dictionary:
	var r: Dictionary = meta.raw["match_rewards"]
	var win: bool = result["outcome"] == SimConst.Outcome.WIN
	var wave: int = result["wave_reached"]
	var gold: int = r["gold_per_wave"] * wave + (r["win_gold"] if win else 0) + r["fast_kill_gold"] * result["fast_boss_kills"]
	gold = gold * r["difficulty_bp"][result["difficulty"]] / 10000
	var xp: int = r["xp_per_wave"] * wave + (r["win_xp"] if win else 0)
	return {"gold": gold, "xp": xp}


## 판 결과 → 보상. 포기면 깬 웨이브(wave − 1)까지의 패배 보상, 깬 웨이브가 적으면 없음 (19 §4)
static func forfeit_or_result(meta: MetaDefs, result: Dictionary, forfeit: bool) -> Dictionary:
	var r := result.duplicate()
	if forfeit:
		r["wave_reached"] = maxi(0, r["wave_reached"] - 1)
		if r["wave_reached"] < FORFEIT_MIN_CLEARED:
			return {"gold": 0, "xp": 0}
	return compute(meta, r)


## 유물 보너스를 붙인 보상 (149 §3, 151 §2): 골드 × (1 + gold_bp), 내림. 경험치는 그대로. 지급 전에 붙인다
static func boosted(p: Profile, meta: MetaDefs, reward: Dictionary) -> Dictionary:
	return {"gold": int(reward["gold"]) * (10000 + Facility.gold_bp(p, meta)) / 10000, "xp": int(reward["xp"])}


## 하루 첫 판 보너스 (189 §2-1): 보상이 있는 판(xp > 0)이고 오늘(day_key) 아직 안 받았으면 xp + first_match_xp,
## 받은 날을 적는다. 유물 보너스(boosted) 뒤, apply 앞에 부른다. {gold, xp, bonus_xp}를 새로 돌려준다
static func first_match_bonus(p: Profile, meta: MetaDefs, day_key: String, reward: Dictionary) -> Dictionary:
	var out := reward.duplicate()
	out["bonus_xp"] = 0
	if int(reward["xp"]) > 0 and p.first_match_day != day_key:
		var b: int = meta.raw["match_rewards"].get("first_match_xp", 0)
		out["xp"] = int(reward["xp"]) + b
		out["bonus_xp"] = b
		p.first_match_day = day_key
	return out


static func result_from_state(state: MatchState) -> Dictionary:
	return {"outcome": state.outcome, "wave_reached": state.wave.number, "fast_boss_kills": state.fast_boss_kills, "difficulty": state.difficulty}


## 지급. doubled(광고 2배)는 골드만 두 배. 경험치는 패스에 더한다. 실제 지급한 값을 돌려준다
static func apply(p: Profile, meta: MetaDefs, now: int, reward: Dictionary, doubled: bool) -> Dictionary:
	var gold: int = reward["gold"] * (2 if doubled else 1)
	p.gold += gold
	SeasonPass.add_xp(p, meta, now, reward["xp"])
	return {"gold": gold, "xp": reward["xp"]}
