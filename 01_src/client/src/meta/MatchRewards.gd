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


## 결과 창에 바로 보일 추정 보상 (224 §7-1): 서버 지급과 같은 식 (유물 보너스 → 오늘 첫 판 보너스, 카드 수, 첫 승리 상자 여부).
## 프로필은 바꾸지 않는다. → {gold, xp, bonus_xp, cards, first_win, items: []}. 카드 유닛·상자 내용은 서버 답에서
## 335 §3-1: milestones = 받을 것으로 보이는 돌파 단계 웨이브 (수는 표에 정해져 있어 추정 = 확정), cleared = 깬 웨이브
static func estimate(p: Profile, meta: MetaDefs, day_key: String, result: Dictionary, forfeit: bool, coop: bool,
		tutorial: bool = false) -> Dictionary:
	var r := boosted(p, meta, forfeit_or_result(meta, result, forfeit))
	var bonus := 0
	if int(r["xp"]) > 0 and p.first_match_day != day_key:
		bonus = int(meta.raw["match_rewards"].get("first_match_xp", 0))
	var win: bool = not forfeit and result["outcome"] == SimConst.Outcome.WIN
	var box: Dictionary = meta.raw["match_rewards"].get("first_win", {})
	return {"gold": int(r["gold"]), "xp": int(r["xp"]) + bonus, "bonus_xp": bonus,
		"cards": card_count(meta, result, coop, forfeit), "first_win": win and not box.is_empty() and p.first_win_day != day_key,
		"items": [], "cleared": cleared(result, forfeit),
		"milestones": [] if tutorial else step_waves(pending_milestones(meta, p.milestone_wave, cleared(result, forfeit)))}


## 서버에 올리는 청구 (224 §3-1): 판 결과 중 서버가 보는 키만
static func claim(result: Dictionary) -> Dictionary:
	return {"outcome": int(result.get("outcome", 0)), "wave_reached": int(result.get("wave_reached", 0)),
		"fast_boss_kills": int(result.get("fast_boss_kills", 0)), "units": result.get("units", [[], []])}


## 판 끝 결과. units = 자리별 쓴 유닛 id (213 §3: 자기 구역 배치 칸 + 보관함, 겹치면 하나, 전설 제외)
static func result_from_state(state: MatchState) -> Dictionary:
	return {"outcome": state.outcome, "wave_reached": state.wave.number, "fast_boss_kills": state.fast_boss_kills,
		"difficulty": state.difficulty, "units": used_units(state)}


static func used_units(state: MatchState) -> Array:
	var out := []
	for seat in state.players.size():
		var pl: PlayerState = state.players[seat]
		var ids := []
		for u: UnitState in pl.tiles.values() + Array(pl.bench):
			if u != null and u.def.grade < LEGEND_GRADE and not ids.has(u.def.id):
				ids.append(u.def.id)
		out.append(ids)
	return out


## 판 보상 카드에서 빠지는 등급 (213 §1: 전설은 코어로 강화)
const LEGEND_GRADE := 4


## 판 보상 카드 수 (213 §2). 웨이브는 골드와 같다: 포기면 깬 웨이브, 5 미만이면 0. 난이도 배율 없음
static func card_count(meta: MetaDefs, result: Dictionary, coop: bool, forfeit: bool = false) -> int:
	var r: Dictionary = meta.raw["match_rewards"]
	var wave: int = result["wave_reached"]
	if forfeit:
		wave = maxi(0, wave - 1)
		if wave < FORFEIT_MIN_CLEARED:
			return 0
	var n: int = int(r.get("cards_per_wave_bp", 0)) * wave / 10000
	if result["outcome"] == SimConst.Outcome.WIN:
		n += int(r.get("win_cards", 0))
	if coop:
		n = n * (10000 + int(r.get("coop_cards_bp", 0))) / 10000
	return n


## 카드 n장을 고른다 (213 §3): 장마다 used_unit_bp 확률로 쓴 유닛 중 하나, 아니면 card_grade_bp 등급의 유닛 하나.
## 전설은 쓴 유닛에 있어도 빼고, 같은 유닛은 합친다 → [{kind: cards, amount, unit_id}] (BoxOpener.merge 순서)
static func pick_cards(meta: MetaDefs, defs: Defs, n: int, used: Array, rng: RandomNumberGenerator) -> Array:
	var r: Dictionary = meta.raw["match_rewards"]
	var pool := []
	for id in used:
		if defs.unit_by_id.has(id) and defs.unit_by_id[id].grade < LEGEND_GRADE and not pool.has(id):
			pool.append(id)
	var grade_bp: Array = r["card_grade_bp"]
	var items := []
	for i in n:
		var id: String
		if not pool.is_empty() and rng.randi_range(0, 9999) < int(r["used_unit_bp"]):
			id = pool[rng.randi_range(0, pool.size() - 1)]
		else:
			var g := _roll_grade(grade_bp, rng)
			var units: Array = defs.units_by_grade[g]
			id = units[rng.randi_range(0, units.size() - 1)].id
		items.append({"kind": "cards", "amount": 1, "unit_id": id})
	return BoxOpener.merge(items, defs)


static func _roll_grade(grade_bp: Array, rng: RandomNumberGenerator) -> int:
	var x := rng.randi_range(0, 9999)
	var acc := 0
	for g in grade_bp.size():
		acc += int(grade_bp[g])
		if x < acc:
			return g
	return grade_bp.size() - 1


## 카드를 프로필에 더한다
static func grant_cards(p: Profile, items: Array) -> void:
	for it in items:
		p.cards[it["unit_id"]] = p.card_count(it["unit_id"]) + int(it["amount"])


