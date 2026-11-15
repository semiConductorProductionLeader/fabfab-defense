class_name Shop
extends RefCounted
## 광고 보상과 상품 지급 (구현사항 13 §10). 광고·결제 자체는 AdService / IapService.

## 혼자 판 다시 도전 광고 (339 §7): meta.json ads.daily에 없다 — 한도는 판마다 한 번(화면이 센다), 지급 없음
const RETRY_AD_KIND := "retry"


## 기기 현지 날짜 "YYYY-MM-DD"
static func day_key(now: int, utc_offset_sec: int) -> String:
	var d := Time.get_date_dict_from_unix_time(now + utc_offset_sec)
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]


## 날짜가 바뀌었으면 횟수를 비운다
static func _roll_day(p: Profile, day: String) -> void:
	if p.ads.get("day", "") != day:
		p.ads = {"day": day, "counts": {}}


static func ad_available(p: Profile, meta: MetaDefs, kind: String, day: String) -> bool:
	if kind == RETRY_AD_KIND:
		return true  # 하루 제한 없음 (339 §7)
	var daily: Dictionary = meta.raw["ads"]["daily"]
	if not daily.has(kind):
		return false
	# 일일 상점 새로 고침은 횟수를 일일 상점이 센다 (daily.refresh — 품목 식에 들어감, 221 바뀜)
	if kind == DailyShop.AD_KIND:
		return DailyShop.can_refresh_ad(p, meta, day)
	var limit: int = daily[kind]
	if limit < 0:
		return true
	_roll_day(p, day)
	return int(p.ads["counts"].get(kind, 0)) < limit


## 광고를 끝까지 본 뒤 (또는 ad_free). 횟수를 올리고 보상을 준다. 거부면 빈 배열.
## double_reward는 횟수만 확인하고 보상은 MatchRewards.apply(doubled = true)가 한다
## now: 웨이퍼 광고의 충전 시계 (119 §2)
static func grant_ad(p: Profile, meta: MetaDefs, defs: Defs, kind: String, day: String, rng: RandomNumberGenerator, now: int = 0) -> Array:
	# 새로 고침은 DailyShop.refresh가 한다 (화면이 본 날·횟수가 필요, MetaContext.refresh_daily)
	if kind == DailyShop.AD_KIND or not ad_available(p, meta, kind, day):
		return []
	_roll_day(p, day)
	p.ads["counts"][kind] = int(p.ads["counts"].get(kind, 0)) + 1
	var ads: Dictionary = meta.raw["ads"]
	match kind:
		"gold":
			var n: int = ads["gold_amount"]
			p.gold += n
			return [{"kind": "gold", "amount": n}]
		"free_box":
			return BoxOpener.open(p, meta, defs, ads["free_box_id"], rng, false)
		"wafers":
			var w: int = meta.raw["wafers"]["ad_amount"]
			Wafers.add(p, meta, now, w)
			return [{"kind": "wafers", "amount": w}]
	return []


static func can_buy(p: Profile, meta: MetaDefs, id: String, now: int) -> bool:
	var prod := meta.product(id)
	if prod.is_empty():
		return false
	match id:
		"ad_free":
			return not p.ad_free
		"starter_pack":
			return not p.starter_pack_bought
		"pass_premium":
			return not SeasonPass.has_premium(p, meta, now)
	return true


## 결제 성공 뒤 부른다. 살 수 없는 상품이면 false이고 아무것도 바뀌지 않는다
## out: 받은 항목을 덧붙인다 (결과 창, 175 리뷰 I-1)
static func grant_product(p: Profile, meta: MetaDefs, defs: Defs, id: String, now: int, rng: RandomNumberGenerator, out: Array = []) -> bool:
	if not can_buy(p, meta, id, now):
		return false
	match id:
		"ad_free":
			Wafers.sync(p, meta, now) # 늘어난 상한으로 지금부터 회복 (215 §2-3)
			p.ad_free = true
		"starter_pack":
			p.starter_pack_bought = true
		"pass_premium":
			SeasonPass.buy_premium(p, meta, now)
	for it in meta.product(id)["grants"]:
		out.append_array(BoxOpener.grant_item(p, meta, defs, it, rng))
	return true
