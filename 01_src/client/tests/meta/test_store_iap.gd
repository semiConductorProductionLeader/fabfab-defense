extends GutTest
## 구현사항 215 §3-1: StoreCatalog·StoreIap (가짜 FabBilling 싱글톤)


## 네이티브 FabBilling과 같은 메서드·신호 (216 §1)
class FakePlugin extends RefCounted:
	signal products_loaded(json: String)
	signal purchase_done(store_id: String, ok: bool, receipt: String, code: String)
	signal unfinished_found(store_id: String, receipt: String)
	var calls := []

	func start(store_ids: PackedStringArray, consumable_ids: PackedStringArray) -> void:
		calls.append(["start", store_ids, consumable_ids])

	func purchase(store_id: String) -> void:
		calls.append(["purchase", store_id])

	func finish(store_id: String, receipt: String, consumable: bool) -> void:
		calls.append(["finish", store_id, receipt, consumable])

	func restore() -> void:
		calls.append(["restore"])


const P := "com.factoryjam.fabfabdefense."

var plugin: FakePlugin
var iap: StoreIap
var got := []


func before_each() -> void:
	plugin = FakePlugin.new()
	iap = StoreIap.new(plugin, StoreCatalog.load_file())
	got = []
	iap.purchased.connect(func(id: String, ok: bool, receipt: String, code: String) -> void: got.append([id, ok, receipt, code]))
	iap.unfinished.connect(func(id: String, receipt: String) -> void: got.append(["unfinished", id, receipt]))


func test_catalog_maps_ids() -> void:
	var c := StoreCatalog.load_file()
	assert_eq(c.bundle_id, "com.factoryjam.fabfabdefense")
	assert_eq(c.store_id("diamonds_s"), P + "diamonds_s")
	assert_eq(c.game_id(P + "pass_premium"), "pass_premium")
	assert_eq(c.game_id("com.other.x"), "")
	assert_eq(c.store_id("nope"), "")
	assert_false(c.is_consumable("ad_free"), "광고 건너뛰기만 비소모성")
	assert_true(c.is_consumable("pass_premium"), "패스는 두 스토어 모두 소모성 (215 §2-3)")
	assert_eq(c.type_of("pass_premium"), "consumable")
	assert_true(c.is_consumable("diamonds_xxl"))


func test_start_passes_store_ids() -> void:
	iap.start()
	var call: Array = plugin.calls[0]
	assert_eq(call[0], "start")
	assert_eq((call[1] as PackedStringArray).size(), 8)
	assert_true((call[1] as PackedStringArray).has(P + "ad_free"))
	assert_false((call[2] as PackedStringArray).has(P + "ad_free"))
	assert_eq((call[2] as PackedStringArray).size(), 7)


func test_prices_from_store() -> void:
	var changed := [0]
	iap.products_changed.connect(func() -> void: changed[0] += 1)
	assert_eq(iap.price_text("diamonds_s"), "")
	plugin.products_loaded.emit(JSON.stringify([{"id": P + "diamonds_s", "price": "$0.99"}, {"id": "com.other.x", "price": "$1"},
		{"id": P + "ad_free", "price": ""}]))
	assert_eq(iap.price_text("diamonds_s"), "$0.99")
	assert_eq(iap.price_text("ad_free"), "", "빈 가격은 쓰지 않는다")
	assert_eq(changed[0], 1)
	plugin.products_loaded.emit("not json")
	assert_eq(iap.price_text("diamonds_s"), "$0.99", "깨진 글자는 무시")


func test_purchase_maps_ids_and_codes() -> void:
	iap.purchase("diamonds_m")
	assert_eq(plugin.calls, [["purchase", P + "diamonds_m"]])
	plugin.purchase_done.emit(P + "diamonds_m", true, "apple:jws", "")
	plugin.purchase_done.emit(P + "diamonds_m", false, "", "CANCELLED")
	plugin.purchase_done.emit(P + "diamonds_m", false, "", "")
	plugin.purchase_done.emit(P + "diamonds_m", true, "", "")
	plugin.purchase_done.emit("com.other.x", true, "apple:zz", "")
	assert_eq(got, [["diamonds_m", true, "apple:jws", ""], ["diamonds_m", false, "", "CANCELLED"],
		["diamonds_m", false, "", "FAILED"], ["diamonds_m", false, "", "FAILED"]], "영수증 없는 성공은 실패, 모르는 상품은 버림")
	iap.purchase("nope")
	assert_eq(got.back(), ["nope", false, "", "UNAVAILABLE"])


func test_finish_passes_consumable() -> void:
	iap.finish("diamonds_s", "google:t1")
	iap.finish("ad_free", "google:t2")
	iap.finish("pass_premium", "google:t3")
	iap.finish("nope", "google:t4")
	iap.finish("diamonds_s", "")
	assert_eq(plugin.calls, [["finish", P + "diamonds_s", "google:t1", true], ["finish", P + "ad_free", "google:t2", false],
		["finish", P + "pass_premium", "google:t3", true]])


