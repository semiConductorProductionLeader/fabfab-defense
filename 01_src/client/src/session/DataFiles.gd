class_name DataFiles
extends RefCounted
## res://data/*.json 읽기. Sim 밖(Session 계층)에서만 파일을 읽는다.

const DIR := "res://data/"
const FILES := {
	"units": "units.json",
	"recipes": "recipes.json",
	"enemies": "enemies.json",
	"waves": "waves.json",
	"rules": "rules.json",
	"map": "map_fig8.json",
	"solo_map": "map_solo.json",
	"skills": "skills.json",
	"meta": "meta.json",
}


## 모든 데이터 파일 → {key: 정수로 변환된 값}. DefsLoader.build()에 넘긴다.
static func load_raw() -> Dictionary:
	var raw := {}
	for key in FILES:
		var text := FileAccess.get_file_as_string(DIR + FILES[key])
		assert(text != "", "data file missing: " + FILES[key])
		raw[key] = to_ints(JSON.parse_string(text))
	return raw


## Godot JSON은 숫자를 모두 실수로 읽는다. 정수로 되돌린다. 소수가 있으면 멈춘다.
static func to_ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			assert(v == floorf(v), "data must be integer: %s" % v)
			return int(v)
		TYPE_ARRAY:
			var arr := []
			for x in v:
				arr.append(to_ints(x))
			return arr
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = to_ints(v[k])
			return out
	return v


## 데이터 파일 전체의 해시. 게임 로직 버전의 일부 (구현사항 04 §1).
static func data_hash() -> int:
	var h := StateHasher.new()
	for key in FILES:
		h.add_bytes(FileAccess.get_file_as_bytes(DIR + FILES[key]))
	return h.value
