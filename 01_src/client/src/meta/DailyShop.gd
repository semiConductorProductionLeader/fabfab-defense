class_name DailyShop
extends RefCounted
## 일일 상점 (구현사항 85 §3): 매일 바뀌는 칸. 오늘의 품목은 날짜 번호로만 정한다 (저장하지 않는다).
## 서버 MetaRules.daily*와 같은 식이다 — 두 쪽 테스트가 같은 확인 표를 본다.

const DAY := 86400
const MOD := 2147483647
## 새로 고침 광고 종류 (`ads.daily`의 키, 221 바뀜: 광고 전용)
const AD_KIND := "shop_refresh"


## 내림 나눗셈 (1970년 전 시각도 Java Math.floorDiv와 같게)
static func day_index(now: int, offset: int) -> int:
	var t := now + offset
	return (t - posmod(t, DAY)) / DAY


static func seconds_left(now: int, offset: int) -> int:
	return DAY - posmod(now + offset, DAY)


## 날짜·칸(·새로 고친 횟수 r, 221 §2) → 0 … n−1. 64비트 정수 곱·나머지·시프트뿐 (Java와 같은 값). r = 0이면 85와 같다
static func pick(day: int, slot: int, n: int, r: int = 0) -> int:
	var h := posmod(day * 7919 + slot * 104729 + 12345 + r * 1000003, MOD)
	for i in 3:
		h = (h * 48271) % MOD
		h = h ^ (h >> 11)
	return h % n


static func slots(meta: MetaDefs) -> Array:
	return meta.raw.get("daily_shop", {}).get("slots", [])


## 오늘의 칸들: {slot, cost_kind, cost, kind, count, grade?, unit_id?}. 골드 칸만 새로 고친 횟수로 바뀐다 (221 §2)
static func offers(meta: MetaDefs, defs: Defs, day: int, refresh: int = 0) -> Array:
	var out := []
	var ss := slots(meta)
	for i in ss.size():
		var s: Dictionary = ss[i]
		var o := {"slot": i, "cost_kind": s["cost_kind"], "cost": s["cost"], "kind": s["kind"], "count": s["count"]}
		if s["kind"] == "cards":
			var pool: Array = defs.units_by_grade[s["grade"]]
			o["grade"] = s["grade"]
			var r := refresh if s["cost_kind"] == "gold" else 0
			o["unit_id"] = (pool[pick(day, i, pool.size(), r)] as UnitDef).id
		out.append(o)
	return out


static func bought_today(p: Profile, day_key: String, slot: int) -> bool:
	return p.daily.get("day", "") == day_key and slot in p.daily.get("bought", [])


static func can_buy(p: Profile, meta: MetaDefs, day_key: String, slot: int) -> bool:
	var ss := slots(meta)
	if slot < 0 or slot >= ss.size() or bought_today(p, day_key, slot):
		return false
	var s: Dictionary = ss[slot]
	match s["cost_kind"]:
		"free":
			return true
		"gold":
			return p.gold >= s["cost"]
		"diamonds":
			return p.diamonds >= s["cost"]
	return false


## 살 수 없으면 빈 배열(아무것도 안 바뀜). 값을 내고 산 칸에 넣고 지급한다
static func buy(p: Profile, meta: MetaDefs, defs: Defs, now: int, offset: int, slot: int) -> Array:
	var key := Shop.day_key(now, offset)
	if not can_buy(p, meta, key, slot):
		return []
	var o: Dictionary = offers(meta, defs, day_index(now, offset), refresh_count(p, key))[slot]
	match o["cost_kind"]:
		"gold":
			p.gold -= o["cost"]
		"diamonds":
			p.diamonds -= o["cost"]
	_roll_day(p, key)
	p.daily["bought"].append(slot)
	if o["kind"] == "cores":
		p.cores += o["count"]
		return [{"kind": "cores", "amount": o["count"]}]
	p.cards[o["unit_id"]] = p.card_count(o["unit_id"]) + o["count"]
	return [{"kind": "cards", "amount": o["count"], "unit_id": o["unit_id"]}]


static func _roll_day(p: Profile, key: String) -> void:
	if p.daily.get("day", "") != key:
		p.daily = {"day": key, "bought": [], "refresh": 0}


# ---- 새로 고침 (221 §2) ----

## 오늘 새로 고친 횟수 (다른 날이면 0)
static func refresh_count(p: Profile, day_key: String) -> int:
	return int(p.daily.get("refresh", 0)) if p.daily.get("day", "") == day_key else 0


## 하루 무료 새로 고침 수 `daily_shop.refresh.free` (앞에서부터, 광고 없음 — 221 바뀜 2). 없으면 0
static func refresh_free(meta: MetaDefs) -> int:
	return maxi(0, int(meta.raw.get("daily_shop", {}).get("refresh", {}).get("free", 0)))


## 무료 뒤 광고 새로 고침 수 `ads.daily.shop_refresh`. 없으면 0
static func refresh_ads(meta: MetaDefs) -> int:
	return maxi(0, int(meta.raw.get("ads", {}).get("daily", {}).get("shop_refresh", 0)))


## 하루 최대 = 무료 + 광고 (초기값 1 + 2 = 3)
static func refresh_max(meta: MetaDefs) -> int:
	return refresh_free(meta) + refresh_ads(meta)


## 다음 새로 고침이 무료(광고 없음)인가 — 오늘 횟수 < 무료 수
static func next_refresh_free(p: Profile, meta: MetaDefs, day_key: String) -> bool:
	return refresh_count(p, day_key) < refresh_free(meta)


## 다음 새로 고침을 광고로 할 수 있는가 (무료를 다 쓰고, 최대 전)
static func can_refresh_ad(p: Profile, meta: MetaDefs, day_key: String) -> bool:
	return can_refresh(p, meta, day_key) and not next_refresh_free(p, meta, day_key)


static func can_refresh(p: Profile, meta: MetaDefs, day_key: String) -> bool:
	return refresh_count(p, day_key) < refresh_max(meta)


## 무료 차례거나 광고를 본 뒤 (또는 광고 건너뛰기): 횟수 +1, 골드 칸의 산 표시를 지운다 (무료·코어 칸은 남김). 값은 없다.
## 오늘 최대면 false (안 바뀜)
static func refresh(p: Profile, meta: MetaDefs, now: int, offset: int) -> bool:
	var key := Shop.day_key(now, offset)
	if not can_refresh(p, meta, key):
		return false
	_roll_day(p, key)
	p.daily["refresh"] = int(p.daily.get("refresh", 0)) + 1
	var ss := slots(meta)
	p.daily["bought"] = p.daily["bought"].filter(func(s: int) -> bool: return s < ss.size() and ss[s]["cost_kind"] != "gold")
	return true
