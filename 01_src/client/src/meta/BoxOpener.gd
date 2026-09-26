class_name BoxOpener
extends RefCounted
## 상자 열기와 확률 공개 (구현사항 13 §7). 보상 항목 지급(grant_item)은 패스·상품도 같이 쓴다.
## 항목: {kind: gold|diamonds|cores, min, max} | {kind: relic_shards, min, max, facility_id?} (149 §5, id가 없으면 무작위 유물) | {kind: cards, grade, count} | {kind: box, id}


## 다이아가 모자라거나 없는 상자면 빈 배열 (아무것도 안 바뀜). pay = false면 공짜로 연다 (광고·패스)
static func open(p: Profile, meta: MetaDefs, defs: Defs, box_id: String, rng: RandomNumberGenerator, pay: bool = true) -> Array:
	var b := meta.box(box_id)
	if b.is_empty() or (pay and p.diamonds < b["price_diamonds"]):
		return []
	if pay:
		p.diamonds -= b["price_diamonds"]
	var out := []
	for it in b["guaranteed"]:
		out.append_array(grant_item(p, meta, defs, it, rng))
	for i in b["rolls"]:
		out.append_array(grant_item(p, meta, defs, roll_item(b, rng), rng))
	return out


## 10개 열기 (구현사항 23 §2): 다이아가 가격 × n보다 적으면 빈 배열 (일부만 열지 않는다).
## 아니면 open을 n번 부른 것과 같다
static func open_many(p: Profile, meta: MetaDefs, defs: Defs, box_id: String, rng: RandomNumberGenerator, n: int) -> Array:
	var b := meta.box(box_id)
	if b.is_empty() or n < 1 or p.diamonds < b["price_diamonds"] * n:
		return []
	var out := []
	for i in n:
		out.append_array(open(p, meta, defs, box_id, rng, true))
	return out


const MERGE_ORDER := ["gold", "diamonds", "cores", "cards", "relic_shards"]


## 같은 항목(kind, 카드는 unit_id, 유물 조각은 facility_id)을 합친다. 재화 먼저(골드→다이아→코어), 카드는 높은 등급 먼저,
## 유물 조각은 카드 다음,
## 같으면 처음 나온 순서. 표시 전용 (구현사항 23 §2)
static func merge(items: Array, defs: Defs) -> Array:
	var out := []
	var at := {}
	for it in items:
		var key := "%s/%s/%s/%s" % [it["kind"], it.get("unit_id", ""), it.get("facility_id", ""), it.get("id", "")]
		if at.has(key) and it.has("amount"):  # 이모트처럼 수가 없는 항목은 따로 둔다 (189 §4-4)
			out[at[key]]["amount"] += it["amount"]
		else:
			at[key] = out.size()
			out.append(it.duplicate())
	var ranked := []
	for i in out.size():
		var it: Dictionary = out[i]
		var k := MERGE_ORDER.find(it["kind"])
		var grade := 0
		if it["kind"] == "cards" and defs.unit_by_id.has(it.get("unit_id", "")):
			grade = defs.unit_by_id[it["unit_id"]].grade
		ranked.append([k if k >= 0 else MERGE_ORDER.size(), -grade, i])
	ranked.sort()
	var sorted := []
	for r in ranked:
		sorted.append(out[r[2]])
	return sorted


## 표에서 항목 하나를 누적 bp로 고른다
static func roll_item(b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var r := rng.randi_range(0, 9999)
	var acc := 0
	for row in b["table"]:
		acc += row["bp"]
		if r < acc:
			return row["item"]
	return b["table"][-1]["item"]


## 항목 하나를 프로필에 더하고 결과 [{kind, amount, unit_id?, facility_id?}]를 돌려준다
static func grant_item(p: Profile, meta: MetaDefs, defs: Defs, it: Dictionary, rng: RandomNumberGenerator) -> Array:
	match it["kind"]:
		"gold", "diamonds", "cores":
			var n := rng.randi_range(it["min"], it["max"])
			p.set(it["kind"], p.get(it["kind"]) + n)
			return [{"kind": it["kind"], "amount": n}]
		"cards":
			var pool: Array = defs.units_by_grade[it["grade"]]
			var u: UnitDef = pool[rng.randi_range(0, pool.size() - 1)]
			p.cards[u.id] = p.card_count(u.id) + it["count"]
			return [{"kind": "cards", "amount": it["count"], "unit_id": u.id}]
		"relic_shards":
			return [RelicDraw.grant(p, meta, rng, it["min"], it["max"], it.get("facility_id", ""))]
		"box":
			return open(p, meta, defs, it["id"], rng, false)
		"emote":
			# 185 §3-1: 처음이면 프로필에, 가졌으면 dup 항목(다이아)
			if p.emotes.has(it["id"]):
				return grant_item(p, meta, defs, it["dup"], rng) if it.has("dup") else []
			p.emotes.append(String(it["id"]))
			return [{"kind": "emote", "id": it["id"]}]
		"bundle":
			# 185 §3-2: 안 항목을 차례로
			var out := []
			for sub: Dictionary in it["items"]:
				out.append_array(grant_item(p, meta, defs, sub, rng))
			return out
	push_warning("unknown reward kind: %s" % it["kind"])
	return []


## 확률 공개 표 (화면은 이 함수만 쓴다). 확정 항목이 먼저 (100%), 그다음 뽑기 표
static func probability_rows(meta: MetaDefs, box_id: String) -> Array:
	var b := meta.box(box_id)
	var out := []
	if b.is_empty():
		return out
	for it in b["guaranteed"]:
		out.append({"item": it, "guaranteed": true, "percent_text": percent_text(10000)})
	for row in b["table"]:
		out.append({"item": row["item"], "guaranteed": false, "percent_text": percent_text(row["bp"])})
	return out


## bp → "12.34%"
static func percent_text(bp: int) -> String:
	return "%d.%02d%%" % [bp / 100, bp % 100]
