extends GutTest
## 구현사항 339 §1·§2·§4·§5·§6 (§10-5·§10-6): 혼자 판 다시 도전 흐름 — 가짜 서버 연결·가짜 광고.
## 그림자 목표 보스를 [1]로 줄인다: 빈 혼자 판은 2웨이브에서 지므로 "1웨이브 보스를 깬 판"이 된다 (Sim은 그대로)

const PATH := "user://test_retry_flow_profile.json"
const URL := "ws://test:8080/ws"
const E := 1788220800
const SOLO_CONFIG := {"seed_value": 4321, "difficulty": 0, "solo": true, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}
const BIG := 1000000

var app: App
var conns: Array = []
var mc: FakeServerConnection


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## 서버 모드 로비 (튜토리얼·도우미·이름 창 끝, 메타 연결 부팅까지)
func _app() -> void:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["coach_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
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


func _metas() -> Array:
	return mc.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta" and m["op"] != "mail_list")


func _ops(op: String) -> Array:
	return _metas().filter(func(m: Dictionary) -> bool: return m["op"] == op)


func _reply(ok: bool, extra: Dictionary) -> void:
	var m := {"t": "meta_result", "id": _metas().back()["id"], "ok": ok, "rev": app.ctx.profile.rev + 1,
		"data": app.ctx.profile.to_dict()}
	m.merge(extra)
	mc.push(_json(m))
	app.ctx.advance(0.016)


func _ads() -> FakeAds:
	return app.ctx.ads as FakeAds


## 혼자 판 (서버 solo_start). bosses = 그림자 목표 보스 (빈 배열이면 판 그대로)
func _solo(bosses: Array = [1]) -> MatchScreen:
	(app.current as LobbyScreen).battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply(true, {"match_id": "S1", "config": SOLO_CONFIG})
	var s := app.current as MatchScreen
	assert_not_null(s.retry_keeper, "혼자 판에는 그림자")
	if not bosses.is_empty():
		s.retry_keeper.boss_waves = bosses
	s.retry_budget_usec = BIG
	# 2배속 (녹화에 들어가 그림자도 같다): 빈 판이 2웨이브에서 지기까지 프레임을 줄인다
	s.submit(Cmd.make(Cmd.SET_SPEED, 0, -1, 2))
	return s


## 판이 끝날 때까지 프레임 (빈 판은 2웨이브에서 진다)
func _run_to_end(s: MatchScreen) -> void:
	for i in 1000:
		if s.session.sim.state.outcome != SimConst.Outcome.NONE:
			break
		s.step(0.2)
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE, "판이 끝났다")


## 녹화를 처음부터 돌려 웨이브 w가 처음 시작된 턴 경계
func _turn_of_wave(rec: Recording, w: int, limit: int) -> int:
	var sim := Simulation.new()
	sim.init(rec.config, app.ctx.defs)
	var ev := []
	var t := 0
	while sim.state.wave.number < w and t < limit:
		LockstepDriver.execute_turn(sim, rec.commands_for(t), ev)
		ev.clear()
		t += 1
	return t


func _events(n: String) -> Array:
	var tl := app.ctx.telemetry
	return (tl._inflight + tl._queue).filter(func(e: Dictionary) -> bool: return e["n"] == n)


## 플레이 기록 retry [k, v] 차례대로
func _retry_events() -> Array:
	return _events("retry").map(func(e: Dictionary) -> Array: return [e["k"], e["v"]])


