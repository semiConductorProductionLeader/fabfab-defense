class_name SeasonPass
extends RefCounted
## 시즌 패스 (구현사항 13 §8). 모든 함수가 먼저 refresh로 시즌을 맞춘다.


static func _cfg(meta: MetaDefs) -> Dictionary:
	return meta.raw["pass"]


static func _len(meta: MetaDefs) -> int:
	return _cfg(meta)["days"] * 86400


## 시즌 번호 = floor((now − epoch) / 시즌 길이). 기준 시각 전이면 음수
static func season_index(meta: MetaDefs, now: int) -> int:
	var diff: int = now - _cfg(meta)["season_epoch"]
	var n := _len(meta)
	return diff / n if diff >= 0 else -((-diff + n - 1) / n)


static func seconds_left(meta: MetaDefs, now: int) -> int:
	var next_start: int = _cfg(meta)["season_epoch"] + (season_index(meta, now) + 1) * _len(meta)
	return next_start - now


## 지금 시즌이 프로필 시즌보다 크면 새 시즌으로 비운다 (시계를 뒤로 돌린 경우는 그대로)
static func refresh(p: Profile, meta: MetaDefs, now: int) -> void:
	var s := season_index(meta, now)
	if s > p.pass_state["season"]:
		p.pass_state = {"season": s, "xp": 0, "premium": false, "claimed_free": [], "claimed_premium": [], "bonus_claimed": 0}


static func add_xp(p: Profile, meta: MetaDefs, now: int, xp: int) -> void:
	refresh(p, meta, now)
	p.pass_state["xp"] += maxi(0, xp)


## 도달한 단계 (0 … tiers)
static func tier(p: Profile, meta: MetaDefs, now: int) -> int:
	refresh(p, meta, now)
	var c := _cfg(meta)
	return mini(c["tiers"], p.pass_state["xp"] / c["xp_per_tier"])


static func has_premium(p: Profile, meta: MetaDefs, now: int) -> bool:
	refresh(p, meta, now)
	return p.pass_state["premium"]


## 결제 성공 뒤 부른다. 이번 시즌만
static func buy_premium(p: Profile, meta: MetaDefs, now: int) -> void:
	refresh(p, meta, now)
	p.pass_state["premium"] = true


## 단계 t(1…)의 보상 항목
static func reward(meta: MetaDefs, t: int, premium: bool) -> Dictionary:
	var c := _cfg(meta)
	# 줄마다 특정 단계 덮어쓰기 (무료 코어 칸은 구현사항 133 §2)
	var overrides: Dictionary = c["premium_overrides" if premium else "free_overrides"]
	if overrides.has(str(t)):
		return overrides[str(t)]
	var cycle: Array = c["premium_cycle"] if premium else c["free_cycle"]
	return cycle[(t - 1) % cycle.size()]


static func is_claimed(p: Profile, t: int, premium: bool) -> bool:
	return (p.pass_state["claimed_premium" if premium else "claimed_free"] as Array).has(t)


## 도달했고, 아직 안 받았고, 프리미엄 줄은 보유했을 때만. 받은 항목 목록 (거부면 빈 배열)
static func claim(p: Profile, meta: MetaDefs, defs: Defs, now: int, t: int, premium: bool, rng: RandomNumberGenerator) -> Array:
	if t < 1 or t > tier(p, meta, now) or is_claimed(p, t, premium):
		return []
	if premium and not p.pass_state["premium"]:
		return []
	(p.pass_state["claimed_premium" if premium else "claimed_free"] as Array).append(t)
	return BoxOpener.grant_item(p, meta, defs, reward(meta, t, premium), rng)


## 모두 받기 (189 §4-1): 단계 1 → 끝, 같은 단계는 무료 → 프리미엄(보유 시). 한 칸 받기와 같은 지급. 받은 항목을 이어 붙여 돌려준다
static func claim_all(p: Profile, meta: MetaDefs, defs: Defs, now: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	for c: Array in _claimable(p, meta, now):
		out.append_array(claim(p, meta, defs, now, c[0], c[1], rng))
	# 219 §2: 단계 칸 다음에 받을 보너스 상자를 모두
	var b := _bonus(meta)
	for i in bonus_pending(p, meta, now):
		p.pass_state["bonus_claimed"] = int(p.pass_state.get("bonus_claimed", 0)) + 1
		for r in int(b["rolls"]):
			out.append_array(BoxOpener.grant_item(p, meta, defs, BoxOpener.roll_item(b, rng), rng))
	return out


## 지금 받을 수 있는 칸 수 (모두 받기 배지)
static func claimable_count(p: Profile, meta: MetaDefs, now: int) -> int:
	return _claimable(p, meta, now).size() + bonus_pending(p, meta, now)


## 보너스 상자 설정 (219 §2). 없는 데이터면 {}
static func _bonus(meta: MetaDefs) -> Dictionary:
	return _cfg(meta).get("bonus", {})


## 30단계 뒤 넘친 경험치로 받은 보너스 수 = min(max, max(0, xp − tiers × xp_per_tier) / bonus.xp)
static func bonus_earned(p: Profile, meta: MetaDefs, now: int) -> int:
	refresh(p, meta, now)
	var b := _bonus(meta)
	if b.is_empty():
		return 0
	var c := _cfg(meta)
	var over: int = int(p.pass_state["xp"]) - int(c["tiers"]) * int(c["xp_per_tier"])
	return mini(int(b["max"]), maxi(0, over) / int(b["xp"]))


## 받을 수 있는 보너스 상자 수
static func bonus_pending(p: Profile, meta: MetaDefs, now: int) -> int:
	return maxi(0, bonus_earned(p, meta, now) - int(p.pass_state.get("bonus_claimed", 0)))


## 다음 보너스까지 {xp, need}. 30단계 전이면 {0, bonus.xp}, 최대(또는 보너스 없음)면 {0, 0}
static func bonus_progress(p: Profile, meta: MetaDefs, now: int) -> Dictionary:
	var b := _bonus(meta)
	if b.is_empty() or bonus_earned(p, meta, now) >= int(b["max"]):
		return {"xp": 0, "need": 0}
	var c := _cfg(meta)
	var over: int = maxi(0, int(p.pass_state["xp"]) - int(c["tiers"]) * int(c["xp_per_tier"]))
	return {"xp": over % int(b["xp"]), "need": int(b["xp"])}


static func _claimable(p: Profile, meta: MetaDefs, now: int) -> Array:
	var out := []
	var reached := tier(p, meta, now)
	for t in range(1, reached + 1):
		for premium: bool in [false, true]:
			if premium and not p.pass_state["premium"]:
				continue
			if not is_claimed(p, t, premium):
				out.append([t, premium])
	return out


## 방 배속 권한: 이번 시즌 프리미엄이면 pass_max_speed, 아니면 free_max_speed
static func max_speed(p: Profile, meta: MetaDefs, rules: RulesDef, now: int) -> int:
	return rules.pass_max_speed if has_premium(p, meta, now) else rules.free_max_speed
