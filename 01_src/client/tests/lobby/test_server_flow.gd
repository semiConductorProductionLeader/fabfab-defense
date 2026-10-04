extends GutTest
## 구현사항 25 §6: 서버 매칭으로 판 열기·나가기·연결 끊김, 27 §6: 재접속 (가짜 연결)

const PATH := "user://test_server_profile.json"
const RESUME := "user://test_server_resume.json"
const URL := "ws://test:8080/ws"
const E := 1788220800
const CONFIG := {"seed_value": 4321, "difficulty": 0, "solo": false, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}

var app: App
var conns: Array = []


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt", RESUME]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _app(args: PackedStringArray, before_boot := Callable()) -> App:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	# 튜토리얼 판은 test_tutorial_flow가 본다 (93): 타이틀 → 로비
	c.profile.settings["guide_done"] = true
	# 처음 이름 정하기 창(274·278)은 test_nickname_intro가 본다: 기기 값·계정 값 모두 본 것으로
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	c.resume.path = RESUME
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	if before_boot.is_valid():
		before_boot.call(c)
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	# 기존 흐름은 타이틀부터 (스플래시는 41 테스트가 따로 본다)
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(args)
	if a.ctx.matchmaker is ServerMatchmaker:
		(a.ctx.matchmaker as ServerMatchmaker).connection_factory = func() -> ServerConnection:
			var fc := FakeServerConnection.new()
			conns.append(fc)
			return fc
	return a


func _lobby(args := PackedStringArray(["--server=ws://test:8080/ws"]), before_boot := Callable()) -> LobbyScreen:
	app = _app(args, before_boot)
	(app.current as TitleScreen).tap()
	return app.current as LobbyScreen


func _conn() -> FakeServerConnection:
	return conns.back()


const NAMES := [{"a": 0, "n": 0, "num": 482}, {"a": 1, "n": 2, "num": 7}]


func _server_match(player: int = 1, names: Variant = NAMES) -> MatchScreen:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	var m := {"t": "matched", "match_id": "m", "token": "x", "player": player, "config": CONFIG, "delay": 3}
	if names != null:
		m["names"] = names
	_conn().push(m)
	lobby.step(0.016)
	# 272 §4-5: 성사 판(동료 이름) 뒤 판
	assert_true(lobby.matchmaking.is_found(), "성사 판")
	assert_eq(app.current, lobby, "성사 판 동안은 로비")
	lobby.step(MatchmakingOverlay.FOUND_SEC + 0.01)
	return app.current as MatchScreen


func test_server_match_names_on_found_and_tag() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	assert_eq(lobby.matchmaking.my_name_label.text, tr("MY_NAME").format({"name": Nickname.full_text(app.ctx.profile.nickname)}),
		"기다림 판에 내 이름")
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 1, "config": CONFIG, "delay": 3, "names": NAMES})
	lobby.step(0.016)
	assert_eq(lobby.matchmaking.title_label.text, tr("MATCH_FOUND"))
	assert_eq(lobby.matchmaking.found_tag.text(), Nickname.full_text(NAMES[0]), "동료 = 자리 0")
	assert_false(lobby.matchmaking.cancel_button.visible)
	lobby.matchmaking.close()
	assert_true(lobby.matchmaking.visible, "성사 판은 닫히지 않는다")
	lobby.step(MatchmakingOverlay.FOUND_SEC + 0.01)
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_eq(s.names[0], NAMES[0])
	assert_eq(s.names[1], NAMES[1])
	assert_eq(s.partner_tag.text(), Nickname.full_text(NAMES[0]), "판 이름표 = 서버가 준 동료 이름")
	assert_false("names" in s.session.recording.config, "판 설정(녹화)에 이름 없음")


func test_server_match_without_names_shows_partner_word() -> void:
	var s := _server_match(0, null)
	assert_eq(s.partner_tag.text(), tr("PARTNER"), "옛 서버: 이름 모름 → 동료")
	assert_eq(s.names[0], app.ctx.profile.nickname, "내 자리는 내 프로필")


func test_server_arg_uses_server_matchmaker() -> void:
	_lobby()
	assert_true(app.ctx.matchmaker is ServerMatchmaker)
	assert_eq((app.ctx.matchmaker as ServerMatchmaker).url, "ws://test:8080/ws")


func test_no_server_keeps_fake_matchmaker() -> void:
	_lobby(PackedStringArray())
	assert_true(app.ctx.matchmaker is FakeMatchmaker)


