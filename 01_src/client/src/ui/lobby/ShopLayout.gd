class_name ShopLayout
extends RefCounted
## 상점 탭 배치 순수 로직 (구현사항 83 §4): 추천 배너, 다이아 묶음, 최고 가치, 특별 상품, 그림

const ART_DIR := "res://assets/sprites/shop/"
const FEATURED := "starter_pack"
## 상품 id → 그림 (다이아 묶음은 크기별, 나머지는 id와 같은 이름이 없을 때만)
const PRODUCT_ART := {"diamonds_s": "dia_s", "diamonds_m": "dia_m", "diamonds_l": "dia_l", "diamonds_xl": "dia_xl", "diamonds_xxl": "dia_xxl", "pass_premium": "pass"}


## 맨 위 배너 상품: 스타터 팩을 아직 살 수 있으면 그것, 아니면 ""
static func featured(p: Profile, meta: MetaDefs, now: int) -> String:
	if meta.product(FEATURED).is_empty():
		return ""
	return FEATURED if LobbyModel.product_button(p, meta, FEATURED, now)["state"] == LobbyModel.READY else ""


## 다이아 묶음(diamonds_*)의 다이아 수, 아니면 0. 광고 건너뛰기도 다이아 300만 주지만 묶음이 아니다 (215 §2-3)
static func diamond_amount(meta: MetaDefs, id: String) -> int:
	var g: Array = meta.product(id).get("grants", [])
	if not id.begins_with("diamonds_") or g.size() != 1 or g[0]["kind"] != "diamonds":
		return 0
	return g[0]["min"]


static func diamond_products(meta: MetaDefs) -> Array[String]:
	var out: Array[String] = []
	for pr in meta.raw["products"]:
		if diamond_amount(meta, pr["id"]) > 0:
			out.append(pr["id"])
	return out


## 원당 다이아가 가장 많은 묶음 (같으면 앞). 다이아 상품이 없으면 ""
static func best_value(meta: MetaDefs) -> String:
	var best := ""
	var best_v := -1.0
	for id in diamond_products(meta):
		var v := float(diamond_amount(meta, id)) / maxf(1.0, float(meta.product(id)["price_krw"]))
		if v > best_v:
			best = id
			best_v = v
	return best


## 다이아도 배너도 아닌 상품 (products 순서, 스타터 팩은 맨 뒤)
static func special_products(meta: MetaDefs, p_featured: String) -> Array[String]:
	var out: Array[String] = []
	var tail: Array[String] = []
	for pr in meta.raw["products"]:
		var id: String = pr["id"]
		if id == p_featured or diamond_amount(meta, id) > 0:
			continue
		if id == FEATURED:
			tail.append(id)
		else:
			out.append(id)
	return out + tail


static func product_art(id: String) -> String:
	return PRODUCT_ART.get(id, id)


## 그림이 없으면 null (31 §7: 빈자리)
static func art(name: String) -> Texture2D:
	var path := ART_DIR + name + ".png"
	return load(path) if ResourceLoader.exists(path) else null
