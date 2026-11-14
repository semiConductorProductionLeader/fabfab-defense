extends GutTest
## 구현사항 313 §2: 스토어 평가 요청 규칙 — 첫 승리·5판째, 설치마다 3번, 60일 간격, 포기·끊김은 지움

const PATH := "user://test_review_rules.json"
const E := 1788220800
const DAY := 86400

var _now := E + 3600


func after_each() -> void:
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _ctx() -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return _now, rng)
	return c


func _fake(c: MetaContext) -> FakeReview:
	return c.review as FakeReview


func test_defaults() -> void:
	var c := _ctx()
	assert_true(c.review is FakeReview, "setup은 가짜")
	assert_eq(c.profile.settings["review_matches"], 0)
	assert_eq(c.profile.settings["review_wins"], 0)
	assert_eq(c.profile.settings["review_due"], "")
	assert_eq(c.profile.settings["review_asked_n"], 0)
	assert_eq(c.profile.settings["review_asked_at"], 0)
	assert_true(c.review_can_ask())
	assert_eq(c.review_due(), "")


## §2-1: 첫 승리가 계기. 진 판은 계기가 아니다
func test_first_win_is_due() -> void:
	var c := _ctx()
	assert_eq(c.note_match_done(false), "", "진 판")
	assert_eq(c.review_due(), "")
	assert_eq(c.note_match_done(true), "first_win")
	assert_eq(c.review_due(), "first_win")
	assert_eq(c.profile.settings["review_matches"], 2)
	assert_eq(c.profile.settings["review_wins"], 1)
	var saved := LocalMetaStore.new(PATH).load_profile(c.meta)
	assert_eq(saved.settings["review_due"], "first_win", "저장")
	assert_eq(saved.settings["review_matches"], 2)


## 336 §5: 5번째 판은 더는 계기가 아니다 (진 판이 이어진 사람에게 묻지 않게)
func test_fifth_match_is_not_due() -> void:
	var c := _ctx()
	for i in 10:
		assert_eq(c.note_match_done(false), "")
	assert_eq(c.review_due(), "")


## 336 §5: 10웨이브 이상 돌파 보상을 받은 판이 계기 (이기든 지든), 5웨이브는 아니다
func test_milestone_10_is_due() -> void:
	var c := _ctx()
	assert_eq(c.note_match_done(false, 5), "", "5웨이브 돌파는 이르다")
	assert_eq(c.note_match_done(false, 10), "milestone")
	assert_eq(c.review_due(), "milestone")
	c.profile.settings["review_due"] = ""
	assert_eq(c.note_match_done(false, 15), "milestone", "15·20…도")


## 첫 승리가 먼저면 그것 (둘 다면 first_win), 둘째 승리는 계기가 아니다
func test_first_win_then_milestone() -> void:
	var c := _ctx()
	assert_eq(c.note_match_done(true, 50), "first_win")
	assert_eq(c.take_review_ask(), "first_win")
	for i in 3:
		assert_eq(c.note_match_done(true), "", "둘째 승리는 계기 아님")
	assert_eq(c.note_match_done(false, 20), "milestone")


## §2-3: take_review_ask는 횟수·시각을 적고 OS 창을 요청하고 due를 지운다
func test_take_ask_marks_and_requests() -> void:
	var c := _ctx()
	c.note_match_done(true)
	assert_eq(c.take_review_ask(), "first_win")
	assert_eq(_fake(c).requests, 1)
	assert_eq(c.profile.settings["review_asked_n"], 1)
	assert_eq(c.profile.settings["review_asked_at"], _now)
	assert_eq(c.review_due(), "", "지웠다")
	assert_eq(c.take_review_ask(), "", "두 번 안 부른다")
	assert_eq(_fake(c).requests, 1)
	var saved := LocalMetaStore.new(PATH).load_profile(c.meta)
	assert_eq(saved.settings["review_asked_n"], 1, "저장")
	assert_eq(saved.settings["review_asked_at"], _now)


## §2-2: 60일 안에는 다시 묻지 않는다 — 계기가 와도 due를 적지 않는다
func test_cooldown_60_days() -> void:
	var c := _ctx()
	c.note_match_done(true)
	c.take_review_ask()
	_now += 59 * DAY
	assert_false(c.review_can_ask())
	assert_eq(c.note_match_done(false, 10), "milestone", "계기는 있지만")
	assert_eq(c.review_due(), "", "60일 전이라 적지 않는다")
	assert_eq(c.take_review_ask(), "")
	assert_eq(_fake(c).requests, 1)
	_now += 1 * DAY
	assert_true(c.review_can_ask(), "60일째부터")
	c.note_match_done(false, 15)
	assert_eq(c.review_due(), "milestone")
	assert_eq(c.take_review_ask(), "milestone")
	assert_eq(_fake(c).requests, 2)
	assert_eq(c.profile.settings["review_asked_n"], 2)