func test_lost_after_boss_offers_retry_then_result() -> void:
	_app()
	var s := _solo()
	_run_to_end(s)
	var w: int = s.session.sim.state.wave.number
	assert_eq(w, 2)
	assert_true(s.retry_overlay.visible, "결과 창 대신 다시 도전 창")
	assert_false(s.result_overlay.visible)
	assert_null(s.reward_model, "청구 전")
	app.ctx.advance(0.016)
	assert_eq(_ops("match_result").size(), 0, "창이 떠 있는 동안 청구를 보내지 않는다")
	assert_eq(s.retry_overlay.title_label.text, tr("RETRY_TITLE"))
	assert_eq(s.retry_overlay.desc_label.text, tr("RETRY_DESC").format({"b": 1}))
	assert_eq(s.retry_overlay.go_button.text, tr("RETRY_GO").format({"n": 2}))
	assert_not_null((s.retry_overlay.go_button as UiButton).icon_tex, "광고 아이콘")
	assert_eq(_retry_events(), [["offer", w]])
	s.retry_overlay.close()
	assert_true(s.retry_overlay.visible, "고르기 전에는 닫히지 않는다")
	for i in 5:
		s.step(0.2)
	assert_true(s.retry_overlay.visible, "시간 제한 없이 기다린다")
	s.retry_overlay.result_button.pressed.emit()
	assert_false(s.retry_overlay.visible)
	assert_true(s.result_overlay.visible)
	assert_not_null(s.reward_model)
	assert_null(s.retry_keeper)
	app.ctx.advance(0.016)
	assert_eq(_ops("match_result").size(), 1, "청구 하나")
	assert_eq(_retry_events(), [["offer", w], ["decline", w]])


## §2·§4: 다시 도전 → 광고 → 새 화면이 2웨이브가 막 시작된 턴에서 이어진다. 이어 둔 판이 지면 바로 결과, 서버에는 한 판
func test_retry_resumes_and_server_gets_one_match() -> void:
	_app()
	var s := _solo()
	_run_to_end(s)
	var t := _turn_of_wave(s.session.recording, 2, s.session.turn)
	var kills := s.retry_keeper.kills
	var shown := _ads().shown_verifications.size()
	s.retry_overlay.go_button.pressed.emit()
	var r := app.current as MatchScreen
	assert_not_null(r)
	assert_ne(r, s, "새 판 화면")
	assert_eq(_ads().shown_verifications.size(), shown + 1, "광고 하나")
	assert_eq(r.session.turn, t, "T = 2웨이브가 시작된 턴 경계")
	assert_eq(r.session.sim.state.wave.number, 2)
	assert_eq(r.session.sim.state.outcome, SimConst.Outcome.NONE)
	assert_eq(r.session.kills, kills)
	assert_eq(r.session.recording.final_turn, t, "진 갈래를 버린 녹화")
	assert_true(r.retry_used)
	assert_null(r.retry_keeper, "이어 둔 판에는 그림자가 없다")
	assert_eq(r.server_match_id, "S1")
	assert_eq(r.start_banner.text_label.text, tr("RETRY_BANNER").format({"n": 2}))
	assert_true(r.start_banner.visible)
	assert_false(r.retry_overlay.visible)
	assert_eq(app.last_mode, "solo")
	assert_eq(_retry_events(), [["offer", 2], ["accept", 2]])
	assert_eq(_events("match_start").size(), 1, "match_start를 다시 보내지 않는다")
	assert_eq(_events("ad").map(func(e: Dictionary) -> String: return e["k"]), ["retry"])
	app.ctx.advance(0.016)
	assert_eq(_ops("match_result").size(), 0)
	assert_eq(_ops("ad_reward").size(), 0, "다시 도전 광고는 서버 지급 요청이 없다")
	# 이어 둔 판: 그대로 두면 같은 턴에 또 진다 → 다시 도전 창 없이 결과
	_run_to_end(r)
	assert_false(r.retry_overlay.visible, "한 판에 한 번")
	assert_true(r.result_overlay.visible)
	assert_eq(_retry_events().size(), 2)
	app.ctx.advance(0.016)
	var sent := _ops("match_result")
	assert_eq(sent.size(), 1, "청구는 판이 정말 끝날 때 한 번")
	var m: Dictionary = sent[0]
	assert_eq(m["match_id"], "S1")
	var rec: Dictionary = ServerProtocol.ints(_json(m["recording"]))
	assert_eq(int(rec["final_turn"]), r.session.turn)
	var out := VerifyReplay.run(app.ctx.defs, rec)
	assert_false(out.has("error"), str(out))
	var st := r.session.sim.state
	assert_eq([out["outcome"], out["wave"], out["final_hash"]], [st.outcome, st.wave.number, r.session.sim.compute_hash()],
		"서버 재생 = 이어 둔 판")
	assert_eq(int(m["result"]["wave_reached"]), st.wave.number)