func test_server_match_starts_with_server_config() -> void:
	var s := _server_match(1)
	assert_not_null(s)
	assert_eq(s.session.local_player, 1)
	assert_eq(s.session.delay_turns, 3)
	assert_true(s.session.transport is WebSocketTransport)
	assert_eq(s.session.recording.config.seed_value, 4321)
	assert_eq(_conn().sent[2]["t"], "find_random", "hello · register 뒤")
	assert_false(_conn().sent[2].has("meta"), "판 값은 서버가 서버 프로필로 채운다 (37 §4)")
	for i in 5:
		s.step(0.05)
	var turns := _conn().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "turn")
	assert_gt(turns.size(), 0, "입력을 서버로 보낸다")
	assert_true(s.session.is_waiting() or s.session.turn == 0, "동료 입력 없이는 진행하지 않는다")


func test_server_coop_leave_sends_leave() -> void:
	var s := _server_match()
	s.hud.menu_button.pressed.emit()
	s.menu.leave_button.pressed.emit()
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_eq(_conn().sent.back(), {"t": "leave"})
	assert_true(_conn().is_closed())


func test_exit_closes_transport() -> void:
	var s := _server_match()
	s.exit_requested.emit("lobby")
	assert_true(_conn().is_closed())


func test_server_match_saves_resume() -> void:
	_server_match(1)
	var info := app.ctx.resume.resumable(URL)
	assert_eq(info["match_id"], "m")
	assert_eq(info["token"], "x")
	assert_eq(info["player"], 1)


func test_result_clears_resume() -> void:
	var s := _server_match()
	s.session.sim.state.outcome = SimConst.Outcome.WIN
	s.step(0.05)
	assert_eq(app.ctx.resume.resumable(URL), {})


func test_leave_clears_resume() -> void:
	var s := _server_match()
	s.hud.menu_button.pressed.emit()
	s.menu.leave_button.pressed.emit()
	s.confirm.ok_button.pressed.emit()
	assert_eq(app.ctx.resume.resumable(URL), {})


func test_connection_lost_shows_reconnect_band() -> void:
	var s := _server_match()
	s.step(0.05)
	_conn().simulate_close()
	s.step(0.05)
	assert_eq(app.current, s, "로비로 가지 않는다")
	assert_true(s.reconnect.visible)
	assert_eq(s.reconnect.message_label.text, tr("RECONNECTING").format({"n": ResumeStore.WAIT_SEC}))
	assert_eq(conns.size(), 2, "새 연결")
	assert_eq(_conn().sent, [
		{"t": "hello", "version": ServerProtocol.logic_version()},
		{"t": "rejoin", "match_id": "m", "token": "x"},
	])
	assert_ne(app.ctx.resume.resumable(URL), {}, "돌아가는 중에는 정보를 둔다")
	var t := s.session.turn
	s.step(0.5)
	assert_eq(s.session.turn, t, "판을 멈춘다")


func _run_turns(s: MatchScreen, n: int) -> void:
	for t in n + 3:
		for p in 2:
			_conn().push({"t": "turn", "p": p, "n": t, "c": []})
	for i in 40:
		s.step(0.05)
		if s.session.turn >= n:
			return


## 서버를 거친 것처럼 JSON으로 한 번 오간 스냅샷
func _wire_snapshot(s: MatchScreen) -> Dictionary:
	s.session.transport.peer_disconnected.emit(0)
	s.session.transport.peer_reconnected.emit(0)
	var snap := s.session.snapshot_for_rejoin()
	return ServerProtocol.ints(JSON.parse_string(JSON.stringify(snap)))


func test_rejoined_opens_new_match_from_snapshot() -> void:
	var s := _server_match(1)
	_run_turns(s, 8)
	assert_gte(s.session.turn, 8)
	var snap := _wire_snapshot(s)
	_conn().simulate_close()
	s.step(0.05)
	var c2 := _conn()
	c2.push({"t": "rejoined", "player": 1, "delay": 3, "snapshot": snap})
	s.step(0.05)
	var s2 := app.current as MatchScreen
	assert_not_null(s2)
	assert_ne(s2, s, "새 판 화면")
	assert_eq(s2.session.turn, snap["resume_turn"])
	assert_eq(s2.session.local_player, 1)
	assert_true(s2.session.transport is WebSocketTransport)
	assert_eq((s2.session.transport as WebSocketTransport).conn, c2)
	assert_false(c2.is_closed())
	assert_eq(app.ctx.resume.resumable(URL)["match_id"], "m", "돌아온 판도 재접속 정보를 둔다")


