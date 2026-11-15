extends GutTest
## 구현사항 13 §4: 프로필과 저장

const PATH := "user://test_profile.json"

var meta: MetaDefs


func before_all() -> void:
	meta = MetaDefs.load_default()


func after_each() -> void:
	for p in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func test_new_profile_has_start_currencies() -> void:
	var p := Profile.new_from(meta)
	assert_eq([p.gold, p.diamonds, p.cores], [500, 100, 0])
	assert_eq(p.facility_shards, {})
	assert_eq(p.unit_level("silicon"), 1)
	assert_eq(p.facility_level("cleanroom_filter"), 0)
	assert_eq(p.card_count("silicon"), 0)
	assert_false(p.ad_free)


func test_dict_roundtrip() -> void:
	var p := Profile.new_from(meta)
	p.gold = 1234
	p.cards["silicon"] = 7
	p.unit_levels["cpu"] = 4
	p.facility_levels["cleanroom_filter"] = 3
	p.facility_shards["gold_wire"] = 8
	p.pass_state = {"season": 2, "xp": 350, "premium": true, "claimed_free": [1, 2], "claimed_premium": [1], "bonus_claimed": 0}
	p.ads = {"day": "2026-09-24", "counts": {"gold": 2}}
	p.ad_free = true
	p.starter_pack_bought = true
	p.daily = {"day": "2026-09-25", "bought": [0, 3], "refresh": 2}
	p.settings["locale"] = "en"
	p.emotes = ["cheer"]
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.to_dict(), p.to_dict())
	assert_typeof(q.gold, TYPE_INT)
	assert_typeof(q.cards["silicon"], TYPE_INT)
	assert_typeof(q.pass_state["claimed_free"][0], TYPE_INT)


## 29 §5 프로필 버전
func test_rev_roundtrip_and_old_save_is_zero() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.rev, 0)
	p.rev = 12
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.rev, 12)
	assert_typeof(q.rev, TYPE_INT)
	assert_eq(Profile.from_dict({"version": 1, "gold": 3}, meta).rev, 0)


func test_copy_from_copies_every_field() -> void:
	var p := Profile.new_from(meta)
	p.rev = 5
	p.gold = 1
	p.diamonds = 2
	p.cores = 3
	p.facility_shards["probe_card"] = 4
	p.cards["silicon"] = 7
	p.unit_levels["cpu"] = 4
	p.facility_levels["cleanroom_filter"] = 3
	p.pass_state = {"season": 2, "xp": 350, "premium": true, "claimed_free": [1, 2], "claimed_premium": [1]}
	p.ads = {"day": "2026-09-24", "counts": {"gold": 2}}
	p.ad_free = true
	p.starter_pack_bought = true
	p.daily = {"day": "2026-09-25", "bought": [2], "refresh": 1}
	p.difficulty = 1
	p.settings["locale"] = "ja"
	p.settings["guide_done"] = true
	p.settings["guide_steps"] = ["slot", "place"]
	var q := Profile.new_from(meta)
	q.copy_from(p)
	assert_eq(q.to_dict(), p.to_dict())
	p.cards["silicon"] = 99
	p.pass_state["claimed_free"].append(3)
	assert_eq(q.cards["silicon"], 7, "깊은 복사")
	assert_eq(q.pass_state["claimed_free"], [1, 2])


func test_from_old_dict_fills_defaults() -> void:
	var q := Profile.from_dict({"version": 1, "gold": 50}, meta)
	assert_eq(q.gold, 50)
	assert_eq(q.diamonds, 0, "없는 재화는 0 (새 프로필 재화는 새로 만들 때만)")
	assert_eq(q.unit_level("cpu"), 1)
	assert_eq(q.pass_state["xp"], 0)
	assert_eq(q.settings["sfx_volume"], AudioSettings.DEFAULT_VOLUME, "15 §5 바뀜 1: 소리 크기 기본")
	assert_eq(q.settings["bgm_volume"], AudioSettings.DEFAULT_VOLUME)
	assert_false(q.settings.has("sound"), "옛 켜기/끄기 키는 없다")
	assert_eq(q.daily, {"day": "", "bought": [], "refresh": 0}, "85 §3: 일일 상점 기록 없음")
	assert_eq(q.settings["guide_done"], false, "89 §3: 안내 안 봄")
	assert_eq(q.settings["guide_steps"], [])
	var r := Profile.from_dict({"gold": "x", "cards": 3}, meta)
	assert_eq(r.gold, 0, "타입이 틀리면 기본값")
	assert_eq(r.cards, {})


