extends GutTest
## 구현사항 13 §10: 광고·결제·상점

const E := 1788220800

var meta: MetaDefs
var defs: Defs
var p: Profile
var _got := []


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)
	_got = []


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 2
	return r


func _on_signal(a: String, b: bool, _receipt := "", _code := "") -> void:
	_got.append([a, b])


func test_day_key_local_offset() -> void:
	assert_eq(Shop.day_key(E, 0), "2026-09-01")
	assert_eq(Shop.day_key(E - 1, 0), "2026-08-31")
	assert_eq(Shop.day_key(E - 1, 9 * 3600), "2026-09-01", "한국 시간이면 이미 9월 1일")


func test_ad_daily_limits_and_reset_next_day() -> void:
	for i in 3:
		assert_true(Shop.ad_available(p, meta, "gold", "2026-09-01"))
		assert_eq(Shop.grant_ad(p, meta, defs, "gold", "2026-09-01", _rng()).size(), 1)
	assert_false(Shop.ad_available(p, meta, "gold", "2026-09-01"))
	assert_eq(Shop.grant_ad(p, meta, defs, "gold", "2026-09-01", _rng()), [])
	assert_true(Shop.ad_available(p, meta, "gold", "2026-09-02"), "다음 날 초기화")
	# 285 §3 (전 266 §1 하루 5번): 보상 2배는 하루 3번
	for i in 3:
		assert_true(Shop.ad_available(p, meta, "double_reward", "2026-09-01"))
		assert_eq(Shop.grant_ad(p, meta, defs, "double_reward", "2026-09-01", _rng()), [])
	assert_false(Shop.ad_available(p, meta, "double_reward", "2026-09-01"), "네 번째는 없음")
	assert_true(Shop.ad_available(p, meta, "double_reward", "2026-09-02"))
	assert_false(Shop.ad_available(p, meta, "no_such", "2026-09-01"))


## 339 §7: 다시 도전 광고는 meta.json ads.daily에 없고 늘 쓸 수 있다 (한도는 판마다 한 번 — 화면이 센다)
func test_retry_ad_always_available() -> void:
	assert_false(meta.raw["ads"]["daily"].has(Shop.RETRY_AD_KIND), "데이터(해시)에 넣지 않는다")
	for i in 10:
		assert_true(Shop.ad_available(p, meta, Shop.RETRY_AD_KIND, "2026-09-01"))
	assert_eq(Shop.RETRY_AD_KIND, "retry")


func test_ad_gold_and_free_box() -> void:
	var g0 := p.gold
	assert_eq(Shop.grant_ad(p, meta, defs, "gold", "d", _rng()), [{"kind": "gold", "amount": 200}])
	assert_eq(p.gold, g0 + 200)
	var d0 := p.diamonds
	assert_eq(Shop.grant_ad(p, meta, defs, "free_box", "d", _rng()).size(), 4, "일반 상자 공짜 (골드 확정 + 뽑기 3)")
	assert_eq(p.diamonds, d0)
	assert_false(Shop.ad_available(p, meta, "free_box", "d"))


func test_products_grant() -> void:
	var d0 := p.diamonds
	assert_true(Shop.grant_product(p, meta, defs, "diamonds_m", E, _rng()))
	assert_eq(p.diamonds, d0 + 650)
	assert_true(Shop.can_buy(p, meta, "diamonds_m", E), "여러 번 살 수 있다")
	assert_true(Shop.grant_product(p, meta, defs, "diamonds_xl", E, _rng()))
	assert_eq(p.diamonds, d0 + 650 + 3600)
	assert_true(Shop.grant_product(p, meta, defs, "diamonds_xxl", E, _rng()))
	assert_eq(p.diamonds, d0 + 650 + 3600 + 7800)
	assert_false(Shop.grant_product(p, meta, defs, "no_such", E, _rng()))


func test_once_products() -> void:
	var g0 := p.gold
	assert_true(Shop.can_buy(p, meta, "starter_pack", E))
	assert_true(Shop.grant_product(p, meta, defs, "starter_pack", E, _rng()))
	assert_eq(p.gold, g0 + 3000)
	assert_true(p.starter_pack_bought)
	assert_false(Shop.can_buy(p, meta, "starter_pack", E))
	assert_false(Shop.grant_product(p, meta, defs, "starter_pack", E, _rng()))
	assert_true(Shop.grant_product(p, meta, defs, "ad_free", E, _rng()))
	assert_true(p.ad_free)
	assert_false(Shop.can_buy(p, meta, "ad_free", E))


func test_pass_premium_product() -> void:
	assert_true(Shop.can_buy(p, meta, "pass_premium", E))
	assert_true(Shop.grant_product(p, meta, defs, "pass_premium", E, _rng()))
	assert_true(SeasonPass.has_premium(p, meta, E))
	assert_false(Shop.can_buy(p, meta, "pass_premium", E))
	assert_true(Shop.can_buy(p, meta, "pass_premium", E + 30 * 86400), "다음 시즌엔 다시 살 수 있다")


func test_fake_services_emit() -> void:
	var ads := FakeAds.new()
	ads.finished.connect(_on_signal)
	ads.show_rewarded("gold")
	ads.fail_next = true
	ads.show_rewarded("gold")
	ads.show_rewarded("free_box")
	var iap := FakeIap.new()
	iap.purchased.connect(_on_signal)
	iap.purchase("diamonds_s")
	iap.fail_next = true
	iap.purchase("ad_free")
	assert_eq(_got, [["gold", true], ["gold", false], ["free_box", true], ["diamonds_s", true], ["ad_free", false]])


## 37 §3: 가짜 결제는 서버가 받는 가짜 영수증을 준다
func test_fake_iap_gives_fake_receipt() -> void:
	var iap := FakeIap.new()
	var got := []
	iap.purchased.connect(func(id: String, ok: bool, receipt: String, code: String) -> void: got.append([id, ok, receipt, code]))
	iap.purchase("diamonds_s")
	iap.fail_next = true
	iap.purchase("ad_free")
	assert_true(str(got[0][2]).begins_with("fake:diamonds_s:"))
	assert_eq(got[0][3], "")
	assert_eq(got[1][2], "", "실패면 영수증 없음")
	assert_eq(got[1][3], "FAILED", "실패 코드 (215 §3-1)")
	iap.fail_code = "CANCELLED"
	iap.fail_next = true
	iap.purchase("diamonds_s")
	assert_eq(got[2][3], "CANCELLED")
	iap.finish("diamonds_s", got[0][2])
	assert_eq(iap.finished, [got[0][2]])


## 175 §2: 스타터 팩 부품 10개는 설비 하나를 무작위로 (고정 설비가 아니다)
func test_starter_pack_parts_random_facility() -> void:
	var got := {}
	for s in range(12):
		var q := Profile.new_from(meta)
		var r := RandomNumberGenerator.new()
		r.seed = s
		assert_true(Shop.grant_product(q, meta, defs, "starter_pack", E, r))
		var ids := q.facility_shards.keys().filter(func(k): return int(q.facility_shards[k]) > 0)
		assert_eq(ids.size(), 1, "한 설비로")
		assert_eq(int(q.facility_shards[ids[0]]), 10)
		got[ids[0]] = true
	assert_gt(got.size(), 1, "시드마다 다른 설비가 나올 수 있다")
