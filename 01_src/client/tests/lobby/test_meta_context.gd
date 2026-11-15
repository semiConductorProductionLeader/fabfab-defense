extends GutTest
## 구현사항 15 §3: MetaContext

const PATH := "user://test_ctx_profile.json"
const E := 1788220800

var _changed := 0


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


func test_context_loads_and_saves() -> void:
	var c := _ctx()
	assert_eq(c.profile.gold, 500)
	assert_not_null(c.defs)
	assert_not_null(c.vd)
	assert_true(c.ads is FakeAds)
	assert_true(c.iap is FakeIap)
	assert_true(c.matchmaker is FakeMatchmaker)
	c.profile.gold = 42
	assert_true(c.save())
	assert_eq(_ctx().profile.gold, 42)


func test_context_day_uses_offset() -> void:
	var c := _ctx()
	c.utc_offset_sec = 0
	assert_eq(c.now(), E)
	assert_eq(c.day(), "2026-09-01")
	c.utc_offset_sec = -3600
	assert_eq(c.day(), "2026-08-31")


func test_save_emits_profile_changed() -> void:
	var c := _ctx()
	c.profile_changed.connect(func() -> void: _changed += 1)
	c.save()
	assert_eq(_changed, 1)


## 29 §5
func test_save_bumps_rev() -> void:
	var c := _ctx()
	var r := c.profile.rev
	c.save()
	assert_eq(c.profile.rev, r + 1)
	assert_eq(_ctx().profile.rev, r + 1, "로컬에도 rev")


func test_no_server_has_no_server_meta() -> void:
	var c := _ctx()
	c.use_server("")
	assert_null(c.server)
	assert_false(c.is_server())
	c.advance(1.0)


func _server_ctx(conns: Array) -> MetaContext:
	var c := _ctx()
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.use_server("ws://test/ws")
	return c


## 서버 부팅: 연결·profile_get → 서버 프로필
func _boot(c: MetaContext, conns: Array, server: Profile = null) -> void:
	c.advance(0.016)
	var sp := server if server != null else Profile.new_from(c.meta)
	conns.back().push({"t": "profile", "rev": 1, "data": _json(sp.to_dict())})
	c.advance(0.016)


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


func _last(conns: Array) -> Dictionary:
	return conns.back().sent.back()


## 보낸 meta 요청에 서버가 답한다 (프로필 = server)
func _answer(c: MetaContext, conns: Array, ok: bool, server: Profile, rev: int, extra := {}) -> void:
	var m := {"t": "meta_result", "id": _last(conns)["id"], "ok": ok, "rev": rev, "data": _json(server.to_dict())}
	m.merge(extra)
	conns.back().push(_json(m))
	c.advance(0.016)


func test_server_ctx_shares_accounts_and_starts() -> void:
	var conns := []
	var c := _server_ctx(conns)
	assert_true(c.is_server())
	assert_eq((c.matchmaker as ServerMatchmaker).accounts, c.accounts, "매칭과 메타 연결이 같은 계정")
	assert_eq(c.utc_offset_sec, ServerProtocol.AD_DAY_OFFSET_SEC, "광고 하루 = 서버 기준")
	c.advance(0.016)
	assert_eq(conns.size(), 1, "use_server가 start")
	assert_eq(conns[0].sent.back(), {"t": "profile_get"})


func test_adopted_updates_same_profile_object_and_keeps_device_values() -> void:
	var conns := []
	var c := _server_ctx(conns)
	c.profile.difficulty = 1
	c.profile.settings["lang"] = "ja"
	c.profile.settings["guide_steps"] = ["slot"]
	var p := c.profile
	_changed = 0
	c.profile_changed.connect(func() -> void: _changed += 1)
	var server := Profile.new_from(c.meta)
	server.gold = 4321
	server.unit_levels["cpu"] = 6
	c.advance(0.016)
	conns[0].push({"t": "profile", "rev": 40, "data": _json(server.to_dict())})
	c.advance(0.016)
	assert_same(c.profile, p, "화면이 들고 있는 참조가 그대로")
	assert_eq(p.gold, 4321)
	assert_eq(p.unit_level("cpu"), 6)
	assert_eq(p.rev, 40)
	assert_eq(p.difficulty, 1, "난이도는 기기 값")
	assert_eq(p.settings["lang"], "ja", "설정은 기기 값")
	assert_eq(p.settings["guide_steps"], ["slot"], "89: 안내 기록도 기기 값")
	assert_eq(_changed, 1)
	var again := _ctx()
	assert_eq(again.profile.gold, 4321, "로컬 파일에도")
	assert_eq(again.profile.rev, 40)


func test_server_save_stores_locally_only() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var r := c.profile.rev
	c.profile.settings["locale"] = "ja"
	c.save()
	c.advance(11.0)
	assert_eq(c.profile.rev, r, "rev를 올리지 않는다")
	assert_eq(_ctx().profile.settings["locale"], "ja")
	for fc: FakeServerConnection in conns:
		for m: Dictionary in fc.sent:
			assert_ne(m["t"], "profile_put")
			assert_ne(m["t"], "meta", "save는 서버로 올리지 않는다")


# ── 서버 없음: 동작 함수가 지금 규칙과 같다 ─────────────────────────


func test_local_upgrade_and_facility() -> void:
	var c := _ctx()
	var got := []
	var cb := func(ok: bool, res: Dictionary) -> void: got.append([ok, res])
	c.profile.cards["cpu"] = 99
	c.profile.gold = 99999
	c.profile.facility_shards["cleanroom_filter"] = 999
	var lv := c.profile.unit_level("cpu")
	c.upgrade_unit("cpu", cb)
	assert_eq(got[0], [true, {}])
	assert_eq(c.profile.unit_level("cpu"), lv + 1)
	assert_eq(_ctx().profile.unit_level("cpu"), lv + 1, "저장")
	c.upgrade_unit("nope", cb)
	assert_eq(got[1], [false, {"code": "DENIED"}])
	var fid: String = c.meta.raw["facilities"][0]["id"]
	c.level_up_facility(fid, cb)
	assert_true(got[2][0])
	assert_eq(c.profile.facility_level(fid), 1)


