class_name PatchNotes
extends RefCounted
## 패치노트 (구현사항 179 §4). data/patch_notes.json, 새것이 맨 앞. 판 데이터 해시에는 들지 않는다

const PATH := "res://data/patch_notes.json"


static func all() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (d is Dictionary) or not (d.get("notes") is Array):
		return []
	return d["notes"]


## 맨 앞(가장 새) 버전. 없으면 ""
static func latest_version() -> String:
	var n := all()
	return str(n[0]["version"]) if not n.is_empty() else ""


## 그 언어의 줄 (글자). {"os", "text"} 줄은 os가 같을 때만 (338 §5 — 기본은 지금 OS)
static func lines(note: Dictionary, locale: String, os: String = OS.get_name()) -> Array:
	var l: Dictionary = note.get("lines", {})
	for k in [locale, locale.substr(0, 2), "en", "ko"]:
		if l.get(k) is Array and not l[k].is_empty():
			var out := []
			for s: Variant in l[k]:
				if s is String:
					out.append(s)
				elif s is Dictionary and str(s.get("os", "")) == os:
					out.append(str(s.get("text", "")))
			return out
	return []
