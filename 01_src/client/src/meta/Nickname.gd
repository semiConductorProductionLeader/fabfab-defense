class_name Nickname
extends RefCounted
## 단어 조합 닉네임 (구현사항 272 §2·§4-1). 값 = {"a": 형용사, "n": 명사, "num": 번호 0~9999}, 없으면 {}.
## 단어는 data/nickname_words.json (판 데이터 해시 밖). 목록 순서는 바꾸지 않는다 — 인덱스가 저장 값이다.

const PATH := "res://data/nickname_words.json"
const NUM_MAX := 9999
const LANGS := ["ko", "en", "ja"]

static var _words: Dictionary = {}


## 단어 파일 (한 번 읽음). {"format": {...}, "adjectives": [...], "nouns": [...]}
static func words() -> Dictionary:
	if _words.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary and d.get("adjectives") is Array and d.get("nouns") is Array:
			_words = d
		else:
			push_error("nickname_words.json missing or broken")
			_words = {"format": {}, "adjectives": [], "nouns": []}
	return _words


static func adj_count() -> int:
	return (words()["adjectives"] as Array).size()


static func noun_count() -> int:
	return (words()["nouns"] as Array).size()


## 형태 검사 (서버·저장에서 온 값): 정수 a·n ≥ 0, num 0~9999. 틀리면 {}. 범위 밖 인덱스도 받는다 (§2)
static func parse(v: Variant) -> Dictionary:
	if not (v is Dictionary):
		return {}
	var out := {}
	for k: String in ["a", "n", "num"]:
		var x: Variant = v.get(k)
		if not (x is int or x is float) or float(x) != floorf(float(x)) or x < 0:
			return {}
		out[k] = int(x)
	if out["num"] > NUM_MAX:
		return {}
	return out


## 형태 + 이 기기 목록 범위
static func valid(nick: Dictionary) -> bool:
	var p := parse(nick)
	return not p.is_empty() and p["a"] < adj_count() and p["n"] < noun_count()


static func random(rng: RandomNumberGenerator) -> Dictionary:
	return {"a": rng.randi_range(0, adj_count() - 1), "n": rng.randi_range(0, noun_count() - 1),
		"num": rng.randi_range(0, NUM_MAX)}


## 형용사·명사만 새로 (번호 그대로), 지금과 같은 조합은 피한다
static func reroll(nick: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var num: int = nick.get("num", rng.randi_range(0, NUM_MAX))
	for _i in 16:
		var a := rng.randi_range(0, adj_count() - 1)
		var n := rng.randi_range(0, noun_count() - 1)
		if a != nick.get("a", -1) or n != nick.get("n", -1):
			return {"a": a, "n": n, "num": num}
	return {"a": (int(nick.get("a", 0)) + 1) % adj_count(), "n": nick.get("n", 0), "num": num}


## 화면 언어 → 단어 언어 (ko·en·ja, 그 밖은 en)
static func lang(locale: String = "") -> String:
	var l := (locale if locale != "" else TranslationServer.get_locale()).substr(0, 2)
	return l if LANGS.has(l) else "en"


## kind "a" 형용사 / "n" 명사. 모르면 ""
static func word(kind: String, i: int, lng: String = "") -> String:
	var list: Array = words()["adjectives" if kind == "a" else "nouns"]
	if i < 0 or i >= list.size():
		return ""
	var w: Dictionary = list[i]
	return str(w.get(lang(lng), w.get("en", "")))


## 이름 부분 ("반짝이는 구리"). 없으면 "", 모르는 단어면 NICK_UNKNOWN
static func name_text(nick: Dictionary, lng: String = "") -> String:
	var p := parse(nick)
	if p.is_empty():
		return ""
	var aw := word("a", p["a"], lng)
	var nw := word("n", p["n"], lng)
	if aw == "" or nw == "":
		return TranslationServer.translate("NICK_UNKNOWN")
	var fmt: String = (words().get("format", {}) as Dictionary).get(lang(lng), "{a} {n}")
	return fmt.replace("{a}", aw).replace("{n}", nw)


## "#0482". 없으면 ""
static func num_text(nick: Dictionary) -> String:
	var p := parse(nick)
	return "" if p.is_empty() else "#%04d" % p["num"]


## matched·rejoined의 names (자리 순서) → [닉네임 또는 {}, …] 두 칸. 모양이 틀리면 {}
static func parse_names(v: Variant) -> Array:
	var out := [{}, {}]
	if v is Array:
		for i in mini((v as Array).size(), 2):
			out[i] = parse(v[i])
	return out


static func full_text(nick: Dictionary, lng: String = "") -> String:
	var p := parse(nick)
	return "" if p.is_empty() else name_text(p, lng) + " " + num_text(p)
