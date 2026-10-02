class_name SoundList
extends RefCounted
## 효과음·배경음 목록 (구현사항 256 §2). assets/audio/sound_list.json 한 곳 — 만드는 도구(tools/gen_sfx.py)도 같은 파일을 읽는다.
## 보기 전용: Sim·서버가 읽는 data/에 두지 않는다. 파일 자리는 id로 정한다 (sfx/<id>.wav — 크기 맞춘 것, 256 바뀜 1 / bgm/<id>.ogg — 이음새 없이 도는 반복, 256 바뀜 4).

const LIST_PATH := "res://assets/audio/sound_list.json"
const SFX_DIR := "res://assets/audio/sfx/"
const BGM_DIR := "res://assets/audio/bgm/"
## 효과음은 도구가 크기를 맞춰 wav로 쓴다 (256 바뀜 1), 배경음은 Suno 원본을 tools/make_bgm.sh가 반복 ogg로 (바뀜 4)
const SFX_EXT := ".wav"
const BGM_EXT := ".ogg"
## 줄에 없는 키의 기본
const SFX_DEFAULT := {"sec": 0.5, "db": -12.0, "voices": 1, "gap": 0.05, "pitch": 0.0, "prio": 1}
const BGM_DEFAULT := {"sec": 60.0, "db": -10.0, "loop": true}

static var _data := {}
## 유닛 id → 탄 무리, 효과 번호 → 스킬 무리 (읽을 때 만든다)
static var _shot_of := {}
static var _skill_of := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var txt := FileAccess.get_file_as_string(LIST_PATH)
		var d: Variant = JSON.parse_string(txt) if txt != "" else null
		_data = d if d is Dictionary else {"sfx": {}, "bgm": {}}
		for fam: String in _data.get("shot_families", {}):
			for u: String in _data["shot_families"][fam]:
				_shot_of[u] = StringName(fam)
		for fam: String in _data.get("skill_families", {}):
			for name: String in _data["skill_families"][fam]:
				var e: int = SimConst.Effect.get(name, -1)
				if e >= 0:
					_skill_of[e] = StringName(fam)
	return _data


static func has_sfx(id: StringName) -> bool:
	return (data().get("sfx", {}) as Dictionary).has(String(id))


static func sfx_ids() -> Array:
	return (data().get("sfx", {}) as Dictionary).keys()


static func bgm_ids() -> Array:
	return (data().get("bgm", {}) as Dictionary).keys()


## 기본값을 채운 효과음 줄 (없으면 빈 사전)
static func sfx(id: StringName) -> Dictionary:
	var row: Variant = (data().get("sfx", {}) as Dictionary).get(String(id))
	if not row is Dictionary:
		return {}
	var r := SFX_DEFAULT.duplicate()
	r.merge(row, true)
	return r


static func bgm(id: StringName) -> Dictionary:
	var row: Variant = (data().get("bgm", {}) as Dictionary).get(String(id))
	if not row is Dictionary:
		return {}
	var r := BGM_DEFAULT.duplicate()
	r.merge(row, true)
	return r


static func sfx_path(id: StringName) -> String:
	return SFX_DIR + String(id) + SFX_EXT


static func bgm_path(id: StringName) -> String:
	return BGM_DIR + String(id) + BGM_EXT


## 자리의 곡 파일들 (256 바뀜 4). 줄에 "tracks"가 있으면 그 이름들(번갈아 튼다), 없으면 자리 이름 하나
static func bgm_paths(id: StringName) -> Array[String]:
	var out: Array[String] = []
	var tracks: Variant = bgm(id).get("tracks")
	if tracks is Array and not (tracks as Array).is_empty():
		for name: Variant in tracks:
			out.append(BGM_DIR + String(name) + BGM_EXT)
	else:
		out.append(bgm_path(id))
	return out


## 유닛 종류 → 탄 소리 무리 (256 §2-2). 모르는 유닛은 shot_default
static func shot_for(unit_def_id: String) -> StringName:
	data()
	return _shot_of.get(unit_def_id, StringName(_data.get("shot_default", "shot_pop")))


## 스킬 효과(SimConst.Effect) → 스킬 소리 무리 (256 §2-3). 모르는 효과는 skill_default
static func skill_for(effect: int) -> StringName:
	data()
	return _skill_of.get(effect, StringName(_data.get("skill_default", "skill_strike")))
