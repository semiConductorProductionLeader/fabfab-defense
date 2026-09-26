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
		p.pass_state = {"season": s, "xp": 0, "premium": false, "claimed_free": [], "claimed_premium": []}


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


## 방 배속 권한: 이번 시즌 프리미엄이면 pass_max_speed, 아니면 free_max_speed
static func max_speed(p: Profile, meta: MetaDefs, rules: RulesDef, now: int) -> int:
	return rules.pass_max_speed if has_premium(p, meta, now) else rules.free_max_speed
