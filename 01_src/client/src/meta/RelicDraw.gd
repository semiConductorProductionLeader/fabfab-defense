class_name RelicDraw
extends RefCounted
## 유물 뽑기 (구현사항 149 §4): 값(relic_draw.cost_kind)을 내고, 한 번에 유물 하나를 고르게 뽑아 그 조각 min~max개.


## n번 뽑는 값
static func price(meta: MetaDefs, n: int) -> int:
	return int(meta.raw["relic_draw"]["cost"]) * n


static func can_draw(p: Profile, meta: MetaDefs, n: int) -> bool:
	var kind: String = meta.raw["relic_draw"]["cost_kind"]
	if kind != "gold" and kind != "diamonds":
		return false  # 서버와 같게 (MetaRules.relicDraw)
	return p.get(kind) >= price(meta, n)


## n = 1 또는 10. 값이 모자라거나 n이 틀리면 빈 배열 (아무것도 안 바뀜). 결과 [{kind: relic_shards, amount, facility_id}]
static func draw(p: Profile, meta: MetaDefs, rng: RandomNumberGenerator, n: int) -> Array:
	var d: Dictionary = meta.raw["relic_draw"]
	if (n != 1 and n != 10) or not can_draw(p, meta, n):
		return []
	var kind: String = d["cost_kind"]
	p.set(kind, p.get(kind) - price(meta, n))
	var out := []
	for i in n:
		out.append(grant(p, meta, rng, d["min"], d["max"]))
	return out


## 유물 하나를 고르게 뽑아 조각 lo~hi개를 더한다 (상자·패스의 relic_shards 항목도 이것).
## fixed_id가 있으면 그 유물 (결제 상품·패스 보상, 149 리뷰 I-2)
static func grant(p: Profile, meta: MetaDefs, rng: RandomNumberGenerator, lo: int, hi: int, fixed_id: String = "") -> Dictionary:
	var fs: Array = meta.raw["facilities"]
	var id := fixed_id if fixed_id != "" else String(fs[rng.randi_range(0, fs.size() - 1)]["id"])
	var amount := rng.randi_range(lo, hi)
	p.facility_shards[id] = p.shard_count(id) + amount
	return {"kind": "relic_shards", "amount": amount, "facility_id": id}