func test_unfinished_and_restore() -> void:
	assert_true(iap.can_restore())
	iap.restore()
	assert_eq(plugin.calls, [["restore"]])
	plugin.unfinished_found.emit(P + "ad_free", "apple:x")
	plugin.unfinished_found.emit("com.other.x", "apple:y")
	plugin.unfinished_found.emit(P + "ad_free", "")
	assert_eq(got, [["unfinished", "ad_free", "apple:x"]])


## 215 §2-1: 한 게임 상품에 스토어 상품 여럿 — 맨 앞을 팔고, 받은 거래는 그 스토어 id·type으로 끝낸다
func test_several_store_ids_per_product() -> void:
	var c := StoreCatalog.from_dict({"bundle_id": "b", "products": [
		{"id": "pass_premium", "store_id": "b.pass_premium2", "type": "non_renewing"},
		{"id": "pass_premium", "store_id": "b.pass_premium", "type": "consumable"},
		{"id": "ad_free", "store_id": "b.ad_free", "type": "non_consumable"},
		{"id": "diamonds_s", "store_id": "b.ad_free", "type": "consumable"}]})
	assert_eq(c.store_id("pass_premium"), "b.pass_premium2")
	assert_eq(c.game_id("b.pass_premium"), "pass_premium")
	assert_eq(c.game_id("b.ad_free"), "ad_free", "겹친 스토어 id는 앞 줄만")
	assert_eq(c.store_id("diamonds_s"), "")
	assert_eq(Array(c.store_ids()), ["b.pass_premium2", "b.pass_premium", "b.ad_free"])
	assert_true(c.is_sold("b.pass_premium2"))
	assert_false(c.is_sold("b.pass_premium"))
	var p := FakePlugin.new()
	var s := StoreIap.new(p, c)
	p.products_loaded.emit(JSON.stringify([{"id": "b.pass_premium", "price": "$1"}, {"id": "b.pass_premium2", "price": "$2"}]))
	assert_eq(s.price_text("pass_premium"), "$2", "파는 줄의 가격만")
	var seen := []
	s.unfinished.connect(func(id: String, r: String) -> void: seen.append([id, r]))
	p.unfinished_found.emit("b.pass_premium", "google:old")
	assert_eq(seen, [["pass_premium", "google:old"]])
	s.finish("pass_premium", "google:old")
	s.finish("pass_premium", "google:new")
	assert_eq(p.calls, [["finish", "b.pass_premium", "google:old", true], ["finish", "b.pass_premium2", "google:new", true]])


## 215 §3-4: 가격 글자 — 스토어가 먼저, 모르면 게임 언어로 (한국어 ₩, 일본어 ¥, 그 밖 $)
func test_price_text_fallbacks() -> void:
	assert_eq(LobbyModel.currency_of("ko"), "KRW")
	assert_eq(LobbyModel.currency_of("ko_KR"), "KRW")
	assert_eq(LobbyModel.currency_of("ja"), "JPY")
	assert_eq(LobbyModel.currency_of("ja_JP"), "JPY")
	assert_eq(LobbyModel.currency_of("en"), "USD")
	assert_eq(LobbyModel.currency_of("en_KR"), "USD", "언어로 정한다")
	assert_eq(LobbyModel.currency_of("zh-Hans_CN"), "USD")
	assert_eq(LobbyModel.usd_text(99), "$0.99")
	assert_eq(LobbyModel.usd_text(4999), "$49.99")
	assert_eq(LobbyModel.usd_text(500), "$5.00")
	assert_eq(LobbyModel.usd_text(123456), "$1,234.56")
	assert_eq(LobbyModel.jpy_text(7800), "¥7,800")
	assert_eq(LobbyModel.jpy_text(160), "¥160")
	assert_eq(LobbyModel.krw_text(59000), "₩59,000")
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new("user://test_store_iap_profile.json"), func() -> int: return 0, RandomNumberGenerator.new())
	c.iap = iap
	var old := TranslationServer.get_locale()
	var want := {"ko": ["₩11,900", "₩5,900", "₩9,900"], "ja": ["¥1,600", "¥800", "¥1,200"], "en": ["$9.99", "$4.99", "$7.99"]}
	for loc in want:
		TranslationServer.set_locale(loc)
		assert_eq([LobbyModel.price_text(c, "diamonds_l"), LobbyModel.price_text(c, "ad_free"),
			LobbyModel.price_text(c, "pass_premium")], want[loc], loc)
	plugin.products_loaded.emit(JSON.stringify([{"id": P + "diamonds_l", "price": "£8.99"}]))
	assert_eq(LobbyModel.price_text(c, "diamonds_l"), "£8.99", "스토어 현지 가격이 먼저")
	TranslationServer.set_locale(old)
	if FileAccess.file_exists("user://test_store_iap_profile.json"):
		DirAccess.remove_absolute("user://test_store_iap_profile.json")
