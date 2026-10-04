class_name EconSim
## 경제 시뮬레이션 (구현사항 217 §6): 기기 규칙 함수 그대로 가짜 프로필 하나를 N일 돌린다. 판은 두지 않고 결과를 가정한다.
## 규칙(meta.json·보상 함수)이 바뀌면 결과도 따라간다. 결정론 (시드 고정, 출처마다 따로인 난수)

const REPORT_DAYS := [1, 7, 14, 30, 60, 90]
const DAY := 86400
## 이긴 판이 도달한 웨이브 (10l: 50웨이브)
const WIN_WAVE := 50


static func defaults() -> Dictionary:
	return {"days": 90, "matches": 10, "loss_wave": 20, "win_bp": 2000, "coop": true, "premium": false, "ads": true,
			"attendance": true, "pass_bonus": true, "seed": 1}


## 덱 (217 §6): 커먼 2 · 언커먼 2 · 레어 1 · 유니크 1 (등급마다 앞 유닛)
static func deck(defs: Defs) -> Array:
	var out := []
	for g_n: Array in [[0, 2], [1, 2], [2, 1], [3, 1]]:
		for i in g_n[1]:
			out.append((defs.units_by_grade[g_n[0]][i] as UnitDef).id)
	return out


## 보고 날(1·7·14·30·60·90, 날 수 안)과 마지막 날의 상태 줄들
static func run(meta: MetaDefs, defs: Defs, opts: Dictionary) -> Array:
	if not opts.get("pass_bonus", true):
		# 219 §5 비교: 30단계 뒤 보너스 상자 없는 데이터
		var raw: Dictionary = meta.raw.duplicate(true)
		raw["pass"].erase("bonus")
		meta = MetaDefs.new(raw)
	var p := Profile.new_from(meta)
	var rngs := {}
	for k in ["attendance", "ads", "match", "pass"]:
		var r := RandomNumberGenerator.new()
		r.seed = hash([opts["seed"], k])
		rngs[k] = r
	var used := deck(defs)
	var legend: UnitDef = defs.units_by_grade[MatchRewards.LEGEND_GRADE][0]
	var pool: Array = used.map(func(id: String) -> UnitDef: return defs.unit_by_id[id])
	pool.append(legend)
	var t0: int = meta.raw["pass"]["season_epoch"]
	var days: int = opts["days"]
	var per_day: int = opts["matches"]
	var st := {"matches": 0, "wins": 0, "cards_total": 0, "gold_total": 0}
	var rows := []
	for d in days:
		var now := t0 + d * DAY + 3600
		var key := Shop.day_key(now, 0)
		var gold0 := p.gold
		var cards0 := _cards(p)
		if opts["attendance"]:
			Attendance.claim(p, meta, defs, key, rngs["attendance"])
		if opts["ads"]:
			for i in int(meta.raw["ads"]["daily"]["gold"]):
				Shop.grant_ad(p, meta, defs, "gold", key, rngs["ads"], now)
			Shop.grant_ad(p, meta, defs, "free_box", key, rngs["ads"], now)
		DailyShop.buy(p, meta, defs, now, 0, 0)
		if opts["premium"] and not SeasonPass.has_premium(p, meta, now):
			SeasonPass.buy_premium(p, meta, now)
		for i in per_day:
			_match(p, meta, defs, opts, st, key, now, used, rngs["match"])
		SeasonPass.claim_all(p, meta, defs, now, rngs["pass"])
		st["gold_total"] += p.gold - gold0
		st["cards_total"] += _cards(p) - cards0
		_upgrade(p, meta, pool)
		if (d + 1) in REPORT_DAYS or d + 1 == days:
			rows.append(_row(p, meta, now, d + 1, used, legend, st))
	return rows


## 판 하나: 승패는 승률대로 고르게 (앞에서부터 누적 승 수가 내림으로 늘 때 승)
static func _match(p: Profile, meta: MetaDefs, defs: Defs, opts: Dictionary, st: Dictionary, key: String, now: int,
		used: Array, rng: RandomNumberGenerator) -> void:
	var k: int = st["matches"]
	var bp: int = opts["win_bp"]
	var win := (k + 1) * bp / 10000 > k * bp / 10000
	st["matches"] += 1
	if win:
		st["wins"] += 1
	var result := {"outcome": SimConst.Outcome.WIN if win else SimConst.Outcome.LOSE_COUNTER,
			"wave_reached": WIN_WAVE if win else int(opts["loss_wave"]), "fast_boss_kills": 0, "difficulty": 0}
	var reward := MatchRewards.boosted(p, meta, MatchRewards.compute(meta, result))
	reward = MatchRewards.first_match_bonus(p, meta, key, reward)
	MatchRewards.apply(p, meta, now, reward, false)
	var n := MatchRewards.card_count(meta, result, opts["coop"])
	MatchRewards.grant_cards(p, MatchRewards.pick_cards(meta, defs, n, used, rng))
	MatchRewards.first_win_items(p, meta, defs, win, key, rng)


## 강화: 덱 + 전설 1종에서 가장 낮은 레벨부터, 올릴 수 있으면 올린다 (다이아는 쓰지 않는다). 전설은 모자란 카드를 코어로 채운다 (293 §2)
static func _upgrade(p: Profile, meta: MetaDefs, pool: Array) -> void:
	while true:
		var best: UnitDef = null
		for u: UnitDef in pool:
			if UnitUpgrade.can_upgrade(p, meta, u, true) and (best == null or p.unit_level(u.id) < p.unit_level(best.id)):
				best = u
		if best == null:
			return
		UnitUpgrade.upgrade(p, meta, best, true)


static func _cards(p: Profile) -> int:
	var n := 0
	for id in p.cards:
		n += int(p.cards[id])
	return n


static func _row(p: Profile, meta: MetaDefs, now: int, day: int, used: Array, legend: UnitDef, st: Dictionary) -> Dictionary:
	var levels: Array = used.map(func(id: String) -> int: return p.unit_level(id))
	var sum := 0
	for l: int in levels:
		sum += l
	return {"day": day, "gold": p.gold, "diamonds": p.diamonds, "cores": p.cores,
			"deck_avg": snappedf(float(sum) / levels.size(), 0.1), "deck_min": levels.min(), "deck_max": levels.max(),
			"legend": p.unit_level(legend.id), "pass_tier": SeasonPass.tier(p, meta, now), "attendance": p.attendance_count,
			"pass_bonus": int(p.pass_state.get("bonus_claimed", 0)),
			"matches": st["matches"], "wins": st["wins"], "cards_total": st["cards_total"], "gold_total": st["gold_total"]}
