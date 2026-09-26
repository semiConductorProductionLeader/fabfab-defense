class_name Mailbox
extends RefCounted
## 메시지 함 받기 규칙 (구현사항 179 §2). 서버 Mailbox.java와 같은 규칙.
## 우편: {id, title: {ko,en,ja}, body, items: [항목], at, expires (0 = 기한 없음)}

const MAX := 100
const GAME_MAIL_PATH := "res://data/mail.json"


## 게임 안 우편 (data/mail.json). 판 데이터 해시에는 들지 않는다 (179 §1)
static func game_mails() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(GAME_MAIL_PATH))
	if not (d is Dictionary) or not (d.get("mails") is Array):
		return []
	return DataFiles.to_ints(d["mails"])


## 기기 언어의 글. 없으면 en, 그다음 ko ("en_US" 같은 지역 붙은 이름도 앞 두 글자로)
static func text_of(t: Variant, locale: String) -> String:
	if not (t is Dictionary):
		return str(t) if t != null else ""
	for k in [locale, locale.substr(0, 2), "en", "ko"]:
		if str(t.get(k, "")) != "":
			return str(t[k])
	return ""


static func is_live(m: Dictionary, now: int) -> bool:
	var e := int(m.get("expires", 0))
	return e == 0 or e > now


## 받지 않았고 기한이 남은 우편, 새것부터 최대 MAX
static func visible(p: Profile, mails: Array, now: int) -> Array:
	var out := mails.filter(func(m: Dictionary) -> bool: return is_live(m, now) and not p.mail_claimed.has(m["id"]))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["at"] > b["at"] or (a["at"] == b["at"] and str(a["id"]) < str(b["id"])))
	return out.slice(0, MAX)


## id 하나 또는 "*"(모두). {ok, items}. 실패면 아무것도 안 바뀐다
static func claim(p: Profile, meta: MetaDefs, defs: Defs, mails: Array, id: String, now: int, rng: RandomNumberGenerator) -> Dictionary:
	var shown := visible(p, mails, now)
	var pick := shown if id == "*" else shown.filter(func(m: Dictionary) -> bool: return m["id"] == id)
	if pick.is_empty():
		return {"ok": false, "items": []}
	var live_ids := mails.filter(func(m: Dictionary) -> bool: return is_live(m, now)).map(func(m: Dictionary) -> String: return str(m["id"]))
	p.mail_claimed = p.mail_claimed.filter(func(x: String) -> bool: return live_ids.has(x))
	var items := []
	for m in pick:
		for it in m.get("items", []):
			items.append_array(BoxOpener.grant_item(p, meta, defs, it, rng))
		p.mail_claimed.append(str(m["id"]))
	return {"ok": true, "items": items}
