class_name StoreIap
extends IapService
## 실제 스토어 결제 (구현사항 215 §3-1). 엔진 싱글톤 FabBilling을 감싼다 — iOS는 fab_social_auth 확장 안 StoreKit 2 (§4),
## 안드로이드는 fab_billing 플러그인 (§5). 둘이 같은 메서드·신호를 가진다:
##   start(store_ids, consumable_ids) · purchase(store_id) · finish(store_id, receipt, consumable) · restore()
##   products_loaded(json) · purchase_done(store_id, ok, receipt, code) · unfinished_found(store_id, receipt)
## 게임 id ↔ 스토어 id는 StoreCatalog로 바꾸고, 표에 없는 스토어 id는 버린다.

var plugin: Object
var catalog: StoreCatalog
var _prices := {} # 게임 id → 현지 가격 글자


func _init(p_plugin: Object, p_catalog: StoreCatalog) -> void:
	plugin = p_plugin
	catalog = p_catalog
	plugin.connect("products_loaded", _on_products_loaded)
	plugin.connect("purchase_done", _on_purchase_done)
	plugin.connect("unfinished_found", _on_unfinished_found)


func start() -> void:
	plugin.call("start", catalog.store_ids(), catalog.consumable_store_ids())


func purchase(product_id: String) -> void:
	var sid := catalog.store_id(product_id)
	if sid == "":
		purchased.emit(product_id, false, "", "UNAVAILABLE")
		return
	plugin.call("purchase", sid)


func finish(product_id: String, receipt: String) -> void:
	var sid := catalog.store_id(product_id)
	if sid != "" and receipt != "":
		plugin.call("finish", sid, receipt, catalog.is_consumable(product_id))


func price_text(product_id: String) -> String:
	return _prices.get(product_id, "")


func can_restore() -> bool:
	return true


func restore() -> void:
	plugin.call("restore")


func _on_products_loaded(json: String) -> void:
	var j := JSON.new()
	if j.parse(json) != OK:
		return
	var list: Variant = j.data
	if not list is Array:
		return
	for e in list:
		if e is Dictionary:
			var id := catalog.game_id(str(e.get("id", "")))
			var price := str(e.get("price", ""))
			if id != "" and price != "":
				_prices[id] = price
	products_changed.emit()


func _on_purchase_done(store_id: String, ok: bool, receipt: String, code: String) -> void:
	var id := catalog.game_id(store_id)
	if id == "":
		return
	ok = ok and receipt != ""
	purchased.emit(id, ok, receipt if ok else "", "" if ok else (code if code != "" else "FAILED"))


func _on_unfinished_found(store_id: String, receipt: String) -> void:
	var id := catalog.game_id(store_id)
	if id != "" and receipt != "":
		unfinished.emit(id, receipt)
