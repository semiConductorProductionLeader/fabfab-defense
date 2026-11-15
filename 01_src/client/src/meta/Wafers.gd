class_name Wafers
extends RefCounted
## 웨이퍼 = 판 시작 에너지 (구현사항 119 §2). 프로필 wafers(−1 = 가득, 쓴 적 없음)·wafer_at(그 값이 맞았던 유닉스 초).
## 서버 MetaRules도 같은 식이다. 값은 meta.json "wafers".


static func _w(meta: MetaDefs) -> Dictionary:
	return meta.raw["wafers"]


## 자연 회복 상한: 광고 제거를 샀으면 ad_free_max_bonus 더 (구현사항 215 §2-3). 서버 MetaRules.waferMax와 같다
static func max_of(p: Profile, meta: MetaDefs) -> int:
	var w := _w(meta)
	return int(w["max"]) + (int(w.get("ad_free_max_bonus", 0)) if p.ad_free else 0)


## 다이아 충전 개수: 늘어난 상한만큼 더 (서버 MetaRules.waferRefillAmount)
static func refill_amount(p: Profile, meta: MetaDefs) -> int:
	return int(_w(meta)["refill_amount"]) + max_of(p, meta) - int(_w(meta)["max"])


## 저장 값을 지금으로 맞춘다 (가득이면 시계를 멈춰 둔다, 시계가 뒤로 가도 줄지 않음)
static func sync(p: Profile, meta: MetaDefs, now: int) -> void:
	var w := _w(meta)
	var mx := max_of(p, meta)
	if p.wafers < 0:
		p.wafers = mx
	if p.wafers >= mx:
		p.wafer_at = now
		return
	var regen: int = w["regen_sec"]
	var n := maxi(0, (now - p.wafer_at) / regen)
	p.wafers = mini(mx, p.wafers + n)
	p.wafer_at += n * regen
	if p.wafers >= mx:
		p.wafer_at = now


## 저장을 바꾸지 않고 지금 개수
static func count(p: Profile, meta: MetaDefs, now: int) -> int:
	var q := Profile.new()
	q.wafers = p.wafers
	q.wafer_at = p.wafer_at
	q.ad_free = p.ad_free
	sync(q, meta, now)
	return q.wafers


## 다음 1개까지 남은 초. 가득(넘침)이면 0
static func next_in(p: Profile, meta: MetaDefs, now: int) -> int:
	var q := Profile.new()
	q.wafers = p.wafers
	q.wafer_at = p.wafer_at
	q.ad_free = p.ad_free
	sync(q, meta, now)
	if q.wafers >= max_of(q, meta):
		return 0
	return q.wafer_at + int(_w(meta)["regen_sec"]) - maxi(now, q.wafer_at)


## 한 판 값 (오늘의 도전 "도전!" 버튼의 웨이퍼 수, 340 §4)
static func cost(meta: MetaDefs) -> int:
	return int(_w(meta)["cost"])


static func can_play(p: Profile, meta: MetaDefs, now: int) -> bool:
	return count(p, meta, now) >= int(_w(meta)["cost"])


## 판 하나를 시작하며 쓴다. 모자라면 false (바뀌지 않음)
static func spend(p: Profile, meta: MetaDefs, now: int) -> bool:
	if not can_play(p, meta, now):
		return false
	sync(p, meta, now)
	p.wafers -= int(_w(meta)["cost"])
	return true


## 광고·다이아로 받음: max를 넘을 수 있다 (cap까지)
static func add(p: Profile, meta: MetaDefs, now: int, n: int) -> void:
	sync(p, meta, now)
	p.wafers = mini(int(_w(meta)["cap"]), p.wafers + n)


## 다이아 충전. 다이아가 모자라면 false
static func refill(p: Profile, meta: MetaDefs, now: int) -> bool:
	var w := _w(meta)
	if p.diamonds < int(w["refill_diamonds"]):
		return false
	p.diamonds -= int(w["refill_diamonds"])
	add(p, meta, now, refill_amount(p, meta))
	return true