func test_file_save_load() -> void:
	var store := LocalMetaStore.new(PATH)
	var p := store.load_profile(meta)
	assert_eq(p.gold, 500, "파일이 없으면 새 프로필")
	p.gold = 777
	assert_true(store.save_profile(p))
	assert_eq(LocalMetaStore.new(PATH).load_profile(meta).gold, 777)


func test_corrupt_file_gives_new_profile() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	assert_eq(LocalMetaStore.new(PATH).load_profile(meta).gold, 500)
	assert_eq(FileAccess.get_file_as_string(PATH + ".corrupt"), "{not json", "깨진 파일은 옆에 옮겨 둔다")


func test_save_is_atomic_temp_then_rename() -> void:
	var store := LocalMetaStore.new(PATH)
	var p := Profile.new_from(meta)
	store.save_profile(p)
	assert_false(FileAccess.file_exists(PATH + ".tmp"), "임시 파일은 이름이 바뀌어 사라진다")
	assert_true(FileAccess.file_exists(PATH))


## 89 §3: 안내 기록 왕복, 틀린 값은 기본값
func test_guide_settings_round_trip() -> void:
	var p := Profile.new_from(meta)
	p.settings["guide_done"] = true
	p.settings["guide_steps"] = ["slot", "combine"]
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.settings["guide_done"], true)
	assert_eq(q.settings["guide_steps"], ["slot", "combine"])
	var r := Profile.from_dict({"settings": {"guide_done": "yes", "guide_steps": [1, "place", null]}}, meta)
	assert_eq(r.settings["guide_done"], false)
	assert_eq(r.settings["guide_steps"], ["place"], "글자만")


## 333 §2: 혼자 하기 도우미 끝 표시 왕복, 옛 저장·틀린 값은 안 끝남
func test_coach_done_round_trip() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.settings["coach_done"], false)
	p.settings["coach_done"] = true
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.settings["coach_done"], true)
	assert_eq(Profile.from_dict({"settings": {}}, meta).settings["coach_done"], false, "옛 저장")
	assert_eq(Profile.from_dict({"settings": {"coach_done": "yes"}}, meta).settings["coach_done"], false)


## 274 §1: 처음 이름 정하기 창을 본 표시 왕복, 옛 저장·틀린 값은 안 봄
func test_nick_intro_done_round_trip() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.settings["nick_intro_done"], false)
	p.settings["nick_intro_done"] = true
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.settings["nick_intro_done"], true)
	assert_eq(Profile.from_dict({"settings": {"locale": "ko"}}, meta).settings["nick_intro_done"], false, "옛 저장")
	assert_eq(Profile.from_dict({"settings": {"nick_intro_done": "yes"}}, meta).settings["nick_intro_done"], false)


## 278 §1: 이름 창을 본 계정 값 왕복, 옛 저장·틀린 값은 안 봄, copy_from
## 340 §1: 오늘의 도전 무료 판 날 번호 (서버 값). 없으면 −1
func test_daily_free_day_round_trip() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.daily_free_day, -1)
	p.daily_free_day = 20406
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.daily_free_day, 20406)
	assert_eq(Profile.from_dict({"gold": 1}, meta).daily_free_day, -1, "옛 저장")
	assert_eq(Profile.from_dict({"daily_free_day": "x"}, meta).daily_free_day, -1)


func test_nick_intro_seen_round_trip() -> void:
	var p := Profile.new_from(meta)
	assert_false(p.nick_intro_seen)
	p.nick_intro_seen = true
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_true(q.nick_intro_seen)
	assert_false(Profile.from_dict({"gold": 1}, meta).nick_intro_seen, "옛 저장")
	assert_false(Profile.from_dict({"nick_intro_seen": "yes"}, meta).nick_intro_seen)
	var r := Profile.new_from(meta)
	r.copy_from(q)
	assert_true(r.nick_intro_seen)


## 113 §2: 첫 버전은 보통만 — 옛 저장의 어려움(1)은 보통으로 읽는다
func test_old_hard_difficulty_loads_as_normal() -> void:
	var d := Profile.new_from(meta).to_dict()
	d["difficulty"] = 1
	assert_eq(Profile.from_dict(d, meta).difficulty, 0)
	assert_eq(Profile.MAX_DIFFICULTY, 0)


## 149 §2: 옛 공용 부품은 클린룸 필터 조각으로 (그때 유물은 그것 하나뿐)
func test_old_parts_become_cleanroom_shards() -> void:
	var q := Profile.from_dict({"version": 1, "parts": 12, "facility_shards": {"cleanroom_filter": 3, "gold_wire": 2}}, meta)
	assert_eq(q.facility_shards, {"cleanroom_filter": 15, "gold_wire": 2})
	assert_false(q.to_dict().has("parts"))
	assert_eq(Profile.from_dict({"version": 1, "parts": 0}, meta).facility_shards, {})


