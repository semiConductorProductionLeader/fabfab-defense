class_name DailyShop
extends RefCounted
## 일일 상점 (구현사항 85 §3): 매일 바뀌는 칸. 오늘의 품목은 날짜 번호로만 정한다 (저장하지 않는다).
## 서버 MetaRules.daily*와 같은 식이다 — 두 쪽 테스트가 같은 확인 표를 본다.

const DAY := 86400
const MOD := 2147483647


## 내림 나눗셈 (1970년 전 시각도 Java Math.floorDiv와 같게)
static func day_index(now: int, offset: int) -> int:
	var t := now + offset
	return (t - posmod(t, DAY)) / DAY


static func seconds_left(now: int, offset: int) -> int:
	return DAY - posmod(now + offset, DAY)


## 날짜·칸 → 0 … n−1. 64비트 정수 곱·나머지·시프트뿐 (Java와 같은 값)
static func pick(day: int, slot: int, n: int) -> int:
	var h := posmod(day * 7919 + slot * 104729 + 12345, MOD)
	for i in 3:
		h = (h * 48271) % MOD
		h = h ^ (h >> 11)
	return h % n


static func slots(meta: MetaDefs) -> Array:
	return meta.raw.get("daily_shop", {}).get("slots", [])


## 오늘의 칸들: {slot, cost_kind, cost, kind, count, grade?, unit_id?}
static func offers(meta: MetaDefs, defs: Defs, day: int) -> Array:
	var out := []
	var ss := slots(meta)
	for i in ss.size():
		var s: Dictionary = ss[i]
		var o := {"slot": i, "cost_kind": s["cost_kind"], "cost": s["cost"], "kind": s["kind"], "count": s["count"]}
		if s["kind"] == "cards":
			var pool: Array = defs.units_by_grade[s["grade"]]
			o["grade"] = s["grade"]
			o["unit_id"] = (pool[pick(day, i, pool.size())] as UnitDef).id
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
	var o: Dictionary = offers(meta, defs, day_index(now, offset))[slot]
	match o["cost_kind"]:
		"gold":
			p.gold -= o["cost"]
		"diamonds":
			p.diamonds -= o["cost"]
	if p.daily.get("day", "") != key:
		p.daily = {"day": key, "bought": []}
	p.daily["bought"].append(slot)
	if o["kind"] == "cores":
		p.cores += o["count"]
		return [{"kind": "cores", "amount": o["count"]}]
	p.cards[o["unit_id"]] = p.card_count(o["unit_id"]) + o["count"]
	return [{"kind": "cards", "amount": o["count"], "unit_id": o["unit_id"]}]