func test_local_open_box_same_as_rules() -> void:
	var c := _ctx()
	var box: String = c.meta.raw["boxes"][0]["id"]
	c.profile.diamonds = 100000
	c.profile.gold = 100000
	var twin := _ctx()
	twin.profile.copy_from(c.profile)
	var expect := BoxOpener.open(twin.profile, twin.meta, twin.defs, box, twin.rng, true)
	var got := []
	c.open_box(box, 1, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_true(got[0][0])
	assert_eq(got[0][1]["items"], expect, "같은 씨앗이면 같은 결과")
	twin.profile.rev += 1
	assert_eq(c.profile.to_dict(), twin.profile.to_dict(), "저장하면 rev +1")
	c.open_box(box, 10, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_true(got[1][0])
	assert_gte(got[1][1]["items"].size(), 10)


func test_local_open_box_refused_changes_nothing() -> void:
	var c := _ctx()
	c.profile.diamonds = 0
	c.profile.gold = 0
	var before := c.profile.to_dict()
	var got := []
	c.open_box(c.meta.raw["boxes"][0]["id"], 1, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[0][0])
	assert_eq(c.profile.to_dict(), before)


func test_local_buy_daily_same_as_rules() -> void:
	var c := _ctx()
	var twin := _ctx()
	var expect := DailyShop.buy(twin.profile, twin.meta, twin.defs, twin.now(), twin.utc_offset_sec, 0)
	var today := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var got := []
	c.buy_daily(0, today + 1, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[0][0], "리뷰 I-1: 본 날과 오늘이 다르면 거절")
	assert_eq(c.profile.daily["bought"], [])
	got.clear()
	c.buy_daily(0, today, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_true(got[0][0])
	assert_eq(got[0][1]["items"], expect)
	assert_eq(c.profile.daily["bought"], [0])
	var before := c.profile.to_dict()
	c.buy_daily(0, today, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[1][0], "오늘 이미 산 칸")
	assert_eq(c.profile.to_dict(), before)
	c.buy_daily(99, today, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[2][0])


## 221 (바뀜 2): 서버 없음 — 본 날·본 횟수가 지금과 같을 때만. 첫 번째는 광고 없이, 그 뒤는 광고를 끝까지 본 뒤.
## 다이아는 쓰지 않는다. 사기도 본 횟수를 본다
func test_local_refresh_daily() -> void:
	var c := _ctx()
	c.profile.diamonds = 0
	var ads := c.ads as FakeAds
	var today := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var got := []
	var cb := func(ok: bool, res: Dictionary) -> void: got.append(ok)
	var shown := [0]
	ads.finished.connect(func(_k: String, _ok: bool) -> void: shown[0] += 1)
	c.refresh_daily(today + 1, 0, cb)
	c.refresh_daily(today, 1, cb)
	assert_eq(got, [false, false], "다른 날·다른 횟수")
	assert_eq(shown[0], 0, "낡은 화면이면 광고도 안 띄운다")
	ads.fail_next = true
	c.refresh_daily(today, 0, cb)
	assert_eq([got[2], shown[0], c.ad_pending], [true, 0, ""], "첫 번째는 무료 — 광고 없음")
	assert_eq([c.profile.daily["refresh"], c.profile.diamonds], [1, 0])
	assert_eq(_ctx().profile.daily["refresh"], 1, "저장")
	c.refresh_daily(today, 1, cb)
	assert_eq([got[3], shown[0], c.ad_pending, c.profile.daily["refresh"]], [false, 1, "", 1], "두 번째는 광고 — 끝까지 안 봄")
	c.buy_daily(0, today, cb, 0)
	assert_eq(got[4], false, "본 횟수(0)가 지금(1)과 다르면 거절")
	c.buy_daily(0, today, cb, 1)
	assert_eq(got[5], true)
	c.refresh_daily(today, 1, cb)
	c.refresh_daily(today, 2, cb)
	assert_eq(got.slice(6), [true, true])
	assert_eq(c.profile.ads.get("counts", {}).get(DailyShop.AD_KIND, 0), 0, "횟수는 daily.refresh 하나")
	c.refresh_daily(today, 3, cb)
	assert_eq(got[8], false, "하루 최대")
	assert_eq(shown[0], 3, "광고는 두 번째·세 번째만 (안 본 것 포함 3번), 최대 뒤엔 안 띄운다")


## 광고를 보는 중엔 두 번째 새로 고침·다른 광고가 없다
func test_local_refresh_daily_waits_for_ad() -> void:
	var c := _ctx()
	var ads := c.ads as FakeAds
	ads.hold = true
	var today := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var got := []
	var cb := func(ok: bool, _res: Dictionary) -> void: got.append(ok)
	c.refresh_daily(today, 0, cb)
	assert_eq([got, c.ad_pending], [[true], ""], "무료 차례는 광고를 안 기다린다")
	c.refresh_daily(today, 1, cb)
	assert_eq(c.ad_pending, DailyShop.AD_KIND)
	c.refresh_daily(today, 1, cb)
	assert_false(c.show_ad("gold"))
	assert_eq(got, [true, false], "광고 기다리는 중 두 번째는 바로 거절")
	ads.resolve(true)
	assert_eq(got, [true, false, true])
	assert_eq(c.profile.daily["refresh"], 2)
	assert_eq(c.ad_pending, "")


## 광고 건너뛰기: 광고 없이 바로, 같은 하루 횟수
func test_local_refresh_daily_ad_free() -> void:
	var c := _ctx()
	c.profile.ad_free = true
	var ads := c.ads as FakeAds
	ads.hold = true
	var today := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var got := []
	for k in 4:
		c.refresh_daily(today, k, func(ok: bool, _res: Dictionary) -> void: got.append(ok))
	assert_eq(got, [true, true, true, false])
	assert_eq(c.profile.daily["refresh"], 3)


## 서버: 첫 번째는 광고 없이 바로 daily_refresh, 그 뒤는 광고를 본 뒤. 광고 차례는 응답까지 ad_pending,
## 기기에서 바꾸지 않는다
func test_server_refresh_daily_after_ad() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var ads := c.ads as FakeAds
	ads.hold = true
	var today := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var got := []
	var cb := func(ok: bool, _res: Dictionary) -> void: got.append(ok)
	c.refresh_daily(today, 0, cb)
	c.advance(0.016)
	var m := _last(conns)
	assert_eq([m["op"], m["day"], m["refresh"], c.ad_pending], ["daily_refresh", today, 0, ""], "무료 차례: 광고 없이 보냄")
	var server := Profile.new_from(c.meta)
	server.daily = {"day": c.day(), "bought": [], "refresh": 1}
	_answer(c, conns, true, server, 2)
	assert_eq(got, [true])
	assert_eq(c.profile.daily["refresh"], 1, "응답의 프로필")
	c.refresh_daily(today, 1, cb)
	c.advance(0.016)
	var n: int = conns.back().sent.size()
	assert_eq(c.ad_pending, DailyShop.AD_KIND, "광고 차례")
	ads.resolve(true)
	c.advance(0.016)
	assert_eq(conns.back().sent.size(), n + 1, "광고 뒤에 보낸다")
	m = _last(conns)
	assert_eq([m["op"], m["day"], m["refresh"]], ["daily_refresh", today, 1])
	assert_eq(c.ad_pending, DailyShop.AD_KIND, "응답까지 기다린다")
	assert_eq(c.profile.daily["refresh"], 1, "기기에서 바꾸지 않는다")
	server.daily = {"day": c.day(), "bought": [], "refresh": 2}
	_answer(c, conns, true, server, 3)
	assert_eq(got, [true, true])
	assert_eq(c.ad_pending, "")
	assert_eq(c.profile.daily["refresh"], 2)
	# 광고를 끝까지 안 보면 보내지 않는다
	n = conns.back().sent.size()
	c.refresh_daily(today, 2, cb)
	ads.resolve(false)
	c.advance(0.016)
	assert_eq(conns.back().sent.size(), n)
	assert_eq(got, [true, true, false])


func test_local_start_solo() -> void:
	var c := _ctx()
	c.profile.difficulty = 1
	var got := []
	c.start_solo(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_true(got[0][0])
	assert_eq(got[0][1]["match_id"], "")
	var cfg: MatchConfig = got[0][1]["config"]
	assert_true(cfg.solo)
	assert_eq(cfg.difficulty, 1)
	assert_between(cfg.seed_value, 1, 2147483646)
	assert_false(cfg.tutorial, "93 §1: 혼자 하기는 첫 판 슬롯 끔 (튜토리얼은 협동 판)")


func test_local_match_reward_and_forfeit() -> void:
	var c := _ctx()
	c.profile.first_win_day = c.day()  # 213 §4 상자 골드는 따로 본다
	var g := c.profile.gold
	var result := {"outcome": SimConst.Outcome.WIN, "wave_reached": 10, "fast_boss_kills": 1, "difficulty": 0}
	var got := []
	var done := []
	c.match_reward_done.connect(func(id: String, ok: bool, r: Dictionary, _code: String) -> void: done.append([id, ok, r]))
	c.match_reward("", {}, result, false, func(ok: bool, res: Dictionary) -> void: got.append([ok, _gold_xp(res)]))
	var expect := MatchRewards.compute(c.meta, result)
	expect["xp"] += c.meta.raw["match_rewards"]["first_match_xp"]  # 189 §2-1: 오늘 첫 판
	expect["bonus_xp"] = c.meta.raw["match_rewards"]["first_match_xp"]
	assert_eq(got[0], [true, {"reward": expect}])
	assert_eq(c.profile.gold, g + expect["gold"])
	assert_eq(c.profile.first_match_day, c.day())
	assert_eq(done.size(), 1)
	assert_eq(_gold_xp({"reward": done[0][2]})["reward"], expect)
	var lost := {"outcome": SimConst.Outcome.NONE, "wave_reached": MatchRewards.FORFEIT_MIN_CLEARED, "fast_boss_kills": 0, "difficulty": 0}
	c.match_reward("", {}, lost, true, func(ok: bool, res: Dictionary) -> void: got.append([ok, _gold_xp(res)]))
	assert_eq(got[1][1]["reward"], {"gold": 0, "xp": 0, "bonus_xp": 0}, "깬 웨이브 = wave − 1 < 5")
	lost["wave_reached"] = MatchRewards.FORFEIT_MIN_CLEARED + 1
	c.match_reward("", {}, lost, true, func(ok: bool, res: Dictionary) -> void: got.append([ok, _gold_xp(res)]))
	var cleared := lost.duplicate()
	cleared["wave_reached"] = MatchRewards.FORFEIT_MIN_CLEARED
	var want := MatchRewards.compute(c.meta, cleared)
	want["bonus_xp"] = 0  # 같은 날 두 번째 판
	assert_eq(got[2][1]["reward"], want)


## 답의 reward에서 카드 키(213)를 뺀다 — 골드·경험치 규칙만 보는 테스트용
func _gold_xp(res: Dictionary) -> Dictionary:
	var r: Dictionary = res["reward"].duplicate()
	r.erase("items")
	r.erase("first_win")
	r.erase("double_cards")
	r.erase("milestones")  # 335: 돌파 단계는 따로 본다
	return {"reward": r}


## 213 §2~§4: 서버가 없으면 기기가 카드·첫 승리 상자를 고르고 지급·저장한다
func test_local_match_reward_grants_cards() -> void:
	var c := _ctx()
	c.profile.milestone_wave = 50  # 335: 돌파 보상은 따로 본다
	var used: String = c.defs.units_by_grade[1][0].id
	var result := {"outcome": SimConst.Outcome.WIN, "wave_reached": 30, "fast_boss_kills": 0, "difficulty": 0,
		"units": [[], [used]], "seat": 1}
	var coop := {"config": {"solo": false, "tutorial": false}}
	var before := c.profile.cards.duplicate()
	var got := []
	c.match_reward("", coop, result, false, func(ok: bool, res: Dictionary) -> void: got.append(res))
	var r: Dictionary = got[0]["reward"]
	assert_true(r["first_win"], "오늘 첫 승리")
	assert_eq(c.profile.first_win_day, c.day())
	var cards := 0
	var gained := 0
	for it in r["items"]:
		if it["kind"] == "cards":
			cards += it["amount"]
			assert_true(c.defs.unit_by_id[it["unit_id"]].grade < 4, "전설 없음")
	for id in c.profile.cards:
		gained += c.profile.card_count(id) - int(before.get(id, 0))
	assert_eq(gained, cards, "받은 카드가 프로필에")
	assert_gte(cards, MatchRewards.card_count(c.meta, result, true), "판 카드 20장 + 첫 승리 상자 카드")
	var mine := 0
	for it in r["items"]:
		if it.get("unit_id", "") == used:
			mine = it["amount"]
	assert_gt(mine, 5, "자리 1의 쓴 유닛 우선")
	got.clear()
	c.match_reward("", coop, result, false, func(ok: bool, res: Dictionary) -> void: got.append(res))
	assert_false(got[0]["reward"]["first_win"], "같은 날 두 번째 승리는 상자 없음")
	var n := 0
	for it in got[0]["reward"]["items"]:
		n += it["amount"]
	assert_eq(n, 20, "협동 30웨이브 승리: (12 + 5) × 1.2")
	got.clear()
	c.match_reward("", {}, {"outcome": SimConst.Outcome.LOSE_COUNTER, "wave_reached": 20, "fast_boss_kills": 0, "difficulty": 0}, false,
		func(ok: bool, res: Dictionary) -> void: got.append(res))
	n = 0
	for it in got[0]["reward"]["items"]:
		n += it["amount"]
	assert_eq(n, 8, "녹화 설정이 없으면 혼자 판, units 없어도 된다")


## 217 §4: 서버가 없으면 기기가 출석을 받는다 (하루 한 번, 저장)
func test_local_claim_attendance() -> void:
	var c := _ctx()
	var g0 := c.profile.gold
	var got := []
	c.claim_attendance(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got[0], [true, {"items": [{"kind": "gold", "amount": 500}]}])
	assert_eq(c.profile.gold, g0 + 500)
	assert_eq(c.profile.attendance_day, c.day())
	c.claim_attendance(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[1][0], "같은 날 두 번째")


func test_server_claim_attendance() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	c.claim_attendance(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "attendance_claim")
	var server := Profile.new_from(c.meta)
	server.attendance_count = 1
	_answer(c, conns, true, server, 2, {"items": [{"kind": "gold", "amount": 500}]})
	assert_true(got[0][0])
	assert_eq(c.profile.attendance_count, 1, "서버 프로필")


## 149 §3: 유물 보너스를 붙인 값을 지급하고 답한다 (화면·광고 2배 기준도 이 값)
func test_local_match_reward_boosted_by_relics() -> void:
	var c := _ctx()
	c.profile.first_win_day = c.day()  # 213 §4 상자 골드는 따로 본다
	c.profile.facility_levels["gold_wire"] = 5
	c.profile.facility_levels["probe_card"] = 5
	var g := c.profile.gold
	var result := {"outcome": SimConst.Outcome.WIN, "wave_reached": 10, "fast_boss_kills": 1, "difficulty": 0}
	var got := []
	c.match_reward("", {}, result, false, func(ok: bool, res: Dictionary) -> void: got.append([ok, _gold_xp(res)]))
	var expect := MatchRewards.boosted(c.profile, c.meta, MatchRewards.compute(c.meta, result))
	assert_gt(expect["gold"], MatchRewards.compute(c.meta, result)["gold"])
	expect["xp"] += c.meta.raw["match_rewards"]["first_match_xp"]  # 189 §2-1: 오늘 첫 판 (유물 보너스 뒤)
	expect["bonus_xp"] = c.meta.raw["match_rewards"]["first_match_xp"]
	assert_eq(got[0], [true, {"reward": expect}])
	assert_eq(c.profile.gold, g + expect["gold"])
	assert_eq(c.profile.pass_state["xp"], expect["xp"])


## 149 §4: 유물 뽑기 (서버 없음 = 로컬 규칙)
func test_local_draw_relics() -> void:
	var c := _ctx()
	c.profile.diamonds = 520
	var twin := _ctx()
	twin.profile.copy_from(c.profile)
	var expect := RelicDraw.draw(twin.profile, twin.meta, twin.rng, 10)
	var got := []
	c.draw_relics(10, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got[0], [true, {"items": expect}])
	assert_eq(c.profile.diamonds, 20)
	c.draw_relics(1, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got[1], [false, {"items": [], "code": "DENIED"}])


func test_local_double_reward() -> void:
	var c := _ctx()
	var g := c.profile.gold
	var got := []
	c.double_reward("", {"gold": 70, "xp": 5}, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got[0], [true, {"reward": {"gold": 70, "xp": 0, "items": []}, "items": []}])
	assert_eq(c.profile.gold, g + 70)


## 266 §3-2: 서버 없는 보상 2배 = 골드 + 판 카드 전부(유니크 포함) 한 번 더 (지급·저장), 하루 5번
func test_local_double_reward_gives_match_cards_and_daily_limit() -> void:
	var c := _ctx()
	c.profile.milestone_wave = 50  # 335: 돌파 보상은 따로 본다
	var used: Array = [c.defs.units_by_grade[0][0].id, c.defs.units_by_grade[3][0].id]
	var result := {"outcome": SimConst.Outcome.LOSE_COUNTER, "wave_reached": 40, "fast_boss_kills": 0, "difficulty": 0,
		"units": [used, []], "seat": 0}
	var got := []
	c.match_reward("", {}, result, false, func(ok: bool, res: Dictionary) -> void: got.append(res))
	var reward: Dictionary = got[0]["reward"]
	var want: Array = reward["items"]  # 진 판: items = 판 카드만 → 전부 한 번 더
	assert_eq(reward["double_cards"], want)
	var unique := false
	for it in want:
		unique = unique or c.defs.unit_by_id[it["unit_id"]].grade == 3
	assert_true(unique, "쓴 유니크 카드도 2배에 든다")
	var before := c.profile.cards.duplicate()
	var g := c.profile.gold
	var dbl := []
	c.double_reward("", reward, func(ok: bool, res: Dictionary) -> void: dbl.append([ok, res]))
	assert_true(dbl[0][0])
	assert_eq(dbl[0][1]["items"], want)
	assert_eq(dbl[0][1]["reward"]["items"], want)
	assert_eq(c.profile.gold, g + int(reward["gold"]))
	for it in want:
		assert_eq(c.profile.card_count(it["unit_id"]), int(before.get(it["unit_id"], 0)) + int(it["amount"]))
	assert_eq(c.store.load_profile(c.meta).gold, c.profile.gold, "저장")
	c.profile.ads = {"day": c.day(), "counts": {"double_reward": 5}}
	var g2 := c.profile.gold
	c.double_reward("", reward, func(ok: bool, res: Dictionary) -> void: dbl.append([ok, res]))
	assert_eq(dbl[1], [false, {"code": "DENIED"}], "하루 5번을 넘으면 거절")
	assert_eq(c.profile.gold, g2, "지급 없음")


## 266 §1: 하루 첫 승리 상자 카드는 보너스 카드에 들지 않는다 (판 카드 장수를 넘지 않음)
func test_local_double_cards_skip_first_win_box() -> void:
	var c := _ctx()
	var result := {"outcome": SimConst.Outcome.WIN, "wave_reached": 50, "fast_boss_kills": 0, "difficulty": 0,
		"units": [[c.defs.units_by_grade[0][0].id], []], "seat": 0}
	var got := []
	c.match_reward("", {}, result, false, func(ok: bool, res: Dictionary) -> void: got.append(res))
	var reward: Dictionary = got[0]["reward"]
	assert_true(reward["first_win"])
	var n := 0
	for it in reward["double_cards"]:
		n += int(it["amount"])
	assert_lte(n, MatchRewards.card_count(c.meta, result, false), "판 카드 25장 안")


# ── 서버 있음: 요청만 보내고, 응답의 프로필로 바뀐다 ─────────────────


func test_server_actions_send_requests_without_local_change() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.profile.cards["cpu"] = 99
	c.profile.diamonds = 100000
	var before := c.profile.to_dict()
	var got := []
	var cb := func(ok: bool, res: Dictionary) -> void: got.append([ok, res])
	var cases := [
		[func() -> void: c.upgrade_unit("cpu", cb), {"op": "unit_upgrade", "unit": "cpu"}],
		[func() -> void: c.level_up_facility("f1", cb), {"op": "facility_up", "facility": "f1"}],
		[func() -> void: c.open_box("normal", 10, cb), {"op": "box_open", "box": "normal", "n": 10}],
		[func() -> void: c.draw_relics(10, cb), {"op": "relic_draw", "n": 10}],
		[func() -> void: c.claim_pass(3, true, cb), {"op": "pass_claim", "tier": 3, "premium": true}],
		[func() -> void: c.buy_daily(2, 20697, cb, 1), {"op": "daily_buy", "slot": 2, "day": 20697, "refresh": 1}],
	]
	var server := Profile.new_from(c.meta)
	var rev := 1
	for k in cases:
		(k[0] as Callable).call()
		assert_eq(c.profile.to_dict(), before, "기기에서 바꾸지 않는다")
		c.advance(0.016)
		var m := _last(conns)
		assert_eq(m["t"], "meta")
		for f: String in k[1]:
			assert_eq(m[f], k[1][f])
		rev += 1
		server.gold = 1000 + rev
		_answer(c, conns, true, server, rev, {"items": [{"kind": "gold", "amount": 3}]})
		before = c.profile.to_dict()
		assert_eq(c.profile.gold, 1000 + rev, "응답의 프로필")
		assert_eq(c.profile.rev, rev)
	assert_eq(got.size(), 6)
	assert_eq(got[2][1]["items"], [{"kind": "gold", "amount": 3}])
	assert_eq(typeof(got[2][1]["items"][0]["amount"]), TYPE_INT, "정수로")


func test_server_offline_reports_failure() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var failed := []
	c.request_failed.connect(func(code: String) -> void: failed.append(code))
	c.open_box("normal", 1, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	conns.back().simulate_close()
	c.advance(0.016)
	assert_eq(got, [[false, {"code": "OFFLINE"}]])
	assert_eq(failed, ["OFFLINE"])


func test_rate_limited_reports_reason() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var failed := []
	c.request_failed.connect(func(code: String) -> void: failed.append(code))
	c.open_box("normal", 1, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	conns.back().push({"t": "error", "code": "RATE_LIMITED"})
	c.advance(0.016)
	assert_eq(got, [[false, {"code": "OFFLINE", "reason": "RATE_LIMITED"}]], "code는 OFFLINE 그대로")
	assert_eq(failed, ["RATE_LIMITED"])


func test_server_start_solo() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.profile.difficulty = 1
	var got := []
	c.start_solo(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "solo_start")
	assert_eq(_last(conns)["difficulty"], 1)
	assert_false(_last(conns).has("tutorial"), "93 §1: 보내지 않는다")
	var cfg := {"seed_value": 777, "difficulty": 1, "solo": true, "facility_bonus": [2, 0], "max_speed": [2, 2], "unit_meta_levels": [{"cpu": 3}, {}]}
	_answer(c, conns, true, Profile.new_from(c.meta), 1, {"match_id": "S1", "config": cfg})
	assert_true(got[0][0])
	assert_eq(got[0][1]["match_id"], "S1")
	var mc: MatchConfig = got[0][1]["config"]
	assert_eq(mc.seed_value, 777)
	assert_false(mc.tutorial, "서버 설정에 없으면 false")
	assert_eq(Array(mc.facility_bonus), [2, 0])


## 342 §2-2: 오늘의 도전 시작 — 인자 없는 daily_start, 답의 config(수정자)·day·free
func test_server_start_daily() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	c.start_daily(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	var sent := _last(conns)
	assert_eq(sent["op"], "daily_start")
	assert_eq(sent.keys().size(), 3, "t·id·op만")
	var cfg := {"seed_value": 99, "difficulty": 0, "solo": true, "facility_bonus": [0, 0], "max_speed": [2, 2],
		"unit_meta_levels": [{"cpu": 6}, {}], "relic_levels": [{}, {}], "tutorial": false, "modifiers": ["rich_start", "fast_waves"]}
	_answer(c, conns, true, Profile.new_from(c.meta), 2,
		{"match_id": "D1", "config": cfg, "day": 20406, "modifiers": ["rich_start", "fast_waves"], "free": true})
	assert_true(got[0][0])
	var res: Dictionary = got[0][1]
	assert_eq(res["match_id"], "D1")
	assert_eq(res["day"], 20406)
	assert_eq(res["free"], true)
	assert_eq(res["modifiers"], ["rich_start", "fast_waves"])
	var mc: MatchConfig = res["config"]
	assert_eq(mc.modifiers, PackedStringArray(["rich_start", "fast_waves"]))
	assert_eq(mc.seed_value, 99)
	c.start_daily(func(ok: bool, res2: Dictionary) -> void: got.append([ok, res2]))
	c.advance(0.016)
	_answer(c, conns, false, Profile.new_from(c.meta), 2, {"code": "NO_WAFERS"})
	assert_eq(got[1], [false, got[1][1]])
	assert_eq(got[1][1]["code"], "NO_WAFERS")


## 342 §2-5: daily_info 답을 daily에 두고 알린다. 서버가 없으면 OFFLINE
func test_server_daily_info() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var changed := [0]
	c.daily_changed.connect(func() -> void: changed[0] += 1)
	c.daily_info()
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "daily_info")
	_answer(c, conns, true, Profile.new_from(c.meta), 1, {"day": 20406, "ends_at_ms": 1763305200000.0,
		"modifiers": ["lucky_slots", "tight_counter"], "levels_by_grade": [6, 5, 5, 4, 2], "free_left": 1, "unlocked": true,
		"me": null, "pending": false, "players": 3, "top": [{"rank": 1, "nick": {"a": 1, "n": 2, "num": 3}, "won": false, "wave": 31}]})
	assert_eq(changed[0], 1)
	assert_eq(c.daily["day"], 20406)
	assert_eq(c.daily["ends_at_ms"], 1763305200000, "정수로")
	assert_eq(c.daily["top"][0]["wave"], 31)
	var local := _ctx()
	var got := []
	local.daily_info(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	local.start_daily(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got, [[false, {"code": "OFFLINE"}], [false, {"code": "OFFLINE"}]])


## 340 §1: 서버와 같은 열림 조건 (튜토리얼 보상, 또는 보상 판 한 번)
func test_daily_unlocked() -> void:
	var c := _ctx()
	c.profile.tutorial_rewarded = false
	c.profile.first_match_day = ""
	assert_false(c.daily_unlocked())
	c.profile.first_match_day = "2026-11-15"
	assert_true(c.daily_unlocked())
	c.profile.first_match_day = ""
	c.profile.tutorial_rewarded = true
	assert_true(c.daily_unlocked())


## 340 §1: 오늘의 도전 판(녹화 설정에 modifiers)은 돌파 보상을 세지 않는다 — 서버와 같은 추정
func test_estimate_has_no_milestones_for_daily() -> void:
	var c := _ctx()
	c.profile.milestone_wave = 0
	var result := {"outcome": SimConst.Outcome.LOSE_COUNTER, "wave_reached": 23, "fast_boss_kills": 0, "difficulty": 0}
	var plain := c.estimate_reward({"config": {"solo": true}}, result, false)
	assert_gt(plain["milestones"].size(), 0, "보통 혼자 판은 돌파")
	var daily := c.estimate_reward({"config": {"solo": true, "modifiers": ["rich_start", "fast_waves"]}}, result, false)
	assert_eq(daily["milestones"], [])
	assert_eq(daily["gold"], plain["gold"], "판 보상은 같다")


func test_server_match_reward_sends_recording_not_result() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	var done := []
	c.match_reward_done.connect(func(id: String, ok: bool, r: Dictionary, _code: String) -> void: done.append([id, ok, r]))
	var result := {"outcome": SimConst.Outcome.WIN, "wave_reached": 30, "fast_boss_kills": 9, "difficulty": 1}
	c.match_reward("M1", {"version": 1, "final_turn": 5}, result, true, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	var m := _last(conns)
	assert_eq(m["op"], "match_result")
	assert_eq(m["match_id"], "M1")
	assert_eq(m["recording"], {"version": 1, "final_turn": 5})
	assert_eq(m["forfeit"], true)
	assert_eq(m["result"], {"outcome": SimConst.Outcome.WIN, "wave_reached": 30, "fast_boss_kills": 9, "units": [[], []]},
		"224 §3-1: 기기 결과를 청구로 (서버가 싼 검사 뒤 바로 지급)")
	var server := Profile.new_from(c.meta)
	server.gold = 777
	_answer(c, conns, true, server, 2, {"reward": {"gold": 40, "xp": 4}})
	assert_eq(got[0][1]["reward"], {"gold": 40, "xp": 4})
	assert_eq(done, [["M1", true, {"gold": 40, "xp": 4}]])
	assert_eq(c.profile.gold, 777)


func test_server_match_reward_without_match_id_fails() -> void:
	var conns := []
	var c := _server_ctx(conns)
	var got := []
	c.match_reward("", {}, {}, false, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got, [[false, {"code": "UNKNOWN_MATCH"}]])


func test_server_double_reward() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	c.double_reward("M1", {"gold": 70, "xp": 5}, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	var m := _last(conns)
	assert_eq([m["op"], m["kind"], m["match_id"]], ["ad_reward", "double_reward", "M1"])
	var cards := [{"kind": "cards", "amount": 2, "unit_id": "silicon"}]
	_answer(c, conns, true, Profile.new_from(c.meta), 2, {"reward": {"gold": 70, "xp": 0, "items": cards}, "items": cards})
	assert_eq(got[0][1]["reward"], {"gold": 70, "xp": 0, "items": cards})
	assert_eq(got[0][1]["items"], cards, "266: 더 받은 카드")


func test_server_purchase_finishes_after_reply() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.purchase_finished.connect(func(id: String, granted: bool, items: Array, _code: String) -> void: fin.append([id, granted, items]))
	var d := c.profile.diamonds
	assert_true(c.purchase("diamonds_s"))
	assert_eq(c.purchase_pending, "diamonds_s", "서버 응답까지 기다린다")
	assert_eq(c.profile.diamonds, d, "기기에서 지급하지 않는다")
	c.advance(0.016)
	var m := _last(conns)
	assert_eq(m["op"], "purchase")
	assert_eq(m["product"], "diamonds_s")
	assert_true(str(m["receipt"]).begins_with("fake:diamonds_s:"))
	assert_eq(fin, [])
	var server := Profile.new_from(c.meta)
	server.diamonds = d + 120
	var got := [{"kind": "diamonds", "amount": 120}]
	_answer(c, conns, true, server, 2, {"items": got})
	assert_eq(c.purchase_pending, "")
	assert_eq(fin, [["diamonds_s", true, got]], "175 리뷰 I-1: 서버가 준 것을 그대로")
	assert_eq(c.profile.diamonds, d + 120)


func test_server_purchase_is_resent_after_disconnect() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.purchase("diamonds_s")
	c.advance(0.016)
	var receipt: String = _last(conns)["receipt"]
	conns.back().simulate_close()
	c.advance(0.016)
	assert_eq(c.purchase_pending, "diamonds_s")
	c.advance(ServerMeta.RETRY_MS / 1000.0 + 0.1)
	assert_eq(_last(conns)["receipt"], receipt, "같은 영수증으로 다시")


func test_server_purchase_refused() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.purchase_finished.connect(func(id: String, granted: bool, items: Array, _code: String) -> void: fin.append([id, granted, items]))
	c.purchase("diamonds_s")
	c.advance(0.016)
	_answer(c, conns, false, Profile.new_from(c.meta), 1, {"code": "RECEIPT_INVALID"})
	assert_eq(fin, [["diamonds_s", false, []]])
	assert_eq(c.purchase_pending, "")


## 215 §3-2: 보낸 결제 요청들
func _purchases(conns: Array) -> Array:
	var out := []
	for fc in conns:
		for m in fc.sent:
			if m.get("t") == "meta" and m.get("op") == "purchase":
				out.append(m)
	return out


func _fin(c: MetaContext) -> Array:
	var fin := []
	c.purchase_finished.connect(func(id: String, granted: bool, _items: Array, code: String) -> void: fin.append([id, granted, code]))
	return fin


## 215 §3-2의 3.: 서버 답에 따라 거래를 끝낸다 / 끝내지 않는다
func test_server_purchase_finishes_transaction_by_reply() -> void:
	var cases := [[true, {}, true, ""], [true, {"dup": true}, true, ""], [false, {"code": "RECEIPT_USED"}, true, "RECEIPT_USED"],
		[false, {"code": "VERIFY_UNAVAILABLE"}, false, "VERIFY_UNAVAILABLE"], [false, {"code": "RECEIPT_INVALID"}, false, "RECEIPT_INVALID"],
		[false, {"code": "DENIED"}, false, "DENIED"]]
	for k in cases:
		var conns := []
		var c := _server_ctx(conns)
		_boot(c, conns)
		var fin := _fin(c)
		var iap := c.iap as FakeIap
		c.purchase("diamonds_s")
		c.advance(0.016)
		var receipt: String = _last(conns)["receipt"]
		_answer(c, conns, k[0], Profile.new_from(c.meta), 2, k[1])
		assert_eq(iap.finished, [receipt] if k[2] else [], str(k))
		assert_eq(fin, [["diamonds_s", k[0], k[3]]], "결제 버튼으로 산 것은 늘 알린다 " + str(k))
		assert_eq(c.purchase_pending, "")


## 215 §3-3: 결제 창 실패 코드는 서버에 가지 않고 그대로 알린다
func test_purchase_failure_code_passed() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := _fin(c)
	var iap := c.iap as FakeIap
	for code in ["CANCELLED", "PENDING", "UNAVAILABLE", "FAILED"]:
		iap.fail_code = code
		iap.fail_next = true
		assert_true(c.purchase("diamonds_s"))
		assert_eq(c.purchase_pending, "")
	c.advance(0.016)
	assert_eq(_purchases(conns), [])
	assert_eq(fin, [["diamonds_s", false, "CANCELLED"], ["diamonds_s", false, "PENDING"], ["diamonds_s", false, "UNAVAILABLE"],
		["diamonds_s", false, "FAILED"]])
	assert_eq(iap.restores, 0)
	# 구글 ALREADY_OWNED: 끝나지 않은 같은 상품을 찾으러 복원
	iap.fail_code = "ALREADY_OWNED"
	iap.fail_next = true
	c.purchase("diamonds_s")
	assert_eq(iap.restores, 1)
	assert_eq(fin.back(), ["diamonds_s", false, "ALREADY_OWNED"])


## 215 §3-2의 4.: 끝나지 않은 거래는 로비가 뜬 뒤 보내고, 같은 영수증은 한 번만
func test_unfinished_sent_after_lobby_ready_once() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := _fin(c)
	var iap := c.iap as FakeIap
	iap.unfinished.emit("ad_free", "fake:ad_free:7")
	iap.unfinished.emit("ad_free", "fake:ad_free:7")
	c.advance(0.016)
	assert_eq(_purchases(conns), [], "로비 전에는 보내지 않는다 (시작 로그인 전 게스트 계정에 들어가지 않게)")
	c.lobby_ready()
	iap.unfinished.emit("ad_free", "fake:ad_free:7") # 보내는 중: 다시 안 보냄
	c.advance(0.016)
	var sent := _purchases(conns)
	assert_eq(sent.size(), 1)
	assert_eq([sent[0]["product"], sent[0]["receipt"]], ["ad_free", "fake:ad_free:7"])
	# 이미 받은 것(dup) = 끝내고 조용히
	_answer(c, conns, true, Profile.new_from(c.meta), 2, {"dup": true})
	assert_eq(iap.finished, ["fake:ad_free:7"])
	assert_eq(fin, [])
	# 새로 받은 것(구매 요청 승인 등) = 알린다
	iap.unfinished.emit("diamonds_s", "fake:diamonds_s:8")
	c.advance(0.016)
	_answer(c, conns, true, Profile.new_from(c.meta), 3, {"items": [{"kind": "diamonds", "amount": 120}]})
	assert_eq(fin, [["diamonds_s", true, ""]])
	# 확인 못 함 = 끝내지 않고 조용히 (다음 시작 때 스토어가 다시 준다)
	iap.unfinished.emit("diamonds_m", "fake:diamonds_m:9")
	c.advance(0.016)
	_answer(c, conns, false, Profile.new_from(c.meta), 3, {"code": "VERIFY_UNAVAILABLE"})
	assert_eq(fin.size(), 1)
	assert_eq(iap.finished, ["fake:ad_free:7", "fake:diamonds_s:8"])
	# 다른 계정 것 = 끝내고 알린다
	iap.unfinished.emit("ad_free", "fake:ad_free:10")
	c.advance(0.016)
	_answer(c, conns, false, Profile.new_from(c.meta), 3, {"code": "RECEIPT_USED"})
	assert_eq(fin.back(), ["ad_free", false, "RECEIPT_USED"])
	assert_eq(iap.finished.back(), "fake:ad_free:10")


## 최종 리뷰 I1: iOS가 방금 산 거래를 끝나지 않은 거래로 먼저 알려도 버튼 대기가 풀리고 한 번만 보낸다
func test_unfinished_before_button_result_clears_pending() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.lobby_ready()
	var fin := _fin(c)
	var iap := c.iap as FakeIap
	iap.hold = true
	assert_true(c.purchase("diamonds_s"))
	iap.unfinished.emit("diamonds_s", "fake:diamonds_s:5")
	iap.purchased.emit("diamonds_s", true, "fake:diamonds_s:5", "")
	c.advance(0.016)
	assert_eq(_purchases(conns).size(), 1, "같은 영수증은 한 번만")
	_answer(c, conns, true, Profile.new_from(c.meta), 2, {"items": [{"kind": "diamonds", "amount": 120}]})
	assert_eq(c.purchase_pending, "", "버튼 대기가 풀린다")
	assert_eq(fin, [["diamonds_s", true, ""]])
	assert_eq(iap.finished, ["fake:diamonds_s:5"])


## 최종 리뷰 M6: 찾은 거래의 "다른 계정" 알림은 한 번만 (iOS 복원은 지난 시즌 패스까지 준다)
func test_receipt_used_from_unfinished_told_once() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.lobby_ready()
	var fin := _fin(c)
	var iap := c.iap as FakeIap
	for r in ["fake:pass_premium:1", "fake:pass_premium:2"]:
		iap.unfinished.emit("pass_premium", r)
		c.advance(0.016)
		_answer(c, conns, false, Profile.new_from(c.meta), 2, {"code": "RECEIPT_USED"})
	assert_eq(fin, [["pass_premium", false, "RECEIPT_USED"]])
	assert_eq(iap.finished, ["fake:pass_premium:1", "fake:pass_premium:2"], "둘 다 끝낸다")


## 215 §3-2의 2.: 기다리는 상품이 아닌데 온 성공(늦게 온 결과)도 버리지 않고 보낸다
func test_late_success_is_submitted() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.lobby_ready()
	var iap := c.iap as FakeIap
	iap.hold = true
	c.purchase("diamonds_s")
	c.purchase_pending = "" # 화면을 오가는 사이 기다림이 풀렸다
	iap.resolve(true)
	c.advance(0.016)
	assert_eq(_purchases(conns).size(), 1)
	assert_eq(_purchases(conns)[0]["product"], "diamonds_s")


## 서버가 없으면 끝나지 않은 거래는 무시, 가짜 지급도 거래를 끝낸다
func test_local_purchase_finishes_and_ignores_unfinished() -> void:
	var c := _ctx()
	var iap := c.iap as FakeIap
	iap.unfinished.emit("diamonds_s", "fake:diamonds_s:1")
	c.lobby_ready()
	assert_eq(c._unfinished, [])
	assert_false(c.restore_purchases(), "가짜 결제는 복원 없음")
	var fin := _fin(c)
	var d := c.profile.diamonds
	c.purchase("diamonds_s")
	assert_eq(c.profile.diamonds, d + 120)
	assert_eq(iap.finished.size(), 1)
	assert_eq(fin, [["diamonds_s", true, ""]])


## 215 §3-1: 싱글톤이 없으면(데스크톱·헤드리스) 서버가 있어도 가짜
func test_for_platform_falls_back_to_fake() -> void:
	assert_true(IapService.for_platform(true) is FakeIap)
	assert_true(IapService.for_platform(false) is FakeIap)
	var conns := []
	assert_true(_server_ctx(conns).iap is FakeIap)


func test_server_ad_reward_granted_by_server() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, items: Array) -> void: fin.append([kind, rewarded, items]))
	var g := c.profile.gold
	assert_true(c.show_ad("gold"))
	assert_eq(c.ad_pending, "gold", "응답까지 기다린다")
	assert_eq(c.profile.gold, g)
	assert_false(c.show_ad("free_box"), "기다리는 동안 다른 광고 없음")
	c.advance(0.016)
	var m := _last(conns)
	assert_eq([m["op"], m["kind"]], ["ad_reward", "gold"])
	assert_false(m.has("match_id"))
	var server := Profile.new_from(c.meta)
	server.gold = g + 200
	_answer(c, conns, true, server, 2, {"items": [{"kind": "gold", "amount": 200}]})
	assert_eq(c.ad_pending, "")
	assert_eq(fin, [["gold", true, [{"kind": "gold", "amount": 200}]]])
	assert_eq(c.profile.gold, g + 200)


func test_server_double_reward_ad_only_notifies() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, items: Array) -> void: fin.append([kind, rewarded, items]))
	var n: int = conns.back().sent.size()
	c.show_ad("double_reward")
	c.advance(0.016)
	assert_eq(fin, [["double_reward", true, []]], "지급은 double_reward()")
	assert_eq(conns.back().sent.size(), n, "광고만으로는 보내지 않는다")


## 339 §7: 다시 도전 광고 kind retry — 하루 제한 없음, 서버 ad_reward·지급 없이 끝만 알린다. 광고 건너뛰기는 광고 없이 바로
func test_retry_ad_only_notifies() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, items: Array) -> void: fin.append([kind, rewarded, items]))
	var g := c.profile.gold
	var counts: Dictionary = c.profile.ads.duplicate(true)
	for i in 5:
		assert_true(c.show_ad("retry"), "하루 제한 없음")
		c.advance(0.016)
	assert_eq(fin.size(), 5)
	assert_eq(fin[0], ["retry", true, []])
	var asked: Array = conns.back().sent.filter(func(m: Dictionary) -> bool: return m.get("op") == "ad_reward")
	assert_eq(asked, [], "서버 ad_reward를 보내지 않는다")
	assert_eq(c.profile.gold, g, "지급 없음")
	assert_eq(c.profile.ads, counts, "하루 횟수를 세지 않는다")
	assert_eq(c.ad_pending, "")
	assert_false(c._ad_nonce.has("retry"), "뒤따르는 요청이 없어 확인 번호를 버린다")
	var ads := c.ads as FakeAds
	assert_eq(str(ads.shown_verifications.back()["custom_data"]).get_slice(".", 0), "retry", "SSV는 kind retry")
	var shown := ads.shown_verifications.size()
	c.profile.ad_free = true
	assert_true(c.show_ad("retry"))
	assert_eq(fin.back(), ["retry", true, []])
	assert_eq(ads.shown_verifications.size(), shown, "광고 건너뛰기: 광고 서비스를 부르지 않는다")
	# 광고를 끝까지 안 봤으면 그대로 알린다 (화면이 까닭을 본다)
	c.profile.ad_free = false
	ads.fail_next = true
	ads.fail_code = AdService.NO_FILL
	assert_true(c.show_ad("retry"))
	assert_eq(fin.back(), ["retry", false, []])
	assert_eq(c.ad_fail_code, AdService.NO_FILL)


## 93 §4: 튜토리얼 보상 — 로컬은 바로, 서버면 tutorial_reward 요청
func test_local_claim_tutorial() -> void:
	var c := _ctx()
	var got := []
	c.claim_tutorial(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_true(got[0][0])
	assert_eq(got[0][1]["items"].size(), 2)
	assert_true(c.profile.tutorial_rewarded)
	c.claim_tutorial(func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[1][0], "두 번째는 거절")


func test_server_claim_tutorial() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.claim_tutorial(func(_ok: bool, _res: Dictionary) -> void: pass)
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "tutorial_reward")


## 179 §4 바뀜 (2026-10-09): 서버가 없으면 메시지 함은 비어 있다 (우편은 서버 운영자 우편뿐)
func test_local_mail_is_empty() -> void:
	var c := _ctx()
	var seen := [0]
	c.mail_changed.connect(func() -> void: seen[0] += 1)
	c.refresh_mail()
	assert_eq(seen[0], 1)
	assert_eq(c.mails, [])
	var got := []
	c.claim_mail("*", func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_false(got[0][0], "받을 것이 없으면 실패")
	assert_eq(got[0][1]["code"], "DENIED")
	assert_eq(c.profile.gold, 500, "재화 그대로")


## 179 §3·4: 서버 요청 모양. 받기 성공이면 그 우편을 목록에서 뺀다
func test_server_mail_list_and_claim() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var seen := [0]
	c.mail_changed.connect(func() -> void: seen[0] += 1)
	c.refresh_mail()
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "mail_list")
	var mails := [{"id": "m2", "title": {"ko": "가"}, "body": {"ko": "나"}, "items": [{"kind": "diamonds", "min": 50, "max": 50}], "at": 5.0, "expires": 0.0},
		{"id": "welcome", "title": {"ko": "다"}, "body": {"ko": "라"}, "items": [], "at": 0.0, "expires": 0.0}]
	var sp := Profile.new_from(c.meta)
	_answer(c, conns, true, sp, 1, {"mails": mails})
	assert_eq(seen[0], 1)
	assert_eq(c.mails.size(), 2)
	assert_eq(typeof(c.mails[0]["at"]), TYPE_INT, "정수로")
	var got := []
	c.claim_mail("m2", func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "mail_claim")
	assert_eq(_last(conns)["mail"], "m2")
	sp.diamonds += 50
	_answer(c, conns, true, sp, 2, {"items": [{"kind": "diamonds", "amount": 50}]})
	assert_true(got[0][0])
	assert_eq(c.mails.map(func(m: Dictionary) -> String: return m["id"]), ["welcome"])
	assert_eq(seen[0], 2)
	c.claim_mail("*", func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	_answer(c, conns, true, sp, 3, {"items": []})
	assert_eq(c.mails, [], "모두 받기면 다 뺀다")
	c.claim_mail("zz", func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	_answer(c, conns, false, sp, 3, {"code": "DENIED"})
	assert_false(got[2][0])
	assert_eq(seen[0], 3, "실패면 목록을 건드리지 않는다")


## 181 §5: 로그인 연결은 서버이고 제공자가 있을 때만
func test_can_link_needs_server_and_provider() -> void:
	var local := _ctx()
	local.social = FakeSocialAuth.new()
	assert_false(local.can_link(), "서버 없음")
	var conns := []
	var c := _server_ctx(conns)
	assert_false(c.can_link(), "기본 SocialAuth는 제공자가 없다")
	c.social = FakeSocialAuth.new()
	assert_true(c.can_link())


## 181 §5: nonce → 로그인 창 → link
func test_link_social_flow() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fake := FakeSocialAuth.new()
	fake.sub = "g-7"
	c.social = fake
	var got := []
	var changed := [0]
	c.account_changed.connect(func() -> void: changed[0] += 1)
	c.link_social("google", func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "nonce")
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n1"})
	c.advance(0.016)
	c.advance(0.016)
	var link := _last(conns)
	assert_eq(link["op"], "link")
	assert_eq(link["provider"], "google")
	assert_eq(link["id_token"], "fake:g-7:n1")
	conns.back().push({"t": "auth_result", "id": link["id"], "ok": true, "linked": ["google"]})
	c.advance(0.016)
	assert_eq(got.size(), 1)
	assert_true(got[0]["ok"])
	assert_eq(c.linked, ["google"])
	assert_eq(changed[0], 1)


func test_link_social_cancelled_and_conflict() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fake := FakeSocialAuth.new()
	fake.cancel = true
	c.social = fake
	var got := []
	c.link_social("apple", func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n1"})
	c.advance(0.016)
	assert_eq(got, [{"ok": false, "code": "CANCELLED", "ticket": ""}], "로그인 창을 닫음")
	fake.cancel = false
	c.link_social("apple", func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n2"})
	c.advance(0.016)
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})
	c.advance(0.016)
	assert_eq(got[1], {"ok": false, "code": "LINKED_ELSEWHERE", "ticket": "tk"})


## 244 §3: 애플이고 인가 코드가 있을 때만 link에 auth_code를 싣는다
func _link_message(provider: String, code: String) -> Dictionary:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fake := FakeSocialAuth.new()
	fake.auth_code = code
	c.social = fake
	c.link_social(provider, func(_res: Dictionary) -> void: pass)
	c.advance(0.016)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n1"})
	c.advance(0.016)
	c.advance(0.016)
	var link := _last(conns)
	assert_eq(link["op"], "link")
	return link


func test_link_apple_sends_auth_code() -> void:
	var link := _link_message("apple", "code-1")
	assert_eq(link["provider"], "apple")
	assert_eq(link["id_token"], "fake:dev:n1")
	assert_eq(link["auth_code"], "code-1")


func test_link_without_auth_code_for_google_or_empty() -> void:
	assert_false(_link_message("google", "code-1").has("auth_code"), "구글은 코드가 있어도 싣지 않는다")
	assert_false(_link_message("apple", "").has("auth_code"), "빈 코드는 싣지 않는다")


## 181 §5: 계정 바꾸기 → 계정 정보 저장, 프로필·우편·연결 상태를 다시 받는다
func test_switch_account_reloads() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var got := []
	c.switch_account("tk", func(ok: bool) -> void: got.append(ok))
	c.advance(0.016)
	var sw := _last(conns)
	assert_eq(sw["op"], "switch")
	assert_eq(sw["ticket"], "tk")
	conns.back().push({"t": "auth_result", "id": sw["id"], "ok": true, "account_id": "ZZZZZZZZZZ", "secret": "s2"})
	c.advance(0.016)
	assert_eq(got, [true])
	assert_eq(c.accounts.creds("ws://test/ws")["account_id"], "ZZZZZZZZZZ")
	var types: Array = conns.back().sent.slice(conns.back().sent.find(sw) + 1).map(
		func(m: Dictionary) -> String: return m["t"] + ":" + str(m.get("op", "")))
	assert_has(types, "profile_get:", "프로필을 다시 받는다")
	var server := Profile.new_from(c.meta)
	server.gold = 9999
	conns.back().push({"t": "profile", "rev": 50, "data": _json(server.to_dict())})
	c.advance(0.016)
	assert_eq(c.profile.gold, 9999, "바꾼 계정의 프로필")


## 최종 리뷰 I2: 판 결과처럼 기다리는 요청이 있으면 계정을 바꾸지 않는다 (보상이 버린 게스트로 가고, 옛 프로필이 새 계정을 덮는다)
func test_switch_refused_while_requests_pending() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.match_reward("M1", {"version": 1, "final_turn": 5}, {"outcome": SimConst.Outcome.WIN, "wave_reached": 3}, false,
		func(_ok: bool, _res: Dictionary) -> void: pass)
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "match_result")
	var got := []
	c.switch_account("tk", func(ok: bool) -> void: got.append(ok))
	c.advance(0.016)
	assert_eq(got, [false])
	var ops: Array = conns.back().sent.map(func(m: Dictionary) -> String: return str(m.get("op", "")))
	assert_does_not_have(ops, "switch")


## 187 §3: 로그인 창 실패 코드는 그대로, 연결 중 다시 부르면 BUSY (nonce를 다시 받지 않는다)
func test_link_social_passes_sign_in_code_and_busy() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var auth := SocialAuth.new()
	c.social = auth
	var got := []
	c.link_social("google", func(res: Dictionary) -> void: got.append(res))
	c.link_social("google", func(res: Dictionary) -> void: got.append(res))
	assert_eq(got, [{"ok": false, "code": "BUSY", "ticket": ""}], "연결 중")
	c.advance(0.016)
	var nonces: Array = conns.back().sent.filter(func(m: Dictionary) -> bool: return m.get("op") == "nonce")
	assert_eq(nonces.size(), 1)
	conns.back().push({"t": "auth_result", "id": _last(conns)["id"], "ok": true, "nonce": "n1"})
	c.advance(0.016)
	assert_eq(got[1], {"ok": false, "code": "SIGN_IN_FAILED", "ticket": ""}, "기본 SocialAuth의 실패 코드")
	c.link_social("google", func(res: Dictionary) -> void: got.append(res))
	c.advance(0.016)
	assert_eq(_last(conns)["op"], "nonce", "끝난 뒤엔 다시 된다")


## 224 §7-1: 결과 창 추정 = 기기 지급과 같은 값 (프로필은 안 바꿈). 오늘 첫 판·협동 카드. 첫 승리 상자는 여부만 (내용은 무작위)
func test_estimate_matches_local_grant() -> void:
	for coop in [false, true]:
		var c := _ctx()
		var result := {"outcome": SimConst.Outcome.WIN, "wave_reached": 50, "fast_boss_kills": 2, "difficulty": 0,
			"units": [["copper"], ["iron"]], "seat": 0}
		var rec := {"config": {"solo": not coop, "tutorial": false}}
		assert_true(c.estimate_reward(rec, result, false)["first_win"], "오늘 첫 승리")
		c.profile.first_win_day = c.day()  # 상자 카드는 무작위라 빼고 판 카드만 견준다
		var g := c.profile.gold
		var est := c.estimate_reward(rec, result, false)
		assert_eq(c.profile.gold, g, "추정은 프로필을 바꾸지 않는다")
		var got := []
		c.match_reward("", rec, result, false, func(_ok: bool, res: Dictionary) -> void: got.append(res["reward"]))
		var r: Dictionary = got[0]
		assert_eq(est["gold"], r["gold"], "coop %s" % coop)
		assert_eq(est["xp"], r["xp"])
		assert_eq(est["bonus_xp"], r["bonus_xp"])
		assert_gt(est["bonus_xp"], 0, "오늘 첫 판")
		assert_eq(est["first_win"], r["first_win"])
		assert_eq(est["cards"], ResultOverlay.card_total(r["items"]))
		assert_eq(est["items"], [])
		after_each()  # 다음 바퀴는 새 프로필로


## 224 §7-3: 보류 답은 ok=false, code HELD
func test_server_match_reward_held_code() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var done := []
	c.match_reward_done.connect(func(id: String, ok: bool, _r: Dictionary, code: String) -> void: done.append([id, ok, code]))
	c.match_reward("M1", {"version": 1, "final_turn": 5}, {"outcome": SimConst.Outcome.WIN, "wave_reached": 50}, false,
		func(_ok: bool, _res: Dictionary) -> void: pass)
	c.advance(0.016)
	_answer(c, conns, false, c.profile, 2, {"code": "HELD"})
	assert_eq(done, [["M1", false, "HELD"]])


## 224 §8: 서버 결제는 영수증을 보낼 때 purchase_verifying, 복원은 조용해지면 restore_finished
func test_purchase_verifying_and_restore_finished() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var ev := []
	c.purchase_verifying.connect(func(id: String) -> void: ev.append(id))
	c.restore_finished.connect(func() -> void: ev.append("restored"))
	assert_true(c.purchase("diamonds_s"))
	assert_eq(ev, ["diamonds_s"])
	c.restoring = true
	c.restore_step(MetaContext.RESTORE_QUIET + 1.0)
	assert_eq(ev, ["diamonds_s"], "보내는 중인 영수증이 있으면 끝나지 않는다")
	assert_true(c.restoring)
	c.restore_step(MetaContext.RESTORE_MAX)
	assert_eq(ev, ["diamonds_s", "restored"], "20초면 끝")
	assert_false(c.restoring)


## 248 §7-4: 혼자 하기 판 노드(응답의 node)를 기억해 판 결과·광고 2배를 그 노드로 보낸다
func test_server_match_requests_go_to_match_node() -> void:
	var conns := []
	var c := _server_ctx(conns)
	c.advance(0.016)
	conns.back().push({"t": "welcome", "node": "n1"})
	conns.back().push({"t": "profile", "rev": 1, "data": _json(Profile.new_from(c.meta).to_dict())})
	c.advance(0.016)
	c.start_solo(func(_ok: bool, _res: Dictionary) -> void: pass)
	c.advance(0.016)
	var cfg := {"seed_value": 7, "difficulty": 0, "solo": true, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}
	_answer(c, conns, true, Profile.new_from(c.meta), 2, {"match_id": "S1", "config": cfg})
	assert_eq(c.match_node("S1"), "n1", "응답에 node가 없으면 연결의 노드")
	c.note_match_node("C1", "n2")
	c.match_reward("C1", {"version": 1}, {"outcome": SimConst.Outcome.WIN, "wave_reached": 3}, false,
		func(_ok: bool, _res: Dictionary) -> void: pass)
	c.advance(0.016)
	assert_eq(conns.back().url, "ws://test/ws/n/n2", "판 노드로 연결을 바꾼다")
	assert_eq(_last(conns)["op"], "match_result")
	_answer(c, conns, true, Profile.new_from(c.meta), 3, {"reward": {"gold": 1, "xp": 1}})
	c.double_reward("C1", {"gold": 1, "xp": 1}, func(_ok: bool, _res: Dictionary) -> void: pass)
	c.advance(0.016)
	assert_eq(conns.back().url, "ws://test/ws/n/n2")
	assert_eq(_last(conns)["op"], "ad_reward")


func test_match_nodes_are_bounded() -> void:
	var c := _ctx()
	for i in MetaContext.MATCH_NODES_MAX + 3:
		c.note_match_node("M%d" % i, "n1")
	assert_eq(c.match_node("M0"), "", "오래된 것은 잊는다")
	assert_eq(c.match_node("M%d" % (MetaContext.MATCH_NODES_MAX + 2)), "n1")
	c.note_match_node("X", "")
	assert_eq(c.match_node("X"), "")


# ── 264: 진짜 광고 — 쓸 수 있나·확인 번호·실패 까닭·AD_PENDING·기록 ─────────────

func test_ad_unusable_blocks_show_ad() -> void:
	var c := _ctx()
	var ads := c.ads as FakeAds
	ads.unavailable = true
	assert_false(c.ad_usable())
	assert_false(c.show_ad("gold"), "광고를 쓸 수 없는 빌드")
	assert_eq(c.ad_pending, "")
	assert_eq(ads.shown_verifications.size(), 0)
	c.profile.ad_free = true
	assert_true(c.ad_usable(), "광고 건너뛰기는 광고를 보지 않는다")
	assert_true(c.show_ad("gold"))
	assert_eq(ads.shown_verifications.size(), 0, "광고 서비스를 부르지 않는다")


func test_show_ad_carries_nonce() -> void:
	var c := _ctx()
	var ads := c.ads as FakeAds
	assert_true(c.show_ad("gold"))
	var v: Dictionary = ads.shown_verifications[0]
	assert_eq(v["user_id"], "", "서버 없음 = 계정 없음")
	var parts: PackedStringArray = str(v["custom_data"]).split(".")
	assert_eq(parts[0], "gold")
	assert_eq(parts[1].length(), 32)
	assert_true(parts[1].is_valid_hex_number(), "16바이트 난수 16진수")
	c.show_ad("gold")
	assert_ne(ads.shown_verifications[1]["custom_data"], v["custom_data"], "광고마다 새 번호")


func test_ad_fail_code_and_text() -> void:
	var c := _ctx()
	var ads := c.ads as FakeAds
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, _items: Array) -> void: fin.append([kind, rewarded]))
	ads.fail_next = true
	ads.fail_code = AdService.NO_FILL
	c.show_ad("gold")
	assert_eq(fin, [["gold", false]])
	assert_eq([c.ad_fail_code, c.ad_fail_text()], [AdService.NO_FILL, "AD_LOAD_FAILED"])
	for pair in [[AdService.TIMEOUT, "AD_LOAD_FAILED"], [AdService.FAILED, "AD_LOAD_FAILED"],
			[AdService.UNAVAILABLE, "AD_UNAVAILABLE"], [AdService.CANCELLED, "AD_NOT_FINISHED"],
			[MetaContext.AD_UNVERIFIED_CODE, "AD_CHECK_FAILED"]]:
		c.ad_fail_code = pair[0]
		assert_eq(c.ad_fail_text(), pair[1], pair[0])
	c.show_ad("gold")
	assert_eq(c.ad_fail_code, "", "성공하면 비운다")


func test_ad_loading_forwarded() -> void:
	var c := _ctx()
	var ads := c.ads as FakeAds
	ads.hold = true
	ads.emit_loading = true
	var got := []
	c.ad_loading.connect(func(on: bool) -> void: got.append(on))
	c.show_ad("gold")
	ads.cancel_load()
	assert_eq(got, [true, false])
	assert_eq([c.ad_pending, c.ad_fail_code], ["", AdService.CANCELLED])


func test_server_ad_reward_sends_nonce_and_tracks() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var ads := c.ads as FakeAds
	assert_true(c.show_ad("gold"))
	c.advance(0.016)
	var m := _last(conns)
	var v: Dictionary = ads.shown_verifications[0]
	assert_eq(v["user_id"], c.account_id())
	assert_eq(str(v["custom_data"]), "gold." + str(m["nonce"]), "광고에 실은 번호를 서버에 보낸다")
	var events: Array = c.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "ad")
	assert_eq(events.size(), 1)
	assert_eq([events[0]["k"], events[0]["k2"]], ["gold", "rewarded"])
	ads.fail_next = true
	ads.fail_code = AdService.TIMEOUT
	_answer(c, conns, true, Profile.new_from(c.meta), 2, {"items": []})
	var n: int = conns.back().sent.size()
	c.show_ad("gold")
	c.advance(0.016)
	assert_eq(conns.back().sent.size(), n, "못 봤으면 보내지 않는다")
	events = c.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "ad")
	assert_eq(events[1]["k2"], "timeout")


