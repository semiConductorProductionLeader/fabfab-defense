class_name StoreCatalog
extends RefCounted
## 게임 상품 id ↔ 스토어 상품 id (구현사항 215 §2). 서버 StoreCatalog.java와 같은 data/store_products.json.
## type: consumable / non_consumable / non_renewing(애플 비갱신 구독 — 지금 쓰는 상품은 없다). 구글은 non_consumable만 소비하지 않는다.
## 한 게임 상품에 스토어 상품이 여럿일 수 있다(같은 id가 여러 줄, 215 §2-1): 맨 앞 줄을 팔고, 나머지는 받기만 한다.

const PATH := "res://data/store_products.json"

var bundle_id := ""
var _store_of := {} # 게임 id → 파는 스토어 id (맨 앞 줄)
var _game_of := {} # 스토어 id → 게임 id (모든 줄)
var _type_of_store := {} # 스토어 id → type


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
			if id != "" and sid != "" and not c._game_of.has(sid):
				if not c._store_of.has(id):
					c._store_of[id] = sid
				c._game_of[sid] = id
				c._type_of_store[sid] = str(p.get("type", "consumable"))
	return c


## 파는 스토어 id. 없으면 ""
func store_id(game_id: String) -> String:
	return _store_of.get(game_id, "")


## 없으면 "" (표에 없는 스토어 상품은 버린다)
func game_id(p_store_id: String) -> String:
	return _game_of.get(p_store_id, "")


## 파는 줄의 type
func type_of(game_id_: String) -> String:
	return _type_of_store.get(store_id(game_id_), "")


## 구글: 지급 뒤 소비하나 (아니면 인정만). 파는 줄 기준
func is_consumable(game_id_: String) -> bool:
	return is_consumable_store(store_id(game_id_))


func is_consumable_store(p_store_id: String) -> bool:
	return _type_of_store.has(p_store_id) and _type_of_store[p_store_id] != "non_consumable"


func game_ids() -> Array:
	return _store_of.keys()


## 모든 스토어 id (파는 것 + 받기만 하는 것): 끝나지 않은 거래를 찾을 때
func store_ids() -> PackedStringArray:
	return PackedStringArray(_game_of.keys())


func consumable_store_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for sid in _game_of:
		if is_consumable_store(sid):
			out.append(sid)
	return out


## 파는 스토어 id인가 (가격은 이것만 보인다)
func is_sold(p_store_id: String) -> bool:
	return _game_of.has(p_store_id) and _store_of.get(_game_of[p_store_id], "") == p_store_id