func test_rejoin_failed_goes_lobby_with_notice() -> void:
	var s := _server_match()
	_conn().simulate_close()
	s.step(0.05)
	_conn().push({"t": "error", "code": "REJOIN_FAILED"})
	s.step(0.05)
	var lobby := app.current as LobbyScreen
	assert_not_null(lobby)
	assert_eq(lobby.toast.text_label.text, tr("REJOIN_FAILED"))
	assert_eq(app.ctx.resume.resumable(URL), {})
	assert_false(lobby.resume_dialog.visible)


func test_reconnect_leave_goes_lobby() -> void:
	var s := _server_match()
	_conn().simulate_close()
	s.step(0.05)
	var c2 := _conn()
	s.reconnect.leave_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	assert_true(c2.is_closed())
	assert_eq(app.ctx.resume.resumable(URL), {})


func test_back_during_reconnect_keeps_band() -> void:
	var s := _server_match()
	_conn().simulate_close()
	s.step(0.05)
	s.back()
	assert_true(s.reconnect.visible)


func _saved(c: MetaContext) -> void:
	c.resume.save(URL, "m9", "tk", 0)


const MIN_SNAP_CONFIG := {"seed_value": 4321, "difficulty": 0, "solo": false, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}


func _min_snapshot() -> Dictionary:
	var rec := Recording.new()
	rec.config = ServerProtocol.config_from(MIN_SNAP_CONFIG)
	return ServerProtocol.ints(JSON.parse_string(JSON.stringify({
		"recording": rec.to_dict(), "resume_turn": 0, "rejoin_turn": 0, "delay": 3, "pending": [], "system": [],
	})))


func test_lobby_offers_resume_and_goes_back() -> void:
	var lobby := _lobby(PackedStringArray(["--server=" + URL]), _saved)
	assert_true(lobby.resume_dialog.visible)
	assert_eq(lobby.resume_dialog.message_label.text, tr("RESUME_TITLE"))
	lobby.resume_dialog.ok_button.pressed.emit()
	assert_true(lobby.reconnect.visible)
	assert_eq(_conn().sent.back(), {"t": "rejoin", "match_id": "m9", "token": "tk"})
	_conn().push({"t": "rejoined", "player": 0, "delay": 3, "snapshot": _min_snapshot(), "names": NAMES})
	lobby.step(0.016)
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_eq(s.session.local_player, 0)
	assert_eq(s.session.turn, 0)
	assert_eq(s.partner_tag.text(), Nickname.full_text(NAMES[1]), "돌아온 판도 동료 이름 (272 §4-4)")


## 최종 리뷰 C1: 이미 끝난 판으로 돌아오면 결과 화면과 보상 (멈춘 판에 갇히지 않는다)
func test_rejoin_into_finished_match_shows_result() -> void:
	var rec := Recording.new()
	var cfg := MIN_SNAP_CONFIG.duplicate(true)
	cfg["facility_bonus"] = [-100000, -100000]  # 첫 턴에 진다
	rec.config = ServerProtocol.config_from(cfg)
	rec.add(0, 0, PackedInt32Array())
	rec.add(0, 1, PackedInt32Array())
	rec.final_turn = 1
	var snap: Dictionary = ServerProtocol.ints(JSON.parse_string(JSON.stringify({
		"recording": rec.to_dict(), "resume_turn": 1, "rejoin_turn": 1, "delay": 3, "pending": [], "system": [],
	})))
	var lobby := _lobby(PackedStringArray(["--server=" + URL]), _saved)
	lobby.resume_dialog.ok_button.pressed.emit()
	_conn().push({"t": "rejoined", "player": 0, "delay": 3, "snapshot": snap})
	lobby.step(0.016)
	var s := app.current as MatchScreen
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE, "스냅샷 재생으로 끝난 판")
	s.step(0.05)
	assert_true(s.result_overlay.visible, "결과 화면")
	assert_not_null(s.reward_model, "보상을 받는다")
	assert_eq(app.ctx.resume.resumable(URL), {}, "끝난 판은 재접속 정보를 지운다")
	s.result_overlay.lobby_pressed.emit()
	assert_true(app.current is LobbyScreen, "로비로 나갈 수 있다")