func test_server_ad_free_sends_no_nonce() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	c.profile.ad_free = true
	c.show_ad("wafers")
	c.advance(0.016)
	var m := _last(conns)
	assert_eq(m["kind"], "wafers")
	assert_false(m.has("nonce"))
	var events: Array = c.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == "ad")
	assert_eq(events[0]["k2"], "skip")


## 264 §4-4: AD_PENDING이면 2초마다 같은 번호로 다시, 5번까지. 끝내 안 되면 "광고 확인이 늦어요"
func test_server_ad_pending_retries_then_fails() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, _items: Array) -> void: fin.append([kind, rewarded]))
	c.show_ad("gold")
	c.advance(0.016)
	var nonce: String = _last(conns)["nonce"]
	for i in MetaContext.AD_PENDING_TRIES:
		var n: int = conns.back().sent.size()
		_answer(c, conns, false, Profile.new_from(c.meta), 1, {"code": "AD_PENDING"})
		c.advance(1.0)
		assert_eq(conns.back().sent.size(), n, "2초 전에는 다시 보내지 않는다")
		c.advance(1.1)
		c.advance(0.016)
		assert_eq(_last(conns)["nonce"], nonce, "같은 번호로 다시")
		assert_eq(c.ad_pending, "gold", "기다리는 동안 다른 광고 없음")
	_answer(c, conns, false, Profile.new_from(c.meta), 1, {"code": "AD_PENDING"})
	assert_eq(fin, [["gold", false]])
	assert_eq([c.ad_pending, c.ad_fail_code, c.ad_fail_text()], ["", MetaContext.AD_UNVERIFIED_CODE, "AD_CHECK_FAILED"])


