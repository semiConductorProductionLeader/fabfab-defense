class_name DataFiles
extends RefCounted
## res://data/*.json 읽기. Sim 밖(Session 계층)에서만 파일을 읽는다.
## 데이터 핫 업데이트 (구현사항 329 §4-1): 지금 쓰는 폴더를 바꿀 수 있다 (서버에서 받아 저장한 데이터).
## 기본은 앱에 든 res://data/. 판 버전(logic_version)·설정 화면 데이터 번호가 지금 폴더를 따른다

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

## 지금 쓰는 폴더 (끝 /)
static var _dir := DIR
## 폴더를 바꿀 때마다 1 오른다 (MetaContext 정적 캐시가 다시 읽는다)
static var _generation := 0
## 지금 폴더·앱 데이터 해시 캐시 (-1 = 아직). 실행 중 파일은 바뀌지 않는다 — DataCache는 쓴 뒤 use_dir을 부른다
static var _hash := -1
static var _embedded_hash := -1


## 지금 쓰는 폴더를 바꾼다 (329 §4-3·§4-5). DIR이면 앱 데이터. known_hash: 방금 그 폴더를 해시했으면 그 값 (다시 셈하지 않게)
static func use_dir(dir: String, known_hash := -1) -> void:
	_dir = dir if dir.ends_with("/") else dir + "/"
	_generation += 1
	_hash = known_hash
	if _dir == DIR and _embedded_hash >= 0:
		_hash = _embedded_hash


static func active_dir() -> String:
	return _dir


static func generation() -> int:
	return _generation


static func is_embedded() -> bool:
	return _dir == DIR


## 모든 데이터 파일 → {key: 정수로 변환된 값}. DefsLoader.build()에 넘긴다.
static func load_raw() -> Dictionary:
	return load_raw_from(_dir)


static func load_raw_from(dir: String) -> Dictionary:
	var raw := {}
	for key in FILES:
		var text := FileAccess.get_file_as_string(dir + FILES[key])
		assert(text != "", "data file missing: " + FILES[key])
		raw[key] = to_ints(JSON.parse_string(text))
	return raw


## 파일 이름 → 바이트 (FILES 순서). 없는 파일은 빈 바이트
static func read_files(dir: String) -> Dictionary:
	var out := {}
	for key in FILES:
		out[FILES[key]] = FileAccess.get_file_as_bytes(dir + FILES[key])
	return out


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


## 데이터 파일 전체의 해시. 게임 로직 버전의 일부 (구현사항 04 §1). 지금 폴더
static func data_hash() -> int:
	if _hash < 0:
		_hash = data_hash_of(_dir)
	return _hash


static func data_hash_of(dir: String) -> int:
	return hash_files(read_files(dir))


## 앱에 든 데이터(res://data/) 해시
static func embedded_hash() -> int:
	if _embedded_hash < 0:
		_embedded_hash = data_hash_of(DIR)
	return _embedded_hash


## 파일 이름 → 바이트를 FILES 순서로 이어 해시 (서버 DataHash와 같은 값)
static func hash_files(files: Dictionary) -> int:
	var h := StateHasher.new()
	for key in FILES:
		h.add_bytes(files.get(FILES[key], PackedByteArray()))
	return h.value