## §2-2: 설치마다 최대 3번
func test_max_three_asks() -> void:
	var c := _ctx()
	c.note_match_done(true)
	assert_eq(c.take_review_ask(), "first_win")
	for k in 2:
		_now += 61 * DAY
		c.note_match_done(false, 10)
		assert_eq(c.take_review_ask(), "milestone")
	assert_eq(_fake(c).requests, 3)
	assert_eq(c.profile.settings["review_asked_n"], 3)
	_now += 61 * DAY
	assert_false(c.review_can_ask())
	c.note_match_done(false, 10)
	assert_eq(c.review_due(), "")
	assert_eq(c.take_review_ask(), "")
	assert_eq(_fake(c).requests, 3, "네 번째는 없다")


## 걸려 있던 요청에 60일이 걸치면(저장 뒤 시각이 바뀜) 차례에서 다시 재서 안 묻고 지운다
func test_due_rechecked_when_taken() -> void:
	var c := _ctx()
	c.note_match_done(true)
	c.profile.settings["review_asked_n"] = 3
	assert_eq(c.take_review_ask(), "")
	assert_eq(c.review_due(), "", "지웠다")
	assert_eq(_fake(c).requests, 0)


## §2-1: 포기·끊김은 걸린 요청을 지운다 (판도 세지 않는다 — App이 부르지 않음)
func test_clear_due() -> void:
	var c := _ctx()
	c.note_match_done(true)
	c.clear_review_due()
	assert_eq(c.review_due(), "")
	assert_eq(c.profile.settings["review_matches"], 1, "센 판은 그대로")
	var saved := LocalMetaStore.new(PATH).load_profile(c.meta)
	assert_eq(saved.settings["review_due"], "")


## §2-2: 횟수·시각은 계정 삭제·로그아웃에도 남고, 센 판·계기는 지워진다
func test_asked_survives_delete() -> void:
	var c := _ctx()
	c.note_match_done(true)
	c.take_review_ask()
	c.note_match_done(false)
	c.note_match_done(true)
	assert_true("review_asked_n" in MetaContext.KEEP_SETTINGS_ON_DELETE)
	assert_true("review_asked_at" in MetaContext.KEEP_SETTINGS_ON_DELETE)
	assert_false("review_matches" in MetaContext.KEEP_SETTINGS_ON_DELETE)
	assert_false("review_due" in MetaContext.KEEP_SETTINGS_ON_DELETE)


## Profile.from_dict: 이상한 값은 0·""
func test_profile_parses_review_settings() -> void:
	var c := _ctx()
	var d := c.profile.to_dict()
	d["settings"]["review_matches"] = -3
	d["settings"]["review_wins"] = "x"
	d["settings"]["review_asked_n"] = 2.0
	d["settings"]["review_asked_at"] = 1788220800
	d["settings"]["review_due"] = "match_5"
	var p := Profile.from_dict(d, c.meta)
	assert_eq(p.settings["review_matches"], 0)
	assert_eq(p.settings["review_wins"], 0)
	assert_eq(p.settings["review_asked_n"], 2)
	assert_eq(p.settings["review_asked_at"], 1788220800)
	assert_eq(p.settings["review_due"], "match_5")
	d["settings"].erase("review_due")
	assert_eq(Profile.from_dict(d, c.meta).settings["review_due"], "")


## §6·§7: 설정의 평가 남기기는 횟수와 무관하게 스토어를 연다
func test_open_store_page_manual() -> void:
	var c := _ctx()
	c.profile.settings["review_asked_n"] = 3
	assert_true(c.open_store_page("manual"))
	assert_eq(_fake(c).opened, ["fake://store/review"])
	assert_eq(c.profile.settings["review_asked_n"], 3, "횟수 그대로")
	assert_eq(c.profile.settings["review_asked_at"], 0)


## §7: 플레이 기록 review (prompt·store_page)
func test_telemetry_events() -> void:
	var c := _ctx()
	var sm := ServerMeta.new("ws://127.0.0.1:1", AccountStore.new())
	sm.connection_factory = func() -> ServerConnection: return FakeServerConnection.new()
	c.telemetry.server = sm
	c.note_match_done(true)
	c.take_review_ask()
	c.open_store_page()
	var ev: Array = c.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "review")
	assert_eq(ev.size(), 2)
	assert_eq(ev[0]["k"], "prompt")
	assert_eq(ev[0]["k2"], "first_win")
	assert_eq(ev[0]["v"], 1, "몇 번째 요청")
	assert_eq(ev[1]["k"], "store_page")
	assert_eq(ev[1]["k2"], "manual")
	assert_true("review" in Telemetry.NAMES)
