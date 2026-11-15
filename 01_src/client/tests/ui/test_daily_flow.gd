extends GutTest
## 구현사항 340 §6·342 §6 (2부): 오늘의 도전 화면 흐름 — 전투 탭 버튼, 오늘의 도전 창, 판 띠·트로피 칩, 결과 줄.
## 가짜 서버 연결 (test_retry_flow와 같은 꼴)

const PATH := "user://test_daily_flow_profile.json"
const URL := "ws://test:8080/ws"
## 2026-09-01 00:00 UTC. ctx.now() = E + 3600 → KST 날짜 번호 20697, 다음 KST 0시까지 14시간
const E := 1788220800
const DAY := 20697
const ENDS_MS := (20698 * 86400 - 32400) * 1000
const SOLO_CONFIG := {"seed_value": 4321, "difficulty": 0, "solo": true, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}
const MODS := ["fat_bounty", "tough_enemies"]

var app: App
var conns: Array = []
var mc: FakeServerConnection


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## 서버 모드 로비. unlocked = 튜토리얼 보상을 받은 계정 (오늘의 도전이 열림)
func _app(unlocked := true) -> void:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["coach_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	c.profile.tutorial_rewarded = unlocked
	c.profile.nickname = {"a": 1, "n": 2, "num": 777}
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray(["--server=" + URL]))
	(app.current as TitleScreen).tap()
	app.ctx.advance(0.016)
	mc = conns.back()
	mc.push({"t": "profile", "rev": 1, "data": _json(app.ctx.profile.to_dict())})
	app.ctx.advance(0.016)


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


func _ops(op: String) -> Array:
	return mc.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta" and m["op"] == op)


## 마지막 op 요청에 답한다
func _reply(op: String, ok: bool, extra: Dictionary) -> void:
	var m := {"t": "meta_result", "id": _ops(op).back()["id"], "ok": ok, "rev": app.ctx.profile.rev + 1,
		"data": app.ctx.profile.to_dict()}
	m.merge(extra)
	mc.push(_json(m))
	app.ctx.advance(0.016)


## daily_info 답. n = 순위표 줄 수, me = 내 기록 (null이면 없음)
static func _info(n: int = 3, me: Variant = null, extra: Dictionary = {}) -> Dictionary:
	var top := []
	for i in n:
		var r := {"rank": i + 1, "nick": {"a": i % 3, "n": i % 4, "num": 100 + i}, "won": i == 0, "wave": 40 - i}
		if me is Dictionary and int(me["rank"]) == i + 1:
			r["me"] = true
		top.append(r)
	var d := {"day": DAY, "ends_at_ms": ENDS_MS, "modifiers": MODS, "levels_by_grade": [6, 5, 5, 4, 2], "free_left": 1,
		"unlocked": true, "me": me, "pending": false, "players": maxi(n, int(me["rank"]) if me is Dictionary else 0), "top": top}
	d.merge(extra, true)
	return d


func _lobby() -> LobbyScreen:
	return app.current as LobbyScreen


func _events(n: String) -> Array:
	var tl := app.ctx.telemetry
	return (tl._inflight + tl._queue).filter(func(e: Dictionary) -> bool: return e["n"] == n)


# ---- 전투 탭 버튼 ----

func test_button_hidden_without_server_or_unlock() -> void:
	# 서버 없음: 늘 숨김, 아래 묶음은 전 자리 (친구 버튼 아래 = 탭 아래 − 20)
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, RandomNumberGenerator.new())
	c.profile.tutorial_rewarded = true
	var b := BattleTab.new()
	b.setup(c)
	add_child_autofree(b)
	assert_false(b.daily_button.visible, "서버 없음")
	assert_eq(b.friend_button.position.y + b.friend_button.size.y, b.size.y - 20)
	# 서버지만 튜토리얼 전: 숨김, daily_info도 묻지 않는다
	_app(false)
	assert_false(_lobby().battle_tab.daily_button.visible, "열리지 않은 계정")
	assert_eq(_ops("daily_info").size(), 0)


