class_name DataBundle
extends RefCounted
## 데이터 핫 업데이트 묶음 (구현사항 329 §2·§4-2): 서버 data_get의 {v, z}를 풀고, 받은 데이터를 앱 데이터에 대고 검사한다.
## z = base64(gzip(JSON {파일 이름: 글})) — DataFiles.FILES 9파일. 쓰기 전에 decode와 check를 둘 다 지나야 한다.
## 파일 묶음은 늘 파일 이름 → 바이트 (DataFiles.read_files와 같은 모양)

## 풀었을 때 최대 크기 (지금 약 112KB)
const MAX_INFLATED := 4 * 1024 * 1024
## 종류 값 (329 §4-2의 4): 파일 → 키. 그 키의 값은 앱 데이터의 같은 파일에서 그 키에 나온 값 중 하나
const ENUM_KEYS := {
	"units": ["attack_type"],
	"skills": ["trigger", "effect"],
	"enemies": ["type"],
	"meta": ["kind", "cost_kind", "effect"],
}
## 이 아래 글은 모두 앱 데이터의 같은 곳에 나온 글 중 하나 (강화 종류 이름 — UnitLevelDef.KINDS)
const ENUM_TREES := [["meta", "unit_levels"]]
## 앱 데이터와 id 묶음이 같아야 하는 목록 (그림·스토어): [파일, 키 길]
const SAME_IDS := [["units", []], ["enemies", []], ["meta", ["boxes"]], ["meta", ["products"]], ["meta", ["facilities"]]]
const MAPS := ["map", "solo_map"]
## id마다 앱 데이터와 같아야 하는 값 (그림 경로에 든다 — ViewData.GRADE_DIRS): [파일, 키]
const SAME_FIELDS := [["units", "grade"]]


## 시험·도구: 파일 이름 → 바이트 → z
static func encode(files: Dictionary) -> String:
	var d := {}
	for key in DataFiles.FILES:
		var name: String = DataFiles.FILES[key]
		d[name] = (files.get(name, PackedByteArray()) as PackedByteArray).get_string_from_utf8()
	var raw := JSON.stringify(d).to_utf8_buffer()
	return Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))


