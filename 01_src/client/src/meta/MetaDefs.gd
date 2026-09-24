class_name MetaDefs
extends RefCounted
## meta.json (정수로 변환된 딕셔너리)을 들고 메타 규칙이 쓰는 값을 꺼내 준다 (구현사항 13 §2).

var raw: Dictionary


func _init(p_raw: Dictionary) -> void:
	raw = p_raw


static func load_default() -> MetaDefs:
	return MetaDefs.new(DataFiles.load_raw()["meta"])


func unit_levels() -> Dictionary:
	return raw["unit_levels"]


func facility(id: String) -> Dictionary:
	for f in raw["facilities"]:
		if f["id"] == id:
			return f
	return {}


func box(id: String) -> Dictionary:
	for b in raw["boxes"]:
		if b["id"] == id:
			return b
	return {}


func product(id: String) -> Dictionary:
	for p in raw["products"]:
		if p["id"] == id:
			return p
	return {}