## 185 §3-3: 가진 전용 이모트 — 저장·읽기, 문자열만, 없으면 빈 배열
func test_emotes_saved() -> void:
	assert_eq(Profile.new_from(meta).emotes, [])
	assert_eq(Profile.from_dict({"version": 1}, meta).emotes, [])
	var q := Profile.from_dict({"version": 1, "emotes": ["crown", 3, null, "cheer"]}, meta)
	assert_eq(q.emotes, ["crown", "cheer"])
	assert_eq(Profile.from_dict({"version": 1, "emotes": "crown"}, meta).emotes, [])
	assert_eq(q.to_dict()["emotes"], ["crown", "cheer"])



## 189 §2-1: 하루 첫 판 보너스 날 저장
func test_first_match_day_saved() -> void:
	var p := Profile.new()
	assert_eq(p.first_match_day, "")
	p.first_match_day = "2026-09-27"
	assert_eq(Profile.from_dict(p.to_dict(), meta).first_match_day, "2026-09-27")
	assert_eq(Profile.from_dict({"first_match_day": 5}, meta).first_match_day, "", "문자열만")


func test_first_win_day_saved() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.first_win_day, "")
	p.first_win_day = "2026-09-27"
	assert_eq(Profile.from_dict(p.to_dict(), meta).first_win_day, "2026-09-27")
	assert_eq(Profile.from_dict({"first_win_day": 5}, meta).first_win_day, "", "문자열만")


func test_attendance_saved() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.attendance_day, "")
	assert_eq(p.attendance_count, 0)
	p.attendance_day = "2026-09-27"
	p.attendance_count = 9
	var q := Profile.from_dict(p.to_dict(), meta)
	assert_eq(q.attendance_day, "2026-09-27")
	assert_eq(q.attendance_count, 9)
	var bad := Profile.from_dict({"attendance_day": 5, "attendance_count": "x"}, meta)
	assert_eq(bad.attendance_day, "")
	assert_eq(bad.attendance_count, 0)
	assert_eq(Profile.from_dict({"attendance_count": -4}, meta).attendance_count, 0, "음수는 0")


func test_pass_bonus_claimed_saved() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.pass_state["bonus_claimed"], 0)
	p.pass_state["bonus_claimed"] = 3
	assert_eq(Profile.from_dict(p.to_dict(), meta).pass_state["bonus_claimed"], 3)
	assert_eq(Profile.from_dict({"pass": {"season": 0, "xp": 10}}, meta).pass_state["bonus_claimed"], 0, "옛 프로필")
	assert_eq(Profile.from_dict({"pass": {"bonus_claimed": -2}}, meta).pass_state["bonus_claimed"], 0, "음수")
	assert_eq(Profile.from_dict({"pass": {"bonus_claimed": "x"}}, meta).pass_state["bonus_claimed"], 0)


## 221 §2: daily.refresh — 옛 값(없음)·음수·문자열은 0
func test_daily_refresh_read() -> void:
	assert_eq(Profile.from_dict({"daily": {"day": "2026-09-25", "bought": [1]}}, meta).daily["refresh"], 0)
	assert_eq(Profile.from_dict({"daily": {"day": "2026-09-25", "refresh": -2}}, meta).daily["refresh"], 0)
	assert_eq(Profile.from_dict({"daily": {"day": "2026-09-25", "refresh": "x"}}, meta).daily["refresh"], 0)
	assert_eq(Profile.from_dict({"daily": {"day": "2026-09-25", "refresh": 2}}, meta).daily["refresh"], 2)


## 272 §4-2: 닉네임 왕복, 옛 저장은 {}, 모양이 틀리면 {}, copy_from
func test_nickname_round_trip() -> void:
	var p := Profile.new_from(meta)
	assert_eq(p.nickname, {})
	p.nickname = {"a": 3, "n": 4, "num": 482}
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_eq(q.nickname, {"a": 3, "n": 4, "num": 482})
	assert_eq(Profile.from_dict({"version": 1, "gold": 5}, meta).nickname, {}, "옛 저장")
	assert_eq(Profile.from_dict({"nickname": {"a": "x", "n": 1, "num": 1}}, meta).nickname, {})
	var r := Profile.new_from(meta)
	r.copy_from(p)
	assert_eq(r.nickname, p.nickname)
	p.nickname["a"] = 9
	assert_eq(r.nickname["a"], 3, "깊은 복사")