## 하루 첫 승리 상자 (213 §4): 이긴 판이고 오늘 아직 안 받았으면 first_win 표를 굴려 지급하고 날을 적는다.
## 받은 아이템(합치지 않은 grant_item 결과)을 돌려준다. 아니면 빈 배열
static func first_win_items(p: Profile, meta: MetaDefs, defs: Defs, win: bool, day_key: String, rng: RandomNumberGenerator) -> Array:
	var box: Dictionary = meta.raw["match_rewards"].get("first_win", {})
	if not win or box.is_empty() or p.first_win_day == day_key:
		return []
	p.first_win_day = day_key
	var out := []
	for i in int(box["rolls"]):
		out.append_array(BoxOpener.grant_item(p, meta, defs, BoxOpener.roll_item(box, rng), rng))
	return out


## 광고 보상 2배의 보너스 카드 (266 §1): 판 카드(pick_cards 결과, 첫 승리 상자 아이템 아님) 전부를
## 같은 유닛·같은 수로 (유니크 포함, 전설은 판 카드에 없다). 순서 그대로, 모르는 유닛 id는 뺀다. 난수 없음
static func double_cards(defs: Defs, cards: Array) -> Array:
	var out := []
	for it in cards:
		var id: String = str(it.get("unit_id", ""))
		if it.get("kind") == "cards" and defs.unit_by_id.has(id) and defs.unit_by_id[id].grade < LEGEND_GRADE:
			out.append({"kind": "cards", "amount": int(it["amount"]), "unit_id": id})
	return out


## 지급. doubled = 골드 두 배 (광고 보상 2배 흐름은 쓰지 않는다 — 266 §3-1). 경험치는 패스에 더한다. 실제 지급한 값을 돌려준다
static func apply(p: Profile, meta: MetaDefs, now: int, reward: Dictionary, doubled: bool) -> Dictionary:
	var gold: int = reward["gold"] * (2 if doubled else 1)
	p.gold += gold
	SeasonPass.add_xp(p, meta, now, reward["xp"])
	return {"gold": gold, "xp": reward["xp"]}


# ── 웨이브 돌파 보상 (335). 서버 MetaRules.milestoneItems와 같은 규칙 ──

## 돌파 항목의 꼬리표 키: 값 = 단계 웨이브 (서버 MetaRules.MILESTONE)
const MILESTONE := "milestone"


## 깬 웨이브 (335 §1): 이긴 판 = 끝 웨이브, 진 판·포기 = 닿은 웨이브 − 1. 보상 없는 포기(5 미만)는 0
static func cleared(result: Dictionary, forfeit: bool) -> int:
	var wave: int = result["wave_reached"]
	if forfeit:
		var c := maxi(0, wave - 1)
		return c if c >= FORFEIT_MIN_CLEARED else 0
	return wave if result["outcome"] == SimConst.Outcome.WIN else maxi(0, wave - 1)


## 돌파 보상 표 [{wave, items}] (웨이브 오름차순). 옛 데이터면 빈 배열
static func milestones(meta: MetaDefs) -> Array:
	return meta.raw["match_rewards"].get("milestones", [])


## 받을 단계 (표 줄): from보다 크고 cleared_waves 이하
static func pending_milestones(meta: MetaDefs, from: int, cleared_waves: int) -> Array:
	var out := []
	for step: Dictionary in milestones(meta):
		if int(step["wave"]) > from and int(step["wave"]) <= cleared_waves:
			out.append(step)
	return out


## after보다 큰 첫 단계 (표 줄). 없으면 빈 사전 = 모두 받음
static func next_milestone(meta: MetaDefs, after: int) -> Dictionary:
	for step: Dictionary in milestones(meta):
		if int(step["wave"]) > after:
			return step
	return {}


## 웨이브 목록 → 표 줄 (표에 없는 웨이브는 뺀다)
static func steps_for(meta: MetaDefs, waves: Array) -> Array:
	var out := []
	for step: Dictionary in milestones(meta):
		for w in waves:
			if int(w) == int(step["wave"]):
				out.append(step)
				break
	return out


static func step_waves(steps: Array) -> Array:
	var out := []
	for step: Dictionary in steps:
		out.append(int(step["wave"]))
	return out


## 단계들의 보상 합 (결과 창·로비 글자): {diamonds, legend, cards, cores}. legend = 전설 카드, cards = 그 밖 등급 카드
static func milestone_summary(steps: Array) -> Dictionary:
	var sum := {"diamonds": 0, "legend": 0, "cards": 0, "cores": 0}
	for step: Dictionary in steps:
		for it: Dictionary in step["items"]:
			match String(it["kind"]):
				"diamonds", "cores":
					sum[it["kind"]] += int(it["min"])
				"cards":
					sum["legend" if int(it.get("grade", 0)) >= LEGEND_GRADE else "cards"] += int(it["count"])
	return sum


## 항목 목록에 든 돌파 단계 (오름차순, 겹치면 하나)
static func milestones_of(items: Array) -> Array:
	var out := []
	for it: Dictionary in items:
		if it.has(MILESTONE) and not out.has(int(it[MILESTONE])):
			out.append(int(it[MILESTONE]))
	out.sort()
	return out


## 돌파 보상 지급 (서버 없는 길): 받을 단계의 항목을 지급하고 꼬리표를 붙여 돌려준다. milestone_wave를 올린다
static func grant_milestones(p: Profile, meta: MetaDefs, defs: Defs, cleared_waves: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	for step: Dictionary in pending_milestones(meta, p.milestone_wave, cleared_waves):
		for it: Dictionary in step["items"]:
			for got: Dictionary in BoxOpener.grant_item(p, meta, defs, it, rng):
				var m := got.duplicate()
				m[MILESTONE] = int(step["wave"])
				out.append(m)
		p.milestone_wave = int(step["wave"])
	return out
