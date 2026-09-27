extends GutTest
## 구현사항 201 §2: 첫 실행 시작 로그인 (needs_start_login·start_login)

const PATH := "user://test_start_login_profile.json"
const E := 1788220800


func after_each() -> void:
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _ctx() -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E, rng)
	return c


func _server_ctx(conns: Array) -> MetaContext:
	var c := _ctx()
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.use_server("ws://test/ws")
	c.social = FakeSocialAuth.new()
	return c


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


func _last(conns: Array) -> Dictionary:
	return conns.back().sent.back()


func _boot(c: MetaContext, conns: Array) -> void:
	c.advance(0.016)
	conns.back().push({"t": "profile", "rev": 1, "data": _json(Profile.new_from(c.meta).to_dict())})
	c.advance(0.016)


## nonce → 로그인 창(가짜) → link 요청까지 가서 link 요청을 돌려준다
func _to_link(c: MetaContext, conns: Array, provider: String, got: Array) -> Dictionary:
	c.start_login(provider, func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n1"})
	c.advance(0.016)
	c.advance(0.016)
	return _last(conns)


func test_needs_start_login_rules() -> void:
	var local := _ctx()
	local.social = FakeSocialAuth.new()
	assert_false(local.needs_start_login(), "서버 없음 → 바로 로비")
	var conns := []
	var c := _server_ctx(conns)
	assert_true(c.needs_start_login())
	c.social = SocialAuth.new()
	assert_false(c.needs_start_login(), "제공자 없음 (플러그인 없는 출시 빌드)")
	c.social = FakeSocialAuth.new()
	c.finish_start_login()
	assert_false(c.needs_start_login(), "한 번 고르면 다시 묻지 않는다")


func test_start_login_done_saved_and_kept_after_adopt() -> void:
	var c := _ctx()
	assert_false(c.profile.settings["start_login_done"], "기본 거짓")
	c.finish_start_login()
	assert_true(_ctx().profile.settings["start_login_done"], "기기에 저장")
	var conns := []
	var s := _server_ctx(conns)
	s.finish_start_login()
	s.advance(0.016)
	conns.back().push({"t": "profile", "rev": 99, "data": _json(Profile.new_from(s.meta).to_dict())})
	s.advance(0.016)
	assert_true(s.profile.settings["start_login_done"], "서버 프로필을 받아도 기기 값")


func test_guest_has_progress() -> void:
	var c := _ctx()
	assert_false(c.guest_has_progress())
	c.profile.settings["guide_done"] = true
	assert_true(c.guest_has_progress())
	c.profile.settings["guide_done"] = false
	c.profile.tutorial_rewarded = true
	assert_true(c.guest_has_progress())


## 최종 리뷰 M2: 10g 전 설치는 안내 기록 없이 구매·재화·유닛만 있을 수 있다 → 묻지 않고 바꾸면 잃는다
func test_guest_has_progress_counts_any_meta_progress() -> void:
	var cases := {
		"gold": func(p: Profile) -> void: p.gold += 1,
		"diamonds": func(p: Profile) -> void: p.diamonds += 5,
		"cards": func(p: Profile) -> void: p.cards["u1"] = 3,
		"unit_levels": func(p: Profile) -> void: p.unit_levels["u1"] = 2,
		"facility_levels": func(p: Profile) -> void: p.facility_levels["f1"] = 1,
		"ad_free": func(p: Profile) -> void: p.ad_free = true,
		"starter_pack": func(p: Profile) -> void: p.starter_pack_bought = true,
		"pass": func(p: Profile) -> void: p.pass_state["xp"] = 10,
		"first_match": func(p: Profile) -> void: p.first_match_day = "2026-09-27",
		"first_win": func(p: Profile) -> void: p.first_win_day = "2026-09-27",
		"attendance": func(p: Profile) -> void: p.attendance_count = 1,
		"pass_bonus": func(p: Profile) -> void: p.pass_state["bonus_claimed"] = 1,
	}
	for k in cases:
		var c := _ctx()
		(cases[k] as Callable).call(c.profile)
		assert_true(c.guest_has_progress(), k)


func test_device_only_changes_are_not_progress() -> void:
	var c := _ctx()
	c.profile.settings["lang"] = "en"
	c.profile.settings["start_login_done"] = true
	c.profile.rev = 9
	c.profile.wafer_at = 123
	assert_false(c.guest_has_progress(), "설정·rev·웨이퍼 시계는 진행이 아니다")


func test_new_link_finishes() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var link := _to_link(c, conns, "google", got)
	assert_eq(link["op"], "link")
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": true, "linked": ["google"]})
	c.advance(0.016)
	assert_eq(got.size(), 1)
	assert_true(got[0]["ok"])
	assert_true(c.profile.settings["start_login_done"])


func test_linked_elsewhere_fresh_guest_switches_and_waits_for_profile() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var link := _to_link(c, conns, "apple", got)
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	c.advance(0.016)
	c.advance(0.016)
	var sw := _last(conns)
	assert_eq(sw["op"], "switch", "빈 게스트면 묻지 않고 바꾼다")
	assert_eq(sw["ticket"], "tk")
	conns.back().push({"t": "auth_result", "id": sw["id"], "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	c.advance(0.016)
	assert_eq(got, [], "새 계정 프로필을 받기 전에는 끝나지 않는다")
	var server := Profile.new_from(c.meta)
	server.gold = 7777
	server.tutorial_rewarded = true
	conns.back().push({"t": "profile", "rev": 50, "data": _json(server.to_dict())})
	c.advance(0.016)
	assert_eq(got.size(), 1)
	assert_true(got[0]["ok"])
	assert_eq(c.profile.gold, 7777)
	assert_false(c.needs_tutorial(), "되찾은 계정은 튜토리얼을 다시 하지 않는다")
	assert_true(c.profile.settings["start_login_done"])


## 최종 리뷰 I1: 기다리는 동안 save()(앱 멈춤 등)가 profile_changed를 내도 끝나지 않는다
func test_save_during_wait_does_not_finish() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var link := _to_link(c, conns, "apple", got)
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	c.advance(0.016)
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	c.advance(0.016)
	c.save()
	assert_eq(got, [], "옛 게스트 save로는 끝나지 않는다")
	assert_false(c.profile.settings["start_login_done"])
	var server := Profile.new_from(c.meta)
	server.tutorial_rewarded = true
	conns.back().push({"t": "profile", "rev": 50, "data": _json(server.to_dict())})
	c.advance(0.016)
	assert_eq(got.size(), 1, "새 계정 프로필을 받으면 끝난다")
	assert_false(c.needs_tutorial())


func test_profile_wait_times_out() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var link := _to_link(c, conns, "apple", got)
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	c.advance(0.016)
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	c.advance(0.016)
	c.advance(4.0)
	assert_eq(got, [])
	c.advance(1.1)
	assert_eq(got.size(), 1, "5초 지나면 그대로 로비")
	assert_true(got[0]["ok"])


func test_linked_elsewhere_with_progress_asks() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.profile.settings["guide_done"] = true
	var got := []
	var link := _to_link(c, conns, "google", got)
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	c.advance(0.016)
	assert_eq(got, [{"ok": false, "code": "CONFIRM_SWITCH", "ticket": "tk"}])
	assert_false(c.profile.settings["start_login_done"], "아직 고르지 않았다")
	var ops: Array = conns.back().sent.map(func(m: Dictionary) -> String: return str(m.get("op", "")))
	assert_does_not_have(ops, "switch")


func test_confirmed_switch_finishes_after_profile() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	c.confirm_start_switch("tk", func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	var sw := _last(conns)
	assert_eq(sw["op"], "switch")
	conns.back().push({"t": "auth_result", "id": sw["id"], "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	c.advance(0.016)
	conns.back().push({"t": "profile", "rev": 50, "data": _json(Profile.new_from(c.meta).to_dict())})
	c.advance(0.016)
	assert_eq(got.size(), 1)
	assert_true(got[0]["ok"])
	assert_true(c.profile.settings["start_login_done"])


func test_failures_stay_on_login() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	(c.social as FakeSocialAuth).cancel = true
	var got := []
	c.start_login("google", func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n1"})
	c.advance(0.016)
	assert_eq(got[0]["code"], "CANCELLED")
	(c.social as FakeSocialAuth).cancel = false
	var link := _to_link(c, conns, "google", got)
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": false, "code": "BAD_TOKEN"})
	c.advance(0.016)
	assert_eq(got[1]["code"], "BAD_TOKEN")
	assert_false(c.profile.settings["start_login_done"], "실패는 판에 머문다")