## 321 §1-1: 서버가 DENIED·OFFLINE으로 거절하면 받은 것 없음 + 안내 (빈 보상 창 아님)
func test_server_ad_refused_is_not_rewarded() -> void:
	for pair in [[{"code": "DENIED"}, MetaContext.AD_SERVER_CODE, "AD_UNAVAILABLE"],
			[{"code": "OFFLINE"}, MetaContext.AD_OFFLINE_CODE, "SERVER_UNREACHABLE"],
			[{"code": "OFFLINE", "reason": "RATE_LIMITED"}, MetaContext.AD_RATE_LIMITED_CODE, "RATE_LIMITED"]]:
		var conns := []
		var c := _server_ctx(conns)
		_boot(c, conns)
		var fin := []
		c.ad_finished.connect(func(kind: String, rewarded: bool, items: Array) -> void: fin.append([kind, rewarded, items]))
		c.show_ad("free_box")
		c.advance(0.016)
		_answer(c, conns, false, Profile.new_from(c.meta), 1, pair[0])
		assert_eq(fin, [["free_box", false, []]], str(pair[0]))
		assert_eq([c.ad_pending, c.ad_fail_code, c.ad_fail_text()], ["", pair[1], pair[2]], str(pair[0]))


func test_server_ad_pending_then_granted() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, items: Array) -> void: fin.append([kind, rewarded, items]))
	c.show_ad("gold")
	c.advance(0.016)
	_answer(c, conns, false, Profile.new_from(c.meta), 1, {"code": "AD_PENDING"})
	c.advance(2.1)
	c.advance(0.016)
	_answer(c, conns, true, Profile.new_from(c.meta), 2, {"items": [{"kind": "gold", "amount": 200}]})
	assert_eq(fin, [["gold", true, [{"kind": "gold", "amount": 200}]]])


