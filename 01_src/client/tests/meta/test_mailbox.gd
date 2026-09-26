extends GutTest
## 구현사항 179 §1·§2: 우편 받기 규칙, 게임 안 우편·패치노트 파일

const NOW := 1788220800

var meta: MetaDefs
var defs: Defs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 3
	return r


func _mail(id: String, at: int, expires: int, items: Array = []) -> Dictionary:
	return {"id": id, "title": {"ko": "제목 " + id, "en": "Title " + id}, "body": {"ko": "본문"}, "items": items, "at": at, "expires": expires}


func test_visible_hides_claimed_and_expired_newest_first() -> void:
	var mails := [_mail("a", 100, 0), _mail("b", 300, NOW + 10), _mail("c", 200, NOW), _mail("d", 300, 0)]
	p.mail_claimed = ["d"]
	var ids := Mailbox.visible(p, mails, NOW).map(func(m: Dictionary) -> String: return m["id"])
	assert_eq(ids, ["b", "a"], "받음(d)·기한 끝(c = now) 빼고 새것부터")


func test_visible_capped_at_100() -> void:
	var mails := []
	for i in 130:
		mails.append(_mail("m%d" % i, i, 0))
	assert_eq(Mailbox.visible(p, mails, NOW).size(), Mailbox.MAX)


func test_claim_grants_and_records() -> void:
	var mails := [_mail("g", 1, 0, [{"kind": "gold", "min": 500, "max": 500}, {"kind": "diamonds", "min": 20, "max": 20}])]
	var g := p.gold
	var r := Mailbox.claim(p, meta, defs, mails, "g", NOW, _rng())
	assert_true(r["ok"])
	assert_eq(r["items"], [{"kind": "gold", "amount": 500}, {"kind": "diamonds", "amount": 20}])
	assert_eq(p.gold, g + 500)
	assert_eq(p.mail_claimed, ["g"])
	assert_eq(Mailbox.visible(p, mails, NOW), [])
	var d := p.to_dict()
	assert_false(Mailbox.claim(p, meta, defs, mails, "g", NOW, _rng())["ok"], "두 번 못 받음")
	assert_eq(p.to_dict(), d, "실패는 아무것도 안 바뀜")


func test_claim_text_only_mail_succeeds_with_no_items() -> void:
	var r := Mailbox.claim(p, meta, defs, [_mail("t", 1, 0)], "t", NOW, _rng())
	assert_true(r["ok"])
	assert_eq(r["items"], [])
	assert_eq(p.mail_claimed, ["t"])


func test_claim_unknown_or_expired_fails() -> void:
	var mails := [_mail("x", 1, NOW - 1, [{"kind": "gold", "min": 1, "max": 1}])]
	assert_false(Mailbox.claim(p, meta, defs, mails, "x", NOW, _rng())["ok"], "기한 끝")
	assert_false(Mailbox.claim(p, meta, defs, mails, "nope", NOW, _rng())["ok"], "없는 우편")
	assert_eq(p.mail_claimed, [])


func test_claim_all() -> void:
	var mails := [_mail("a", 1, 0, [{"kind": "gold", "min": 10, "max": 10}]), _mail("b", 2, 0, [{"kind": "gold", "min": 5, "max": 5}]), _mail("t", 3, 0)]
	var g := p.gold
	var r := Mailbox.claim(p, meta, defs, mails, "*", NOW, _rng())
	assert_true(r["ok"])
	assert_eq(p.gold, g + 15)
	assert_eq(r["items"].size(), 2)
	assert_eq(p.mail_claimed.size(), 3)
	assert_false(Mailbox.claim(p, meta, defs, mails, "*", NOW, _rng())["ok"], "받을 것이 없으면 실패")


func test_claim_prunes_ids_no_longer_listed() -> void:
	p.mail_claimed = ["gone", "a"]
	Mailbox.claim(p, meta, defs, [_mail("a", 1, 0), _mail("b", 2, 0)], "b", NOW, _rng())
	assert_eq(p.mail_claimed, ["a", "b"], "지금 목록에 없는 id는 빠진다")


func test_text_of_falls_back() -> void:
	var t := {"ko": "안녕", "en": "Hi"}
	assert_eq(Mailbox.text_of(t, "ja"), "Hi")
	assert_eq(Mailbox.text_of(t, "ko"), "안녕")
	assert_eq(Mailbox.text_of({"ko": "안녕"}, "en"), "안녕")
	assert_eq(Mailbox.text_of(t, "en_US"), "Hi", "지역 붙은 언어")


func test_profile_round_trip() -> void:
	p.mail_claimed = ["welcome", "m3"]
	var q := Profile.from_dict(p.to_dict(), meta)
	assert_eq(q.mail_claimed, ["welcome", "m3"])
	assert_eq(Profile.from_dict({"mail_claimed": ["a", 3, null]}, meta).mail_claimed, ["a"], "글자만")


## 179 §1: 게임 안 우편 — 환영 우편 (골드 1000, 기한 없음), 3개 언어
func test_game_mail_file() -> void:
	var mails := Mailbox.game_mails()
	assert_gt(mails.size(), 0)
	var ids := {}
	for m in mails:
		assert_false(ids.has(m["id"]), "id 겹침 없음")
		ids[m["id"]] = true
		for k in ["title", "body"]:
			for loc in ["ko", "en", "ja"]:
				assert_ne(str(m[k].get(loc, "")), "", "%s %s %s" % [m["id"], k, loc])
		assert_true(m["at"] is int and m["expires"] is int)
	var w: Dictionary = mails.filter(func(m: Dictionary) -> bool: return m["id"] == "welcome")[0]
	assert_eq(w["items"], [{"kind": "gold", "min": 1000, "max": 1000}])
	assert_eq(w["expires"], 0)


## 179 §4: 패치노트 파일 — 새것이 맨 앞, 3개 언어 줄 수 같음
func test_patch_notes_file() -> void:
	var notes := PatchNotes.all()
	assert_gt(notes.size(), 0)
	assert_eq(PatchNotes.latest_version(), notes[0]["version"])
	for n in notes:
		assert_ne(str(n["version"]), "")
		assert_ne(str(n["date"]), "")
		var k: int = n["lines"]["ko"].size()
		assert_gt(k, 0)
		for loc in ["en", "ja"]:
			assert_eq(n["lines"][loc].size(), k, "%s %s" % [n["version"], loc])


## 우편·패치노트는 판 데이터 해시에 들지 않는다 (179 §1)
func test_not_in_data_hash_files() -> void:
	assert_false(DataFiles.FILES.values().has("mail.json"))
	assert_false(DataFiles.FILES.values().has("patch_notes.json"))
