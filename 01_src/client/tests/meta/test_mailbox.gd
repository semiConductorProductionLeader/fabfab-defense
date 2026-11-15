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


## 179 §1 바뀜 (2026-10-09): 게임 안 우편 파일은 없다 — 우편은 서버(운영자 우편)에서만
func test_no_game_mail_file() -> void:
	assert_false(FileAccess.file_exists("res://data/mail.json"))
	assert_false("game_mails" in Mailbox, "게임 안 우편 읽기는 없다")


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


## 338 §5: {"os", "text"} 줄은 그 OS에서만, 글자 줄은 모든 OS
func test_patch_note_os_lines() -> void:
	var note := {"lines": {"ko": ["모두", {"os": "Android", "text": "안드로이드만"}], "en": ["All", {"os": "Android", "text": "Android only"}]}}
	assert_eq(PatchNotes.lines(note, "ko", "Android"), ["모두", "안드로이드만"])
	assert_eq(PatchNotes.lines(note, "ko", "iOS"), ["모두"])
	assert_eq(PatchNotes.lines(note, "en_US", "iOS"), ["All"])
	# 실제 1.0.7: 애널리틱스 줄은 안드로이드만
	var n107: Dictionary = PatchNotes.all().filter(func(n: Dictionary) -> bool: return n["version"] == "1.0.7")[0]
	assert_eq(PatchNotes.lines(n107, "ko", "Android").size(), PatchNotes.lines(n107, "ko", "iOS").size() + 1)
	for s: String in PatchNotes.lines(n107, "ja", "iOS"):
		assert_false("Google" in s, "iOS에 애널리틱스 줄 없음")
	# 341 §8: 1.0.8에서 iOS에도 — 같은 줄이 iOS만 (안드로이드는 1.0.7에서 봤다)
	var n108: Dictionary = PatchNotes.all().filter(func(n: Dictionary) -> bool: return n["version"] == "1.0.8")[0]
	for loc in ["ko", "en", "ja"]:
		var ios: Array = PatchNotes.lines(n108, loc, "iOS")
		assert_eq(ios.size(), PatchNotes.lines(n108, loc, "Android").size() + 1, loc)
		assert_true(PatchNotes.lines(n107, loc, "Android").has(ios[ios.size() - 2]), "%s: 1.0.7 안드로이드 줄과 같은 글" % loc)
		assert_eq(ios[ios.size() - 1], PatchNotes.lines(n108, loc, "Android")[-1], "%s: 자잘한 개선 줄이 끝" % loc)


## 패치노트는 판 데이터 해시에 들지 않는다 (179 §1)
func test_not_in_data_hash_files() -> void:
	assert_false(DataFiles.FILES.values().has("patch_notes.json"))