func test_lobby_resume_discard_clears() -> void:
	var lobby := _lobby(PackedStringArray(["--server=" + URL]), _saved)
	lobby.resume_dialog.cancel_button.pressed.emit()
	assert_eq(app.ctx.resume.resumable(URL), {})
	assert_eq(conns.size(), 0)


func test_lobby_resume_failure_notice() -> void:
	var lobby := _lobby(PackedStringArray(["--server=" + URL]), _saved)
	lobby.resume_dialog.ok_button.pressed.emit()
	_conn().push({"t": "error", "code": "REJOIN_FAILED"})
	lobby.step(0.016)
	assert_false(lobby.reconnect.visible)
	assert_eq(lobby.toast.text_label.text, tr("REJOIN_FAILED"))
	assert_eq(app.ctx.resume.resumable(URL), {})


func test_lobby_reconnect_leave_clears() -> void:
	var lobby := _lobby(PackedStringArray(["--server=" + URL]), _saved)
	lobby.resume_dialog.ok_button.pressed.emit()
	var c := _conn()
	lobby.reconnect.leave_button.pressed.emit()
	assert_false(lobby.reconnect.visible)
	assert_true(c.is_closed())
	assert_eq(app.ctx.resume.resumable(URL), {})


func test_no_resume_dialog_without_info() -> void:
	var lobby := _lobby()
	assert_false(lobby.resume_dialog.visible)


func test_resume_for_other_server_is_ignored() -> void:
	var lobby := _lobby(PackedStringArray(["--server=ws://other/ws"]), _saved)
	assert_false(lobby.resume_dialog.visible)


func test_new_match_request_clears_resume() -> void:
	var lobby := _lobby(PackedStringArray(["--server=" + URL]), _saved)
	lobby.resume_dialog.close()
	lobby.battle_tab.random_button.pressed.emit()
	assert_eq(app.ctx.resume.resumable(URL), {})


## 37 §7: 서버가 기준이므로 앱이 멈춰도 프로필을 올리지 않는다 (로컬 저장만)
func test_pause_does_not_upload_profile() -> void:
	_lobby()
	assert_true(app.ctx.is_server())
	var before := conns.size()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(conns.size(), before, "연결을 열지 않는다")


func test_app_process_advances_server_meta() -> void:
	_lobby()
	app.auto_process = true
	app._process(0.016)
	assert_eq((conns.back() as FakeServerConnection).sent.map(func(m: Dictionary) -> String: return m["t"]),
		["hello", "register", "profile_get"], "부팅: 서버 프로필 받기")


func test_pause_touches_resume() -> void:
	var s := _server_match()
	var info := app.ctx.resume.resumable(URL)
	app.ctx.clock = func() -> int: return E + 3650
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(app.ctx.resume.resumable(URL)["alive_at"], E + 3650)
	assert_eq(info["alive_at"], E + 3600)
	assert_not_null(s)


func test_connection_lost_after_end_stays() -> void:
	var s := _server_match()
	s.session.sim.state.outcome = SimConst.Outcome.WIN
	_conn().simulate_close()
	s.step(0.05)
	assert_true(app.current is MatchScreen, "판이 끝난 뒤에는 그대로")


func test_match_restricted_shows_minutes() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	_conn().push({"t": "error", "code": "MATCH_RESTRICTED", "seconds": 600})
	lobby.step(0.016)
	assert_eq(lobby.matchmaking.error_label.text, tr("MATCH_RESTRICTED").format({"n": 10}))
	assert_true(lobby.matchmaking.error_label.text.contains("10"))


func test_matching_failure_shows_error() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	_conn().simulate_close()
	lobby.step(0.016)
	assert_true(lobby.matchmaking.visible)
	assert_eq(lobby.matchmaking.error_label.text, tr("SERVER_UNREACHABLE"))
	lobby.matchmaking.cancel_button.pressed.emit()
	lobby.battle_tab.random_button.pressed.emit()
	assert_eq(lobby.matchmaking.error_label.text, "", "다시 시작하면 오류 글자를 지운다")


# ── 37 §7: 서버 재화 — 혼자 하기·판 보상·로비 동작 ─────────────────

const SOLO_CONFIG := {"seed_value": 4321, "difficulty": 0, "solo": true, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}


func _json(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))


## 서버 메타 연결을 열고 부팅 프로필을 받는다
func _boot_meta() -> FakeServerConnection:
	app.ctx.advance(0.016)
	var mc: FakeServerConnection = conns.back()
	mc.push({"t": "profile", "rev": 1, "data": _json(app.ctx.profile.to_dict())})
	app.ctx.advance(0.016)
	return mc