func test_button_shows_status_and_free_dot() -> void:
	_app()
	var t := _lobby().battle_tab
	assert_true(t.daily_button.visible)
	assert_eq(_ops("daily_info").size(), 1, "로비를 열 때 한 번")
	assert_false(t.daily_tag.visible, "답 전에는 오른쪽 글자 없음")
	_reply("daily_info", true, _info())
	assert_eq(t.daily_tag_label.text, tr("DAILY_FREE_RUN"))
	assert_true(t.daily_dot.visible, "무료 판 빨간 점")
	# 아래 묶음: 오늘의 도전 버튼이 맨 아래, 랜덤·친구 줄은 그 위 20, 시작 버튼·돌파 알약도 그만큼 위
	var h := t.size.y
	assert_eq(t.daily_button.position.y + t.daily_button.size.y, h - 20)
	assert_eq(t.random_button.position.y + t.random_button.size.y, t.daily_button.position.y - BattleTab.DAILY_GAP)
	assert_eq(t.solo_button.position.y, h - BattleTab.SOLO_FROM_BOTTOM - BattleTab.DAILY_H - BattleTab.DAILY_GAP)
	assert_lt(t.fab_sign.position.y + t.fab_sign.size.y, t.milestone_button.position.y, "간판이 돌파 알약 위")
	# 기록이 있으면 "N웨이브 · M위", 무료를 썼으면 점 없음
	app.ctx.profile.daily_free_day = DAY
	_reply_info_again(_info(30, {"won": false, "wave": 27, "rank": 12}))
	assert_eq(t.daily_tag_label.text, tr("DAILY_STATUS").format({"w": 27, "r": 12}))
	assert_false(t.daily_dot.visible)
	# 글자 칸이 상태 알약과 겹치지 않는다
	var p := (t.daily_button as UiButton).layout_parts()
	var fs: int = p["font_size"]
	var tw := t.daily_button.get_theme_font("font").get_string_size(t.daily_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	assert_lte(p["text_pos"].x + tw, t.daily_tag.position.x, "글자가 알약 왼쪽에서 끝남")


## 로비 밖에서 정보를 다시 받는 길 (ctx.daily_info)
func _reply_info_again(info: Dictionary) -> void:
	app.ctx.daily_info()
	app.ctx.advance(0.016)
	_reply("daily_info", true, info)


func test_lobby_query_failure_is_quiet() -> void:
	_app()
	_reply("daily_info", false, {"code": "UNAVAILABLE"})
	var l := _lobby()
	assert_false(l.toast.visible, "조용히")
	assert_true(l.battle_tab.daily_button.visible, "버튼은 그대로")
	assert_false(l.battle_tab.daily_tag.visible)


# ---- 오늘의 도전 창 ----

func test_overlay_requery_board_and_start() -> void:
	_app()
	_reply("daily_info", true, _info())
	var l := _lobby()
	var o := l.daily_overlay
	l.battle_tab.daily_button.pressed.emit()
	app.ctx.advance(0.016)
	assert_true(o.visible)
	assert_eq(_ops("daily_info").size(), 2, "열 때마다 다시 묻는다")
	assert_true(o.go_button.disabled, "기다리는 동안 도전 끔")
	assert_eq(_events("daily").map(func(e: Dictionary) -> String: return e["k"]), ["open"])
	# 내 줄이 3위, 1위는 이겼다(왕관), 1~3위 메달
	_reply("daily_info", true, _info(60, {"won": false, "wave": 38, "rank": 3}))
	assert_false(o.go_button.disabled)
	assert_eq(o.board_box.get_child_count(), DailyModel.TOP, "위 50줄만")
	var first := o.board_box.get_child(0)
	assert_true((first.get_node("Crown") as Control).visible, "이긴 줄 왕관")
	assert_true((first.get_node("Medal") as Control).visible, "1위 메달")
	assert_false((o.board_box.get_child(3).get_node("Medal") as Control).visible, "4위는 메달 없음")
	var mine := o.board_box.get_child(2) as Panel
	assert_eq((mine.get_theme_stylebox("panel") as StyleBoxFlat).bg_color, DailyOverlay.MY_BG, "내 줄 노랑")
	assert_false(o.extra_row.visible, "50위 안이면 맨 아래 줄 없음")
	assert_eq(o.me_label.text, tr("DAILY_ME").format({"w": 38, "r": 3, "p": 60}))
	assert_eq(o.date_label.text, DailyModel.date_text(DAY))
	assert_eq(o.time_label.text, tr("DAILY_TIME_LEFT").format({"t": "14:00:00"}))
	assert_eq(o.mod_names[0].text, tr("DAILY_MOD_FAT_BOUNTY"))
	assert_eq(o.mod_names[1].text, tr("DAILY_MOD_TOUGH_ENEMIES"))
	assert_eq(o.level_labels.map(func(x: Label) -> String: return x.text), ["Lv6", "Lv5", "Lv5", "Lv4", "Lv2"])
	assert_eq(o.price_label.text, tr("DAILY_FREE"), "무료 판")
	# 도전! → 창 닫힘, daily_start → 판
	o.go_button.pressed.emit()
	app.ctx.advance(0.016)
	assert_false(o.visible)
	assert_eq(_ops("daily_start").size(), 1)
	var cfg := SOLO_CONFIG.duplicate(true)
	cfg["modifiers"] = MODS
	_reply("daily_start", true, {"match_id": "D1", "config": cfg, "day": DAY, "modifiers": MODS, "free": true})
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_eq(s.daily["day"], DAY)
	# 첫 웨이브: 오늘의 도전 띠 (팹 방어 시작 띠 대신), 벽 줄 트로피 칩
	for i in 30:
		if s.daily_banner.visible:
			break
		s.step(0.05)
	assert_true(s.daily_banner.visible, "오늘의 도전 띠")
	assert_false(s.start_banner.visible, "팹 방어 시작 띠 대신")
	assert_eq(s.daily_banner.text_label.text, tr("DAILY_BANNER"))
	assert_eq(s.daily_banner.rules_label.text, tr("DAILY_MOD_FAT_BOUNTY") + "  ·  " + tr("DAILY_MOD_TOUGH_ENEMIES"))
	assert_not_null(s.daily_chip)
	assert_true(s.daily_chip.visible)
	assert_null(s.partner_pill, "혼자 판 — 동료 이름표 없음")
	s.daily_chip.button.pressed.emit()
	assert_true(s.daily_chip.tip.visible, "누르면 규칙 말풍선")
	assert_eq(s.daily_chip.tip_descs[1].text, tr("DAILY_MOD_TOUGH_ENEMIES_DESC"))
	s.step(DailyBanner.SECONDS + 0.1)
	assert_false(s.daily_banner.visible, "3초 뒤 사라짐")
	s.step(DailyChip.TIP_SECONDS)
	assert_false(s.daily_chip.tip.visible, "말풍선도 저절로 닫힘")
	# 판 끝: 결과 맨 위 오늘의 도전 줄. 알던 내 기록(38웨이브)보다 낮아 "최고 기록!"은 없다
	s.submit(Cmd.make(Cmd.SET_SPEED, 0, -1, 2))
	for i in 1000:
		if s.session.sim.state.outcome != SimConst.Outcome.NONE:
			break
		s.step(0.2)
	var r := s.result_overlay
	assert_true(r.visible)
	assert_null(s.retry_keeper, "다시 도전 없음")
	assert_false(s.retry_overlay.visible)
	var w := s.session.sim.state.wave.number
	assert_true(r.daily_label.visible)
	assert_eq(r.daily_label.text, tr("DAILY_RESULT_LINE").format({"w": w}))
	assert_false(r.team_label.visible, "혼자 줄 대신")
	assert_false(r.best_stamp.visible, "오늘 알던 기록(38웨이브)보다 낮다")
	assert_false(r.milestone_row.visible, "돌파 칸 없음")
	assert_true(r.daily_row.visible)
	assert_eq(r.daily_hint.text, tr("DAILY_RANK_HINT"))
	assert_eq(r.daily_rules.text, DailyModel.rules_line(MODS))
	# 보상 답이 와서 다시 그려도 돌파 칸은 숨은 채
	r.show_reward(s.reward_model)
	assert_false(r.milestone_row.visible)
	assert_true(r.daily_row.visible)


func test_best_stamp_on_first_record_and_reset_for_normal_match() -> void:
	_app()
	_reply("daily_info", true, _info())
	app.start_match("daily")
	app.ctx.advance(0.016)
	var cfg := SOLO_CONFIG.duplicate(true)
	cfg["modifiers"] = MODS
	_reply("daily_start", true, {"match_id": "D1", "config": cfg, "day": DAY, "modifiers": MODS, "free": true})
	var s := app.current as MatchScreen
	s.submit(Cmd.make(Cmd.SET_SPEED, 0, -1, 2))
	for i in 1000:
		if s.session.sim.state.outcome != SimConst.Outcome.NONE:
			break
		s.step(0.2)
	assert_true(s.result_overlay.best_stamp.visible, "오늘 첫 기록 = 최고 기록")
	var w := s.session.sim.state.wave.number
	assert_eq(app.ctx.daily_best(DAY), {"won": false, "wave": w}, "이 앱에서 끝낸 판을 기억")
	# 결과 창을 다시 그려도 한 번만 센다 (같은 기록이 자기를 넘지 못해 도장이 꺼지지 않게)
	s._show_result()
	assert_true(s.result_overlay.best_stamp.visible)
	# 보통 판 결과는 오늘의 도전 줄이 없다
	s.result_overlay.show_outcome(s.session.sim.state, 0, true)
	assert_false(s.result_overlay.daily_label.visible)
	assert_false(s.result_overlay.best_stamp.visible)
	assert_false(s.result_overlay.daily_row.visible)


## 리뷰: 포기 판도 순위에 세므로 "최고 기록!" 비교에 남긴다 (340 §11-24) — 결과 창이 없는 길
func test_forfeit_counts_for_best_compare() -> void:
	_app()
	_reply("daily_info", true, _info())
	app.start_match("daily")
	app.ctx.advance(0.016)
	var cfg := SOLO_CONFIG.duplicate(true)
	cfg["modifiers"] = MODS
	_reply("daily_start", true, {"match_id": "D1", "config": cfg, "day": DAY, "modifiers": MODS, "free": true})
	var s := app.current as MatchScreen
	for i in 50:
		s.step(0.2)
	var w := s.session.sim.state.wave.number
	s._do_leave(true)
	assert_eq(app.ctx.daily_best(DAY), {"won": false, "wave": w}, "포기한 판의 웨이브를 기억")


func test_wafers_short_opens_wafer_window() -> void:
	_app()
	var p := app.ctx.profile
	p.daily_free_day = DAY
	p.wafers = 0
	p.wafer_at = app.ctx.now()
	_reply("daily_info", true, _info())
	var l := _lobby()
	l.battle_tab.daily_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply("daily_info", true, _info())
	var o := l.daily_overlay
	assert_true(o.price_icon.visible, "웨이퍼 값")
	assert_eq(o.price_label.text, str(Wafers.cost(app.ctx.meta)))
	o.go_button.pressed.emit()
	app.ctx.advance(0.016)
	assert_true(l.wafer_overlay.visible, "충전 창")
	assert_true(o.visible, "오늘의 도전 창은 그 아래 그대로")
	assert_gt(l.wafer_overlay.get_index(), o.get_index(), "충전 창이 위")
	assert_eq(_ops("daily_start").size(), 0)


func test_overlay_failure_toasts_and_closes() -> void:
	_app()
	_reply("daily_info", true, _info())
	var l := _lobby()
	l.battle_tab.daily_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply("daily_info", false, {"code": "UNAVAILABLE"})
	assert_false(l.daily_overlay.visible, "닫힘")
	assert_true(l.toast.visible)
	assert_eq(l.toast.text_label.text, tr("DAILY_LOAD_FAILED"))


func test_overlay_requeries_at_day_end() -> void:
	_app()
	_reply("daily_info", true, _info(3, null, {"ends_at_ms": (E + 3600 + 2) * 1000}))
	var l := _lobby()
	l.battle_tab.daily_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply("daily_info", true, _info(3, null, {"ends_at_ms": (E + 3600 + 2) * 1000}))
	assert_eq(_ops("daily_info").size(), 2)
	l.step(1.0)
	assert_eq(l.daily_overlay.time_label.text, tr("DAILY_TIME_LEFT").format({"t": "00:00:02"}))
	# 시계가 끝을 넘으면 한 번 다시 묻는다 (같은 끝으로 거듭 묻지 않는다)
	app.ctx.clock = func() -> int: return E + 3600 + 5
	l.step(1.0)
	app.ctx.advance(0.016)
	assert_eq(_ops("daily_info").size(), 3, "새 날 → 다시 묻기")
	_reply("daily_info", true, _info(3, null, {"ends_at_ms": (E + 3600 + 2) * 1000}))
	l.step(1.0)
	l.step(1.0)
	app.ctx.advance(0.016)
	assert_eq(_ops("daily_info").size(), 3)


func test_start_denied_shows_locked_text() -> void:
	_app()
	_reply("daily_info", true, _info())
	app.start_match("daily")
	app.ctx.advance(0.016)
	_reply("daily_start", false, {"code": "DENIED"})
	var l := _lobby()
	assert_not_null(l, "로비 그대로")
	assert_eq(l.toast.text_label.text, tr("DAILY_LOCKED"))


func test_start_other_error_shows_unreachable() -> void:
	_app()
	_reply("daily_info", true, _info())
	app.start_match("daily")
	app.ctx.advance(0.016)
	_reply("daily_start", false, {"code": "UNAVAILABLE"})
	assert_eq(_lobby().toast.text_label.text, tr("SERVER_UNREACHABLE"))


func test_account_switch_clears_and_requeries() -> void:
	_app()
	_reply("daily_info", true, _info(3, {"won": false, "wave": 20, "rank": 2}))
	var t := _lobby().battle_tab
	assert_eq(t.daily_tag_label.text, tr("DAILY_STATUS").format({"w": 20, "r": 2}))
	app.ctx.daily = {}
	app.ctx.daily_changed.emit()
	app.ctx.advance(0.016)
	assert_false(t.daily_tag.visible, "다른 계정 — 글자 비움")
	assert_eq(_ops("daily_info").size(), 2, "새 계정 것으로 다시 묻는다")


# ---- 모델 ----

func test_model_texts() -> void:
	assert_eq(DailyModel.ordered(["short_fuse", "rich_start"]), ["rich_start", "short_fuse"], "좋은 것 먼저")
	assert_eq(DailyModel.mod_name("new_mod"), "new_mod", "모르는 id는 그대로")
	assert_eq(DailyModel.mod_icon("new_mod"), "warning")
	assert_eq(DailyModel.status_text({}, false), "")
	assert_eq(DailyModel.status_text({"pending": true}, true), tr("DAILY_STATUS_PENDING"), "확인 중이 무료보다 먼저")
	assert_eq(DailyModel.me_text({"me": null, "pending": true}), tr("DAILY_PENDING"))
	assert_eq(DailyModel.me_text({"me": null}), tr("DAILY_ME_NONE"))
	assert_eq(DailyModel.time_left_text(3725), tr("DAILY_TIME_LEFT").format({"t": "01:02:05"}))
	assert_eq(DailyModel.time_left_text(-5), tr("DAILY_TIME_LEFT").format({"t": "00:00:00"}))
	assert_eq(DailyModel.seconds_left({}, 0), -1)
	assert_eq(DailyModel.levels({"levels_by_grade": [1, 2]}), [], "모양이 틀리면 없음")
	# 50위 밖 내 줄은 맨 아래 한 번 더 (이름은 서버가 주지 않는다)
	var b := DailyModel.board(_info(50, {"won": true, "wave": 12, "rank": 73}))
	assert_eq((b[0] as Array).size(), 50)
	assert_eq(b[1], {"rank": 73, "won": true, "wave": 12, "me": true, "nick": null})
	b = DailyModel.board(_info(50, {"won": false, "wave": 30, "rank": 7}))
	assert_eq(b[1], {}, "50위 안")


func test_extra_row_uses_my_profile_name() -> void:
	_app()
	_reply("daily_info", true, _info(50, {"won": false, "wave": 12, "rank": 73}))
	var l := _lobby()
	l.battle_tab.daily_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply("daily_info", true, _info(50, {"won": false, "wave": 12, "rank": 73}))
	var o := l.daily_overlay
	assert_true(o.extra_row.visible)
	assert_eq((o.extra_row.get_node("Rank") as Label).text, "73")
	assert_eq((o.extra_row.get_node("Nick") as NameTag).nick, Nickname.parse(app.ctx.profile.nickname))
	assert_lte(o.board_scroll.position.y + o.board_scroll.size.y, o.extra_row.position.y - 10, "순위표가 내 줄 위에서 끝")
	assert_lte(o.extra_row.position.y + o.extra_row.size.y, o.go_button.position.y - 10, "내 줄이 도전 버튼 위")


func test_daily_beats_rule() -> void:
	assert_true(MetaContext.daily_beats(false, 1, {}))
	assert_true(MetaContext.daily_beats(true, 10, {"won": false, "wave": 40}), "이김이 먼저")
	assert_false(MetaContext.daily_beats(false, 40, {"won": true, "wave": 10}))
	assert_false(MetaContext.daily_beats(false, 30, {"won": false, "wave": 30}), "같으면 최고가 아님")
	assert_true(MetaContext.daily_beats(false, 31, {"won": false, "wave": 30}))


# ---- 글자 칸 (세 언어) ----

func test_texts_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	_app()
	_reply("daily_info", true, _info(50, {"won": true, "wave": 45, "rank": 1234}))
	var longest_mods := [["lucky_slots", "tight_counter"], ["cheap_slots", "pricey_slots"], ["rich_start", "short_fuse"],
		["fat_bounty", "fast_waves"]]
	var seen := {}
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		for k in ["DAILY_TITLE", "DAILY_FREE_RUN", "DAILY_GO", "DAILY_BANNER", "DAILY_BEST", "DAILY_RANK_HINT", "DAILY_LOCKED",
				"DAILY_LOAD_FAILED", "DAILY_LEVELS", "DAILY_LEVELS_DESC", "DAILY_BOARD_EMPTY"]:
			assert_ne(tr(k), k, "%s %s 번역" % [loc, k])
		for id: String in DailyRules.GOOD + DailyRules.BAD:
			assert_ne(DailyModel.mod_name(id), id, "%s %s 이름" % [loc, id])
			assert_ne(DailyModel.mod_desc(id), "", "%s %s 설명" % [loc, id])
		seen[tr("DAILY_TITLE")] = true
		# 전투 탭 버튼: 글자가 줄지 않고 상태 알약 왼쪽
		var b := BattleTab.new()
		b.setup(app.ctx)
		_lobby().add_child(b)
		await wait_process_frames(1)
		var p := (b.daily_button as UiButton).layout_parts()
		assert_false(p.has("text_scale_x"), "%s 전투 탭 버튼 옆으로 눌림" % loc)
		assert_gte(int(p["font_size"]), 40, "%s 버튼 글자 크기" % loc)
		_label_fits(b.daily_tag_label, "%s 상태" % loc)
		b.queue_free()
		# 창: 모든 수정자 짝, 내 줄 1234위
		var o := DailyOverlay.new()
		o.setup(app.ctx)
		_lobby().overlay_root.add_child(o)
		o.visible = true
		for mods: Array in longest_mods:
			app.ctx.daily["modifiers"] = mods
			o.refresh()
			for i in 2:
				_label_fits(o.mod_names[i], "%s 규칙 이름 %s" % [loc, mods[i]])
				_label_fits(o.mod_descs[i], "%s 규칙 설명 %s" % [loc, mods[i]])
		for l: Label in [o.date_label, o.time_label, o.me_label, o.extra_row.get_node("Wave") as Label, o.price_label] + o.level_labels:
			_label_fits(l, "%s 창 %s" % [loc, l.text])
		await wait_process_frames(1)
		assert_false((o.go_button as UiButton).layout_parts().has("text_scale_x"), "%s 도전 버튼" % loc)
		assert_lte(o.go_button.get_global_rect().end.y, o.panel.get_global_rect().end.y, "%s 버튼이 판 안" % loc)
		o.queue_free()
		# 판 띠·칩
		var bn := DailyBanner.new()
		add_child_autofree(bn)
		var chip := DailyChip.new()
		add_child_autofree(chip)
		for mods: Array in longest_mods:
			bn.show_daily(mods)
			_label_fits(bn.text_label, "%s 띠 제목" % loc)
			_label_fits(bn.rules_label, "%s 띠 규칙" % loc)
			chip.set_mods(mods)
			_label_fits(chip.title_label, "%s 칩" % loc)
			for i in 2:
				_label_fits(chip.tip_names[i], "%s 말풍선 이름" % loc)
				_label_fits(chip.tip_descs[i], "%s 말풍선 설명" % loc)
		# 결과 창: 도장 있는·없는 맨 위 줄, 규칙 칸
		var r := ResultOverlay.new()
		add_child_autofree(r)
		for best in [true, false]:
			r.show_daily(45, best, ["lucky_slots", "tight_counter"])
			_label_fits(r.daily_label, "%s 결과 줄" % loc)
			_label_fits(r.daily_rules, "%s 결과 규칙" % loc)
			_label_fits(r.daily_hint, "%s 순위 안내" % loc)
			_label_fits(r.best_stamp.get_node("StampText") as Label, "%s 도장" % loc)
			if best:
				assert_lte(r.daily_label.position.x + _text_w(r.daily_label), ResultOverlay.STAMP_POS.x, "%s 줄이 도장 왼쪽" % loc)
	assert_eq(seen.size(), 3, "세 언어를 정말 본다")
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)


func _text_w(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


## 한 줄 글자가 칸(만들 때 폭)에 들고 너무 작아지지 않았다
func _label_fits(l: Label, what: String) -> void:
	var w: float = l.get_meta(&"box_w", l.size.x)
	assert_lte(_text_w(l), w + 0.5, "%s: \"%s\" 칸 폭" % [what, l.text])
	assert_gte(l.get_theme_font_size("font_size"), UiButton.MIN_FONT, what)