func test_no_offer_without_cleared_boss() -> void:
	_app()
	var s := _solo([])
	assert_eq(s.retry_keeper.boss_waves, [10, 20, 30, 40, 50], "판 보스 웨이브")
	_run_to_end(s)
	assert_false(s.retry_overlay.visible)
	assert_true(s.result_overlay.visible)
	assert_eq(_retry_events(), [])


func test_no_offer_on_forfeit() -> void:
	_app()
	var s := _solo()
	for i in 200:
		if s.session.sim.state.wave.number >= 2:
			break
		s.step(0.2)
	assert_eq(s.retry_keeper.target(s.session.sim.state.wave.number), 2, "보스를 깬 판")
	s._do_leave(true)
	assert_true(app.current is LobbyScreen, "포기는 결과 없이 로비로")
	assert_eq(_retry_events(), [])


## 342 §2-2: 오늘의 도전 판 (App.start_match("daily") → daily_start). 다시 도전 그림자 없음 (340 §1),
## 기록 match_start daily·daily start free, GA4 fab_match_start {daily}·fab_daily_start {free}, 끝나면 daily finish.
## HUD 웨이브 시간은 판 규칙 (fast_waves 40초)
func test_daily_match_has_no_retry_and_tracks() -> void:
	_app()
	app.start_match("daily")
	app.ctx.advance(0.016)
	assert_eq(_metas().back()["op"], "daily_start")
	var cfg := SOLO_CONFIG.duplicate(true)
	cfg["modifiers"] = ["rich_start", "fast_waves"]
	_reply(true, {"match_id": "D1", "config": cfg, "day": 20406, "modifiers": ["rich_start", "fast_waves"], "free": true})
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_eq(s.daily, {"day": 20406, "modifiers": ["rich_start", "fast_waves"], "free": true})
	assert_eq(s.server_match_id, "D1")
	assert_null(s.retry_keeper, "오늘의 도전은 다시 도전 없음")
	assert_eq(s.session.sim.defs.rules.normal_wave_ticks, 40 * SimConst.TICKS_PER_SEC)
	assert_eq(_events("match_start").map(func(e: Dictionary) -> String: return e["k"]), ["daily"])
	assert_eq(_events("daily").map(func(e: Dictionary) -> Array: return [e["k"], e["k2"]]), [["start", "free"]])
	assert_eq(app.ctx.analytics.sent, [{"name": "fab_match_start", "params": {"mode": "daily"}},
		{"name": "fab_daily_start", "params": {"free": 1}}])
	s.step(0.05)
	assert_eq(s.hud.time_label.text, tr("TIME_SEC").format({"n": 40}), "HUD는 판 규칙의 웨이브 시간")
	_run_to_end(s)
	assert_eq(_events("daily").map(func(e: Dictionary) -> Array: return [e["k"], e["k2"]]),
		[["start", "free"], ["finish", "lose"]])
	assert_eq(_events("daily").back()["v"], s.session.sim.state.wave.number)
	assert_true(s.result_overlay.visible, "다시 도전 창 없이 결과")
	app.ctx.advance(0.016)
	assert_eq(_ops("match_result").size(), 1)
	assert_true(_ops("match_result")[0]["recording"]["config"].has("modifiers"), "녹화에 수정자")


