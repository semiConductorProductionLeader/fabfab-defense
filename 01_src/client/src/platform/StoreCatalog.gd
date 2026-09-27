class_name StoreCatalog
extends RefCounted
## 게임 상품 id ↔ 스토어 상품 id (구현사항 215 §2). 서버 StoreCatalog.java와 같은 data/store_products.json.
## type: consumable / non_consumable / non_renewing(애플 비갱신 구독 = 패스). 구글은 non_consumable만 소비하지 않는다.

const PATH := "res://data/store_products.json"

var bundle_id := ""
var _store_of := {} # 게임 id → 스토어 id
var _game_of := {} # 스토어 id → 게임 id
var _type_of := {} # 게임 id → type


static func load_file(path := PATH) -> StoreCatalog:
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
	return from_dict(d if d is Dictionary else {})


static func from_dict(d: Dictionary) -> StoreCatalog:
	var c := StoreCatalog.new()
	c.bundle_id = str(d.get("bundle_id", ""))
	for p in d.get("products", []):
		if p is Dictionary:
			var id := str(p.get("id", ""))
			var sid := str(p.get("store_id", ""))
			if id != "" and sid != "":
				c._store_of[id] = sid
				c._game_of[sid] = id
				c._type_of[id] = str(p.get("type", "consumable"))
	return c


## 없으면 ""
func store_id(game_id: String) -> String:
	return _store_of.get(game_id, "")


## 없으면 "" (표에 없는 스토어 상품은 버린다)
func game_id(p_store_id: String) -> String:
	return _game_of.get(p_store_id, "")


func type_of(game_id_: String) -> String:
	return _type_of.get(game_id_, "")


## 구글: 지급 뒤 소비하나 (아니면 인정만)
func is_consumable(game_id_: String) -> bool:
	return _type_of.has(game_id_) and _type_of[game_id_] != "non_consumable"


func game_ids() -> Array:
	return _store_of.keys()


func store_ids() -> PackedStringArray:
	return PackedStringArray(_store_of.values())


func consumable_store_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _store_of:
		if is_consumable(id):
			out.append(_store_of[id])
	return out