## 로비 진입의 우편 목록(179 §4)은 빼고 본다
func _metas(mc: FakeServerConnection) -> Array:
	return mc.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "meta" and m["op"] != "mail_list")


## 마지막 meta 요청에 답한다. gold_delta만큼 골드를 더한 서버 프로필을 싣는다
func _reply(mc: FakeServerConnection, ok: bool, extra: Dictionary, gold_delta := 0) -> void:
	var d := app.ctx.profile.to_dict()
	d["gold"] = int(d["gold"]) + gold_delta
	var m := {"t": "meta_result", "id": _metas(mc).back()["id"], "ok": ok, "rev": app.ctx.profile.rev + 1, "data": d}
	m.merge(extra)
	mc.push(_json(m))
	app.ctx.advance(0.016)


func _server_solo() -> Array:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply(mc, true, {"match_id": "S1", "config": SOLO_CONFIG})
	return [app.current as MatchScreen, mc]


func _finish(s: MatchScreen) -> void:
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.enemies.size() > 0:
			break
	s.session.sim.state.counter_limit = 0
	for i in 3:
		s.step(0.05)
	assert_ne(s.session.sim.state.outcome, SimConst.Outcome.NONE, "판이 끝났다")


func test_server_solo_waits_for_solo_start() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.solo_button.pressed.emit()
	assert_true(app.current is LobbyScreen, "서버 응답을 기다린다")
	lobby.battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	app.ctx.advance(0.016)
	assert_eq(_metas(mc).size(), 1, "두 번 누름은 무시")
	assert_eq(_metas(mc)[0]["op"], "solo_start")
	assert_eq(_metas(mc)[0]["difficulty"], app.ctx.profile.difficulty)
	_reply(mc, true, {"match_id": "S1", "config": SOLO_CONFIG})
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_eq(s.server_match_id, "S1")
	assert_eq(s.session.recording.config.seed_value, 4321, "서버 설정·씨앗")


func test_server_solo_start_failure_toasts() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	mc.simulate_close()
	app.ctx.advance(0.016)
	assert_true(app.current is LobbyScreen)
	var l := app.current as LobbyScreen
	assert_true(l.toast.visible)
	assert_eq(l.toast.text_label.text, tr("SERVER_UNREACHABLE"))


func test_rate_limited_toasts_try_again_later() -> void:
	# 287 §6: 요청이 잦아 서버가 끊으면 닿지 않음이 아니라 "잠시 후 다시"
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	mc.push({"t": "error", "code": "RATE_LIMITED"})
	app.ctx.advance(0.016)
	var l := app.current as LobbyScreen
	assert_not_null(l)
	assert_true(l.toast.visible)
	assert_eq(l.toast.text_label.text, tr("RATE_LIMITED"))
	assert_ne(tr("RATE_LIMITED"), tr("SERVER_UNREACHABLE"))


## 119 §4: 서버가 웨이퍼 모자람으로 거절하면 로비에서 충전 창. 서버 모드는 기기에서 쓰지 않는다 (서버 응답 프로필)
func test_server_solo_no_wafers_opens_overlay() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply(mc, false, {"code": "NO_WAFERS"})
	assert_true(app.current is LobbyScreen)
	assert_true((app.current as LobbyScreen).wafer_overlay.visible)


## 289 §1-2: 서버가 모르는 앱 데이터 버전 — 받을 새 버전을 모르면 (데스크톱·정책 없음) 예전 안내 (291 §5-4)
func test_server_solo_update_required_toasts() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.solo_button.pressed.emit()
	app.ctx.advance(0.016)
	_reply(mc, false, {"code": "UPDATE_REQUIRED"})
	assert_true(app.current is LobbyScreen)
	var l := app.current as LobbyScreen
	assert_true(l.toast.visible)
	assert_eq(l.toast.text_label.text, tr("UPDATE_REQUIRED"))
	assert_ne(tr("UPDATE_REQUIRED"), "UPDATE_REQUIRED", "글이 있다")
	assert_false(l.wafer_overlay.visible)


## 289 §1-2: 협동 매칭이 UPDATE_REQUIRED로 거절되면 매칭 창에 업데이트 안내
func test_server_random_update_required_shows_message() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	_conn().push({"t": "error", "code": "UPDATE_REQUIRED"})
	lobby.step(0.016)
	assert_eq(lobby.matchmaking.error_label.text, tr("UPDATE_REQUIRED"))
	assert_false(lobby.wafer_overlay.visible)


