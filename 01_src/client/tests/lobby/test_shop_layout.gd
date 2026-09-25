extends GutTest
## 구현사항 83 §4: 상점 배치 순수 로직

const E := 1788220800

var meta: MetaDefs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()


func before_each() -> void:
	p = Profile.new_from(meta)


func test_featured_is_starter_until_bought() -> void:
	assert_eq(ShopLayout.featured(p, meta, E), "starter_pack")
	p.starter_pack_bought = true
	assert_eq(ShopLayout.featured(p, meta, E), "")


func test_diamond_products() -> void:
	assert_eq(ShopLayout.diamond_products(meta), ["diamonds_s", "diamonds_m", "diamonds_l", "diamonds_xl", "diamonds_xxl"])
	assert_eq(ShopLayout.product_art("diamonds_xl"), "dia_xl")
	assert_eq(ShopLayout.product_art("diamonds_xxl"), "dia_xxl")


func test_diamond_amount() -> void:
	assert_eq(ShopLayout.diamond_amount(meta, "diamonds_m"), 650)
	assert_eq(ShopLayout.diamond_amount(meta, "starter_pack"), 0, "다이아만 주는 상품이 아니면 0")


func test_best_value_is_most_diamonds_per_won() -> void:
	assert_eq(ShopLayout.best_value(meta), "diamonds_xxl")
	var m := MetaDefs.load_default()
	m.raw["products"][2]["grants"][0]["min"] = 2000
	m.raw["products"][2]["grants"][0]["max"] = 2000
	assert_eq(ShopLayout.best_value(m), "diamonds_s", "값이 바뀌면 계산도 바뀐다")


func test_special_products() -> void:
	assert_eq(ShopLayout.special_products(meta, "starter_pack"), ["ad_free", "pass_premium"])
	assert_eq(ShopLayout.special_products(meta, ""), ["ad_free", "pass_premium", "starter_pack"], "산 스타터 팩은 맨 뒤")


func test_art_missing_is_null() -> void:
	assert_null(ShopLayout.art("no_such_art"))
	assert_not_null(ShopLayout.art("box_normal"))


func test_box_art_names() -> void:
	for b in meta.raw["boxes"]:
		assert_not_null(ShopLayout.art("box_" + String(b["id"])), b["id"])
	for id in ShopLayout.diamond_products(meta):
		assert_not_null(ShopLayout.art(ShopLayout.product_art(id)), id)
	for id in ["ad_free", "pass_premium", "starter_pack"]:
		assert_not_null(ShopLayout.art(ShopLayout.product_art(id)), id)
