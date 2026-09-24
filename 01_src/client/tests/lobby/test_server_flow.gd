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


func _server_match(player: int = 1) -> MatchScreen:
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	_conn().push({"t": "matched", "match_id": "m", "token": "x", "player": player, "config": CONFIG, "delay": 3})
	lobby.step(0.016)
	return app.current as MatchScreen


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
	assert_eq(_conn().sent[2]["meta"], ServerProtocol.meta_of(app.ctx.profile, app.ctx.meta, app.ctx.defs, app.ctx.now()))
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
	_conn().push({"t": "rejoined", "player": 0, "delay": 3, "snapshot": _min_snapshot()})
	lobby.step(0.016)
	var s := app.current as MatchScreen
	assert_not_null(s)
	assert_eq(s.session.local_player, 0)
	assert_eq(s.session.turn, 0)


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


## 29 §5: 앱이 멈추면 프로필을 바로 올린다
func test_pause_flushes_profile_sync() -> void:
	_lobby()
	assert_not_null(app.ctx.sync)
	var before := conns.size()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(conns.size(), before + 1, "동기화 연결을 연다")
	var puts: Array = (conns.back() as FakeServerConnection).sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_put")
	assert_eq(puts.size(), 1)
	assert_eq(puts[0]["rev"], app.ctx.profile.rev)


func test_app_process_advances_sync() -> void:
	_lobby()
	app.auto_process = true
	app._process(0.016)
	assert_eq((conns.back() as FakeServerConnection).sent.map(func(m: Dictionary) -> String: return m["t"]),
		["hello", "register", "profile_get"], "부팅 동기화")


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