func test_server_double_reward_sends_nonce() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var ads := c.ads as FakeAds
	c.show_ad("double_reward")
	var got := []
	c.double_reward("M1", {"gold": 70, "xp": 5}, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	c.advance(0.016)
	var m := _last(conns)
	assert_eq(str(ads.shown_verifications[0]["custom_data"]), "double_reward." + str(m["nonce"]))
	_answer(c, conns, false, Profile.new_from(c.meta), 1, {"code": "AD_USED"})
	assert_eq(got[0][0], false)
	assert_eq(c.ad_fail_code, MetaContext.AD_UNVERIFIED_CODE)


func test_server_refresh_by_ad_sends_nonce_free_does_not() -> void:
	var conns := []
	var c := _server_ctx(conns)
	_boot(c, conns)
	var today := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var cb := func(_ok: bool, _res: Dictionary) -> void: pass
	c.refresh_daily(today, 0, cb)
	c.advance(0.016)
	assert_false(_last(conns).has("nonce"), "무료 차례")
	var server := Profile.new_from(c.meta)
	server.daily = {"day": c.day(), "bought": [], "refresh": 1}
	_answer(c, conns, true, server, 2)
	var fin := []
	c.ad_finished.connect(func(kind: String, rewarded: bool, _items: Array) -> void: fin.append([kind, rewarded]))
	c.refresh_daily(today, 1, cb)
	c.advance(0.016)
	var m := _last(conns)
	assert_eq(str((c.ads as FakeAds).shown_verifications[0]["custom_data"]), DailyShop.AD_KIND + "." + str(m["nonce"]))
	_answer(c, conns, false, server, 2, {"code": "AD_UNVERIFIED"})
	assert_eq(fin, [[DailyShop.AD_KIND, false]], "서버 확인 거절은 안내가 뜨게 끝나지 않은 광고로")
	assert_eq(c.ad_fail_text(), "AD_CHECK_FAILED")


# ── 닉네임 (272 §4-2·§4-3) ─────────────────────────


func test_no_server_fills_nickname_and_saves() -> void:
	var c := _ctx()
	assert_true(Nickname.valid(c.profile.nickname), "처음에 무작위 닉네임")
	assert_eq(c.profile.rev, 0, "rev는 올리지 않는다")
	var again := _ctx()
	assert_eq(again.profile.nickname, c.profile.nickname, "기기에 저장, 다음엔 그대로")
	assert_false(again.guest_has_progress(), "닉네임은 진행이 아니다 (201 §2)")


func test_local_set_nickname() -> void:
	var c := _ctx()
	var num: int = c.profile.nickname["num"]
	var got := []
	c.set_nickname(5, 6, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got[0][0], true)
	assert_eq(c.profile.nickname, {"a": 5, "n": 6, "num": num}, "번호는 그대로")
	assert_eq(_ctx().profile.nickname["a"], 5, "저장")
	c.set_nickname(Nickname.adj_count(), 0, func(ok: bool, res: Dictionary) -> void: got.append([ok, res]))
	assert_eq(got[1][0], false)
	assert_eq(got[1][1]["code"], "DENIED")
	assert_eq(c.profile.nickname["a"], 5, "범위 밖이면 그대로")


func test_server_set_nickname_sends_meta_and_adopts() -> void:
	var conns := []
	var c := _server_ctx(conns)
	var server := Profile.new_from(c.meta)
	server.nickname = {"a": 1, "n": 1, "num": 77}
	_boot(c, conns, server)
	assert_eq(c.profile.nickname, {"a": 1, "n": 1, "num": 77}, "서버 값으로 바뀐다")
	var got := []
	c.set_nickname(2, 3, func(ok: bool, _res: Dictionary) -> void: got.append(ok))
	c.advance(0.016)
	var m := _last(conns)
	assert_eq(m["t"], "meta")
	assert_eq(m["op"], "nickname")
	assert_eq([m["adj"], m["noun"]], [2, 3])
	server.nickname = {"a": 2, "n": 3, "num": 77}
	_answer(c, conns, true, server, 2)
	assert_eq(got, [true])
	assert_eq(c.profile.nickname, {"a": 2, "n": 3, "num": 77})


## 335 §1: 서버가 없으면 기기가 돌파 보상을 지급한다 — 처음 깬 단계마다 한 번, 2배에는 안 들고, 튜토리얼 판은 뺀다
func test_local_match_reward_grants_milestones() -> void:
	var c := _ctx()
	var d0 := c.profile.diamonds
	var result := {"outcome": SimConst.Outcome.LOSE_COUNTER, "wave_reached": 12, "fast_boss_kills": 0, "difficulty": 0,
		"units": [[], []], "seat": 0}
	var tut := []
	c.match_reward("", {"config": {"solo": true, "tutorial": true}}, result, false, func(_ok: bool, res: Dictionary) -> void: tut.append(res))
	assert_eq(tut[0]["reward"]["milestones"], [], "튜토리얼 판")
	assert_eq(c.profile.milestone_wave, 0)
	assert_eq(c.estimate_reward({"config": {"solo": true, "tutorial": true}}, result, false)["milestones"], [])
	var est := c.estimate_reward({"config": {"solo": true}}, result, false)
	assert_eq(est["milestones"], [5, 10], "추정 = 지급")
	assert_eq(est["cleared"], 11)
	var got := []
	c.match_reward("", {"config": {"solo": true}}, result, false, func(_ok: bool, res: Dictionary) -> void: got.append(res))
	var r: Dictionary = got[0]["reward"]
	assert_eq(r["milestones"], [5, 10])
	assert_eq(c.profile.milestone_wave, 10)
	assert_eq(c.profile.diamonds, d0 + 60)
	var legend := 0
	for it: Dictionary in r["items"]:
		if it.get("milestone", 0) == 10 and it["kind"] == "cards":
			assert_eq(c.defs.unit_by_id[it["unit_id"]].grade, 4)
			assert_eq(c.profile.card_count(it["unit_id"]), int(it["amount"]))
			legend += int(it["amount"])
	assert_eq(legend, 1)
	for it: Dictionary in r["double_cards"]:
		assert_false(it.has("milestone"), "2배 카드에 돌파 항목 없음")
	assert_eq(c.store.load_profile(c.meta).milestone_wave, 10, "저장")
	c.match_reward("", {"config": {"solo": true}}, result, false, func(_ok: bool, res: Dictionary) -> void: got.append(res))
	assert_eq(got[1]["reward"]["milestones"], [], "같은 곳까지 다시")
	assert_eq(c.profile.diamonds, d0 + 60)