func test_server_solo_does_not_spend_locally() -> void:
	var r := _server_solo()
	assert_not_null(r[0])
	assert_eq(app.ctx.profile.wafers, -1, "서버 응답 프로필 그대로 (기기에서 빼지 않음)")


func test_server_solo_end_uploads_recording_then_shows_reward() -> void:
	var r := _server_solo()
	var s: MatchScreen = r[0]
	var mc: FakeServerConnection = r[1]
	var g0 := app.ctx.profile.gold
	_finish(s)
	assert_eq(app.ctx.profile.gold, g0, "기기에서 지급하지 않는다")
	# 224 §7-1: 기기 추정 보상을 바로, 옆에 작은 로딩
	assert_false(s.result_overlay.reward_label.visible)
	assert_true(s.result_overlay.reward_gold_label.visible)
	assert_true(s.result_overlay.reward_spinner.visible)
	assert_true(s.reward_model.pending)
	assert_true(s.result_overlay.double_button.disabled, "응답 전 2배 막힘")
	assert_false(s.result_overlay.lobby_button.disabled, "로비로는 된다")
	app.ctx.advance(0.016)
	var m: Dictionary = _metas(mc).back()
	assert_eq(m["op"], "match_result")
	assert_eq(m["match_id"], "S1")
	assert_eq(m["forfeit"], false)
	assert_eq(int(m["recording"]["final_turn"]), s.session.turn)
	assert_eq(m["recording"]["config"]["seed_value"], 4321)
	assert_eq(int(m["result"]["outcome"]), s.session.sim.state.outcome, "224 §3-1 청구")
	assert_eq(int(m["result"]["wave_reached"]), s.session.sim.state.wave.number)
	_reply(mc, true, {"reward": {"gold": 123, "xp": 4}}, 123)
	assert_eq(app.ctx.profile.gold, g0 + 123, "서버 프로필")
	assert_true(s.result_overlay.reward_gold_label.text.contains("123"))
	assert_false(s.result_overlay.reward_spinner.visible, "확정")
	assert_false(s.result_overlay.double_button.disabled)


func test_server_reward_failure_shows_failed() -> void:
	var r := _server_solo()
	var s: MatchScreen = r[0]
	_finish(s)
	app.ctx.advance(0.016)
	_reply(r[1], false, {"code": "VERIFY_FAILED"})
	assert_eq(s.result_overlay.reward_label.text, tr("REWARD_FAILED"))
	assert_true(s.result_overlay.double_button.disabled)


func test_server_double_reward_goes_to_server() -> void:
	var r := _server_solo()
	var s: MatchScreen = r[0]
	var mc: FakeServerConnection = r[1]
	_finish(s)
	app.ctx.advance(0.016)
	_reply(mc, true, {"reward": {"gold": 123, "xp": 4}}, 123)
	var g1 := app.ctx.profile.gold
	s.result_overlay.double_button.pressed.emit()
	assert_eq(app.ctx.profile.gold, g1, "기기에서 지급하지 않는다")
	assert_true(s.result_overlay.double_button.disabled, "응답을 기다린다")
	app.ctx.advance(0.016)
	var m: Dictionary = _metas(mc).back()
	assert_eq([m["op"], m["kind"], m["match_id"]], ["ad_reward", "double_reward", "S1"])
	var extra := [{"kind": "cards", "amount": 2, "unit_id": "silicon"}]
	_reply(mc, true, {"reward": {"gold": 123, "xp": 0, "items": extra}, "items": extra}, 123)
	assert_eq(app.ctx.profile.gold, g1 + 123)
	assert_eq(s.result_overlay.double_button.text, tr("DOUBLED"))
	assert_true(s.result_overlay.reward_gold_label.text.contains("246"))
	assert_eq(s.reward_model.extra_items, extra, "266: 더 받은 카드")
	assert_eq(s.result_overlay.reward_cards_label.text, tr("REWARD_CARDS").format({"n": 2}), "카드 줄에 보인다")