## 그림자는 로비에서 연 혼자 판에만 (§3): 협동·튜토리얼·단독 실행에는 없다. 이긴 판에는 창이 없다
func test_keeper_only_in_lobby_solo_and_not_on_win() -> void:
	_app()
	# [혼자, 튜토리얼, 단독 실행, 이어 둔 판] → 그림자가 있나
	var cases := [[true, false, false, false, true], [false, false, false, false, false], [false, true, false, false, false],
		[true, false, true, false, false], [true, false, false, true, false]]
	for c: Array in cases:
		var cfg := Recording.config_from_dict(SOLO_CONFIG)
		cfg.solo = c[0]
		cfg.tutorial = c[1]
		var m: MatchScreen = load("res://scenes/Match.tscn").instantiate()
		m.auto_process = false
		m.standalone = c[2]
		m.ctx = null if c[2] else app.ctx
		m.tutorial = c[1]
		m.retry_used = c[3]
		m.start(cfg)
		add_child_autofree(m)
		assert_eq(m.retry_keeper != null, c[4], "혼자 %s 튜토리얼 %s 단독 %s 이어 둔 판 %s" % [c[0], c[1], c[2], c[3]])
	var s := _solo()
	for i in 200:
		if s.session.sim.state.wave.number >= 2:
			break
		s.step(0.2)
	s.session.sim.state.outcome = SimConst.Outcome.WIN
	assert_false(s._offer_retry(), "이긴 판")
	s.session.sim.state.outcome = SimConst.Outcome.LOSE_BOSS_TIMEOUT
	assert_true(s._offer_retry(), "보스 시간 초과로 져도")


func test_ad_cancelled_keeps_window() -> void:
	_app()
	var s := _solo()
	_run_to_end(s)
	_ads().fail_next = true  # CANCELLED
	s.retry_overlay.go_button.pressed.emit()
	assert_eq(app.current, s, "그대로")
	assert_true(s.retry_overlay.visible)
	assert_false(s.retry_overlay.go_button.disabled, "다시 누를 수 있다")
	assert_eq(s.toast.text_label.text, tr("AD_NOT_FINISHED"))
	assert_eq(_retry_events(), [["offer", 2]])
	s.retry_overlay.go_button.pressed.emit()
	assert_ne(app.current, s, "다시 누르면 다시 도전")
	assert_eq((app.current as MatchScreen).session.sim.state.wave.number, 2)


func test_ad_load_failure_retries_anyway() -> void:
	_app()
	var s := _solo()
	_run_to_end(s)
	_ads().fail_next = true
	_ads().fail_code = AdService.NO_FILL
	s.retry_overlay.go_button.pressed.emit()
	var r := app.current as MatchScreen
	assert_ne(r, s)
	assert_true(r.toast.visible)
	assert_eq(r.toast.text_label.text, tr("RETRY_AD_FAILED"))
	assert_eq(_retry_events(), [["offer", 2], ["accept", 2]])


## 광고를 기다리는 동안 두 버튼이 꺼진다 (결과 창 2배 버튼과 같다)
func test_waiting_ad_disables_buttons() -> void:
	_app()
	var s := _solo()
	_run_to_end(s)
	_ads().hold = true
	s.retry_overlay.go_button.pressed.emit()
	assert_true(s.retry_overlay.go_button.disabled)
	assert_true(s.retry_overlay.result_button.disabled)
	s.retry_overlay.result_button.pressed.emit()
	s.back()
	assert_true(s.retry_overlay.visible, "광고 대기 중엔 결과 보기·뒤로 가기 무시")
	assert_eq(app.current, s)
	_ads().resolve(true)
	assert_ne(app.current, s)


func test_ad_free_retries_without_ad_and_icon() -> void:
	_app()
	app.ctx.profile.ad_free = true
	var s := _solo()
	_run_to_end(s)
	assert_null((s.retry_overlay.go_button as UiButton).icon_tex, "광고 없이 = 아이콘 없음")
	assert_eq(s.retry_overlay.go_button.text, tr("RETRY_GO").format({"n": 2}), "같은 글자")
	var shown := _ads().shown_verifications.size()
	s.retry_overlay.go_button.pressed.emit()
	assert_ne(app.current, s)
	assert_eq(_ads().shown_verifications.size(), shown, "광고 서비스를 부르지 않는다")
	assert_eq(_events("ad").map(func(e: Dictionary) -> String: return e["k2"]), ["skip"])