## {v, z} → {"files": 파일 이름 → 바이트} 또는 {"error": 까닭}. 다시 계산한 판 버전이 v와 같아야 한다
static func decode(v: String, z: String) -> Dictionary:
	if not v.begins_with(ServerProtocol.version_prefix()):
		return {"error": "prefix"}
	if z.is_empty():
		return {"error": "empty"}
	var gz := Marshalls.base64_to_raw(z)
	if gz.is_empty():
		return {"error": "base64"}
	if gz.size() < 18 or gz[0] != 0x1f or gz[1] != 0x8b:
		return {"error": "gzip"}  # gzip 머리가 아니면 풀지 않는다 (엔진 오류 로그 없이)
	var raw := gz.decompress_dynamic(MAX_INFLATED, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return {"error": "gzip"}
	var json := JSON.new()
	if json.parse(raw.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {"error": "json"}
	var d: Dictionary = json.data
	var files := {}
	for key in DataFiles.FILES:
		var name: String = DataFiles.FILES[key]
		if not d.get(name) is String:
			return {"error": "missing " + name}
		files[name] = (d[name] as String).to_utf8_buffer()
	if ServerProtocol.version_of(DataFiles.hash_files(files)) != v:
		return {"error": "hash"}
	return {"files": files}


## 받은 데이터(files)를 앱 데이터(base)에 대고 본다 (329 §4-2의 1~6). "" = 통과, 아니면 까닭
static func check(files: Dictionary, base: Dictionary) -> String:
	var got := {}
	var app := {}
	for key in DataFiles.FILES:
		var name: String = DataFiles.FILES[key]
		var v: Variant = _parse(files.get(name, PackedByteArray()))
		if v == null:
			return name + ": not JSON"
		var bad := _non_integer(v, name)
		if bad != "":
			return bad + ": not an integer"
		got[key] = v
		app[key] = _parse(base[name])
	for key in MAPS:
		if files[DataFiles.FILES[key]] != base[DataFiles.FILES[key]]:
			return DataFiles.FILES[key] + ": map changed"
	for key in DataFiles.FILES:
		var shape := {}
		_learn(app[key], "", shape)
		var err := _fits(got[key], "", shape)
		if err != "":
			return DataFiles.FILES[key] + ": " + err
	for pair: Array in SAME_IDS:
		var a := _ids(_at(app[pair[0]], pair[1]))
		var b := _ids(_at(got[pair[0]], pair[1]))
		if a != b:
			return "%s %s: ids differ" % [DataFiles.FILES[pair[0]], "/".join(pair[1])]
	for pair: Array in SAME_FIELDS:
		var before := _by_id(app[pair[0]])
		var after := _by_id(got[pair[0]])
		for id in after:
			if (after[id] as Dictionary).get(pair[1]) != (before.get(id, {}) as Dictionary).get(pair[1]):
				return "%s %s: %s changed" % [DataFiles.FILES[pair[0]], id, pair[1]]
	var err := _enums(got, app)
	if err != "":
		return err
	err = _refs(got, app)
	if err != "":
		return err
	var raw := {}
	for key in got:
		raw[key] = DataFiles.to_ints(got[key])
	var defs := DefsLoader.build(raw)
	if defs == null or defs.units.size() != (raw["units"] as Array).size():
		return "defs"
	MetaDefs.new(raw["meta"])
	ViewData.new(raw)
	return ""


static func _parse(bytes: PackedByteArray) -> Variant:
	var json := JSON.new()
	if bytes.is_empty() or json.parse(bytes.get_string_from_utf8()) != OK:
		return null
	return json.data


## 소수(또는 너무 큰 수)가 있으면 그 길, 없으면 ""
static func _non_integer(v: Variant, path: String) -> String:
	match typeof(v):
		TYPE_FLOAT:
			return path if v != floorf(v) or absf(v) > 9.0e15 else ""
		TYPE_ARRAY:
			for i in (v as Array).size():
				var e := _non_integer(v[i], "%s/%d" % [path, i])
				if e != "":
					return e
		TYPE_DICTIONARY:
			for k in v:
				var e := _non_integer(v[k], "%s/%s" % [path, k])
				if e != "":
					return e
	return ""


static func _kind(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "bool"
		TYPE_INT, TYPE_FLOAT:
			return "number"
		TYPE_STRING:
			return "string"
		TYPE_ARRAY:
			return "array"
		TYPE_DICTIONARY:
			return "dict"
	return "other"


## 키가 모두 숫자인 객체 (패스 단계 표 같은 것 — 빈 객체 포함)
static func _numeric_keys(d: Dictionary) -> bool:
	for k in d:
		if not (k is String and (k as String).is_valid_int()):
			return false
	return true


## 앱 데이터의 길마다 {types: 값 종류, keys: 그 길 객체가 모두 가진 키 (null = 객체 없음), map: 숫자 키 표가 있었나}
static func _learn(v: Variant, path: String, shape: Dictionary) -> void:
	if not shape.has(path):
		shape[path] = {"types": {}, "keys": null, "map": false}
	var s: Dictionary = shape[path]
	var t := _kind(v)
	s["types"][t] = true
	match t:
		"dict":
			if _numeric_keys(v):
				s["map"] = true
				for k in v:
					_learn(v[k], path + "/{}", shape)
				return
			var ks := {}
			for k in v:
				ks[k] = true
			if s["keys"] == null:
				s["keys"] = ks
			else:
				for k in (s["keys"] as Dictionary).keys():
					if not ks.has(k):
						(s["keys"] as Dictionary).erase(k)
			for k in v:
				_learn(v[k], path + "/" + k, shape)
		"array":
			for x in v:
				_learn(x, path + "/[]", shape)


## 받은 값이 앱 데이터 모양에 맞나. 앱 데이터에 없는 길(새 키)은 받아들인다. "" = 맞음
static func _fits(v: Variant, path: String, shape: Dictionary) -> String:
	if not shape.has(path):
		return ""
	var s: Dictionary = shape[path]
	var t := _kind(v)
	if not (s["types"] as Dictionary).has(t):
		return "%s: %s (want %s)" % [path if path != "" else "/", t, ",".join((s["types"] as Dictionary).keys())]
	match t:
		"dict":
			if s["keys"] != null:
				for k in s["keys"]:
					if not (v as Dictionary).has(k):
						return "%s: missing %s" % [path if path != "" else "/", k]
			for k in v:
				var child: String = path + "/{}" if s["map"] and (k as String).is_valid_int() else path + "/" + k
				var e := _fits(v[k], child, shape)
				if e != "":
					return e
		"array":
			for x in v:
				var e := _fits(x, path + "/[]", shape)
				if e != "":
					return e
	return ""


## 키 길을 따라 내려간 값 (없으면 null)
static func _at(v: Variant, keys: Array) -> Variant:
	for k in keys:
		if not v is Dictionary:
			return null
		v = (v as Dictionary).get(k)
	return v


## 객체 목록의 id 묶음 {id: true}
static func _ids(list: Variant) -> Dictionary:
	var out := {}
	if list is Array:
		for d in list:
			if d is Dictionary and d.has("id"):
				out[str(d["id"])] = true
	return out


## 객체 목록 → {id: 객체}
static func _by_id(list: Variant) -> Dictionary:
	var out := {}
	if list is Array:
		for d in list:
			if d is Dictionary and d.has("id"):
				out[str(d["id"])] = d
	return out


## 어디에 있든 그 키의 값을 모은다 {값: true}
static func _collect(v: Variant, key: String, out: Dictionary) -> void:
	if v is Dictionary:
		for k in v:
			if k == key and not (v[k] is Dictionary or v[k] is Array):
				out[v[k]] = true
			_collect(v[k], key, out)
	elif v is Array:
		for x in v:
			_collect(x, key, out)


## 그 아래 모든 글 {글: true}
static func _strings(v: Variant, out: Dictionary) -> void:
	if v is String:
		out[v] = true
	elif v is Dictionary:
		for k in v:
			_strings(v[k], out)
	elif v is Array:
		for x in v:
			_strings(x, out)


## 329 §4-2의 4: 종류 값·강화 종류 이름·meta 보상 항목 id
static func _enums(got: Dictionary, app: Dictionary) -> String:
	for file in ENUM_KEYS:
		for key in ENUM_KEYS[file]:
			var known := {}
			_collect(app[file], key, known)
			var seen := {}
			_collect(got[file], key, seen)
			for x in seen:
				if not known.has(x):
					return "%s %s: unknown value %s" % [DataFiles.FILES[file], key, x]
	for tree: Array in ENUM_TREES:
		var known := {}
		_strings(_at(app[tree[0]], tree.slice(1)), known)
		var seen := {}
		_strings(_at(got[tree[0]], tree.slice(1)), seen)
		for x in seen:
			if not known.has(x):
				return "%s %s: unknown value %s" % [DataFiles.FILES[tree[0]], "/".join(tree.slice(1)), x]
	var ids := {}
	_collect(app["meta"], "id", ids)
	ids.merge(_ids(app["units"]))
	var used := {}
	_collect(got["meta"], "id", used)
	for x in used:
		if not ids.has(x):
			return "meta.json id: unknown %s" % x
	return ""


## 329 §4-2의 5: 스킬·유닛·적 참조
static func _refs(got: Dictionary, _app: Dictionary) -> String:
	var skills := _ids(got["skills"])
	var units := _ids(got["units"])
	var enemies := _ids(got["enemies"])
	for u in got["units"]:
		for sid in u["skill_ids"]:
			if not skills.has(sid):
				return "units.json %s: no skill %s" % [u["id"], sid]
		for e in u.get("unlocks", []):
			if not (e is Array and (e as Array).size() >= 2 and skills.has(e[1])):
				return "units.json %s: bad unlock %s" % [u["id"], e]
	for r in got["recipes"]:
		for id in r["ingredients"] + [r["result"]]:
			if not units.has(id):
				return "recipes.json: no unit %s" % id
	for w in got["waves"]:
		for e in w["entries"]:
			if not enemies.has(e["enemy"]):
				return "waves.json %s: no enemy %s" % [w["wave"], e["enemy"]]
	for e in got["enemies"]:
		var g: Variant = e["gimmick"]
		if g is Dictionary and g.has("child") and not enemies.has(g["child"]):
			return "enemies.json %s: no child %s" % [e["id"], g["child"]]
	return ""