func test_server_solo_forfeit_toasts_after_reply() -> void:
	var r := _server_solo()
	var s: MatchScreen = r[0]
	var mc: FakeServerConnection = r[1]
	for i in 400:
		s.step(0.05)
		if s.session.sim.state.wave.number >= 2:
			break
	s.session.sim.state.wave.number = 8
	s.leave()
	s.confirm.ok_button.pressed.emit()
	assert_true(app.current is LobbyScreen)
	var l := app.current as LobbyScreen
	assert_false(l.toast.visible, "응답 전")
	app.ctx.advance(0.016)
	var m: Dictionary = _metas(mc).back()
	assert_eq(m["op"], "match_result")
	assert_eq(m["forfeit"], true)
	_reply(mc, true, {"reward": {"gold": 50, "xp": 3}}, 50)
	assert_true(l.toast.visible)
	assert_eq(l.toast.text_label.text, tr("REWARD_GOLD").format({"n": 50}) + " · " + tr("REWARD_XP").format({"n": 3}))


func _server_coop() -> Array:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.battle_tab.random_button.pressed.emit()
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": 1, "config": CONFIG, "delay": 3})
	lobby.step(0.016)
	lobby.step(MatchmakingOverlay.FOUND_SEC + 0.01)  # 성사 판 (272 §4-5)
	return [app.current as MatchScreen, mc]


func test_server_coop_end_uploads_match_result() -> void:
	var r := _server_coop()
	var s: MatchScreen = r[0]
	assert_eq(s.server_match_id, "m")
	s.session.sim.state.outcome = SimConst.Outcome.WIN
	s._on_overlay_event({"type": SimConst.Ev.OUTCOME})
	app.ctx.advance(0.016)
	var m: Dictionary = _metas(r[1]).back()
	assert_eq(m["op"], "match_result")
	assert_eq(m["match_id"], "m")
	assert_eq(m["forfeit"], false)


func test_server_coop_leave_uploads_nothing() -> void:
	var r := _server_coop()
	var s: MatchScreen = r[0]
	s.leave()
	s.confirm.ok_button.pressed.emit()
	app.ctx.advance(0.016)
	assert_eq(_metas(r[1]), [], "협동 나가기 = 보상 없음")


func test_server_box_open_goes_to_server() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.select_tab(LobbyScreen.TAB_SHOP)
	app.ctx.profile.diamonds = 100
	lobby.shop_tab.refresh()
	lobby.shop_tab.box_open_buttons["normal"].pressed.emit()
	assert_eq(app.ctx.profile.diamonds, 100, "기기에서 열지 않는다")
	app.ctx.advance(0.016)
	var m: Dictionary = _metas(mc).back()
	assert_eq([m["op"], m["box"], m["n"]], ["box_open", "normal", 1])
	var items := [{"kind": "gold", "amount": 10}, {"kind": "gold", "amount": 20}, {"kind": "relic_shards", "amount": 1, "facility_id": "gold_wire"}]
	_reply(mc, true, {"items": items})
	assert_true(lobby.box_result.visible)
	assert_eq(lobby.box_result.rows.size(), 3)


func test_server_upgrade_goes_to_server() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	var id: String = app.ctx.defs.units[0].id
	app.ctx.profile.cards[id] = 999
	app.ctx.profile.gold = 999999
	var lv := app.ctx.profile.unit_level(id)
	lobby.unit_detail.show_unit(id)
	lobby.unit_detail.upgrade_button.pressed.emit()
	assert_eq(app.ctx.profile.unit_level(id), lv, "기기에서 올리지 않는다")
	app.ctx.advance(0.016)
	var m: Dictionary = _metas(mc).back()
	assert_eq([m["op"], m["unit"]], ["unit_upgrade", id])