func test_ads_unusable_retries_without_ad() -> void:
	_app()
	_ads().unavailable = true
	var s := _solo()
	_run_to_end(s)
	assert_null((s.retry_overlay.go_button as UiButton).icon_tex)
	s.retry_overlay.go_button.pressed.emit()
	assert_ne(app.current, s)
	assert_eq(_events("ad"), [], "광고를 부르지 않았다")
	assert_eq(_retry_events(), [["offer", 2], ["accept", 2]])


## §3·§5: 그림자가 덜 왔으면 "되감는 중…" 뒤 프레임마다 마저 돌려 이어 둔다. 그동안 뒤로 가기는 무시
func test_rewinding_waits_for_shadow() -> void:
	_app()
	var s := _solo()
	s.retry_budget_usec = 0
	_run_to_end(s)
	assert_eq(s.retry_keeper.turn, 0, "판 중에 그림자가 움직이지 않았다")
	assert_true(s.retry_overlay.visible, "돌아갈 곳은 보스를 깬 것으로 안다")
	var t := _turn_of_wave(s.session.recording, 2, s.session.turn)
	s.retry_overlay.go_button.pressed.emit()
	assert_eq(app.current, s, "아직 되감는 중")
	assert_true(s.retry_busy.visible)
	assert_false(s.retry_overlay.visible)
	assert_true(s.retry_busy.text_label.text.begins_with(tr("RETRY_REWINDING").trim_suffix("…")))
	s.back()
	assert_true(s.retry_busy.visible, "뒤로 가기 무시")
	assert_false(s.menu.visible)
	s.retry_busy_budget_usec = 2000
	var frames := 0
	while app.current == s and frames < 3000:
		s.step(0.016)
		frames += 1
	assert_gt(frames, 1, "여러 프레임에 나눠 돌렸다")
	var r := app.current as MatchScreen
	assert_ne(r, s)
	assert_eq(r.session.turn, t)
	assert_eq(_retry_events(), [["offer", 2], ["accept", 2]])


func test_back_on_window_shows_result() -> void:
	_app()
	var s := _solo()
	_run_to_end(s)
	s.back()
	assert_false(s.retry_overlay.visible)
	assert_true(s.result_overlay.visible)
	assert_eq(_retry_events(), [["offer", 2], ["decline", 2]])


## §10-6: 세 언어 제목·설명·버튼이 넘치지 않는다
func test_texts_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		for k in ["RETRY_TITLE", "RETRY_DESC", "RETRY_GO", "RETRY_RESULT", "RETRY_REWINDING", "RETRY_BANNER", "RETRY_AD_FAILED"]:
			assert_ne(tr(k), k, "%s %s 번역" % [loc, k])
		var o := RetryOverlay.new()
		add_child_autofree(o)
		for ad in [true, false]:
			o.offer(40, 41, ad)
			var d := o.desc_label
			var font := d.get_theme_font("font")
			var fs := d.get_theme_font_size("font_size")
			var h := font.get_multiline_string_size(d.text, HORIZONTAL_ALIGNMENT_CENTER, d.size.x, fs).y
			assert_lte(h, d.size.y, "%s 설명 높이 %d" % [loc, h])
			var tf := o.title_label.get_theme_font_size("font_size")
			assert_lte(o.title_label.get_theme_font("font").get_string_size(o.title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tf).x,
				o.title_label.size.x, "%s 제목" % loc)
			await wait_process_frames(1)
			for b in [o.go_button, o.result_button]:
				assert_false((b as UiButton).layout_parts().has("text_scale_x"), "%s: %s 옆으로 눌림" % [loc, b.text])
				assert_lte(b.get_global_rect().end.y, o.panel.get_global_rect().end.y, "%s 버튼이 판 안" % loc)
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)