## 293 §3·§5 (리뷰): 채우기는 본 코어 값을 같이 보내고, 답이 올 때까지 두 버튼을 막는다. PRICE_CHANGED면 프로필을 다시 받고 토스트
func test_server_fill_sends_seen_cost_and_blocks_double_tap() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	var legend := ""
	for u in app.ctx.defs.units:
		if u.grade == SimConst.Grade.LEGENDARY:
			legend = u.id
			break
	app.ctx.profile.cards.erase(legend)
	app.ctx.profile.cores = 10
	app.ctx.profile.gold = 999999
	var d := lobby.unit_detail
	d.show_unit(legend)
	d.fill_button.pressed.emit()
	assert_true(d.fill_button.disabled and d.upgrade_button.disabled, "답을 기다리는 동안 막힘")
	d.fill_button.pressed.emit()
	app.ctx.advance(0.016)
	var ups := _metas(mc).filter(func(m: Dictionary) -> bool: return m["op"] == "unit_upgrade")
	assert_eq(ups.size(), 1, "두 번 눌러도 요청은 하나")
	assert_eq([ups[0]["cores"], ups[0]["cost"]], [true, 1])
	var gets := mc.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_get").size()
	_reply(mc, false, {"code": "PRICE_CHANGED"})
	assert_false(d.busy)
	assert_eq(lobby.toast.text_label.text, tr("PRICE_CHANGED"))
	app.ctx.advance(0.016)
	assert_gt(mc.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_get").size(), gets, "프로필 다시 받기")


func test_server_offline_action_toasts() -> void:
	var lobby := _lobby()
	var mc := _boot_meta()
	lobby.select_tab(LobbyScreen.TAB_SHOP)
	app.ctx.profile.diamonds = 100
	lobby.shop_tab.refresh()
	lobby.shop_tab.box_open_buttons["normal"].pressed.emit()
	app.ctx.advance(0.016)
	mc.simulate_close()
	app.ctx.advance(0.016)
	assert_true(lobby.toast.visible)
	assert_eq(lobby.toast.text_label.text, tr("SERVER_UNREACHABLE"))


func test_reward_answered_after_leaving_result_toasts_in_lobby() -> void:
	var r := _server_solo()
	var s: MatchScreen = r[0]
	_finish(s)
	app.ctx.advance(0.016)
	s.result_overlay.lobby_button.pressed.emit()
	var l := app.current as LobbyScreen
	assert_not_null(l)
	_reply(r[1], true, {"reward": {"gold": 77, "xp": 2, "items": [{"kind": "gold", "amount": 3}]}}, 80)
	assert_true(l.toast.visible)
	assert_eq(l.toast.text_label.text, tr("REWARD_GOLD").format({"n": 77}) + " · " + tr("REWARD_XP").format({"n": 2}))
	# 224 §7-2: 골드 알약 +N (상자 골드 포함)
	assert_true(l.diamond_gain_label.visible)
	assert_eq(l.diamond_gain_label.text, "+80")
	l.step(LobbyScreen.GAIN_TIME + 0.1)
	assert_false(l.diamond_gain_label.visible)


## 224 §7-1·§7-2: 보류 답 — 결과 창은 보류 글자, 로비에서 받으면 보류 토스트
func test_server_reward_held() -> void:
	var r := _server_solo()
	var s: MatchScreen = r[0]
	_finish(s)
	app.ctx.advance(0.016)
	_reply(r[1], false, {"code": "HELD"})
	assert_true(s.reward_model.held)
	assert_eq(s.result_overlay.reward_label.text, tr("REWARD_HELD"))
	assert_true(s.result_overlay.double_button.disabled)


func test_server_reward_held_after_leaving_toasts() -> void:
	var r2 := _server_solo()
	var s2: MatchScreen = r2[0]
	_finish(s2)
	app.ctx.advance(0.016)
	s2.result_overlay.lobby_button.pressed.emit()
	var l := app.current as LobbyScreen
	_reply(r2[1], false, {"code": "HELD"})
	assert_eq(l.toast.text_label.text, tr("REWARD_HELD_TOAST"))


## 8q 리뷰 I1: 협동 판의 웨이퍼는 서버가 판 연결로 쓴다. 로비로 돌아오면 서버 프로필을 다시 받아 알약을 맞춘다
func test_server_lobby_return_refreshes_profile() -> void:
	_lobby()
	var mc := _boot_meta()
	var gets := func() -> int: return mc.sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_get").size()
	var n0: int = gets.call()
	app.show_lobby()
	app.ctx.advance(0.016)
	assert_eq(gets.call(), n0 + 1)


## 8q 리뷰 M5: 서버 매칭이 NO_WAFERS로 거절하면 매칭 창을 닫고 웨이퍼 창
func test_server_random_no_wafers_opens_wafer_overlay() -> void:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	assert_true(lobby.matchmaking.visible)
	_conn().push({"t": "error", "code": "NO_WAFERS"})
	lobby.step(0.016)
	assert_false(lobby.matchmaking.visible)
	assert_true(lobby.wafer_overlay.visible)


func test_server_friend_no_wafers_opens_wafer_overlay() -> void:
	var lobby := _lobby()
	lobby.battle_tab.friend_button.pressed.emit()
	lobby.friend_room._on_create()
	_conn().push({"t": "error", "code": "NO_WAFERS"})
	lobby.step(0.016)
	assert_false(lobby.friend_room.visible)
	assert_true(lobby.wafer_overlay.visible)
