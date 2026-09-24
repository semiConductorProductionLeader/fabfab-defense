extends GutTest
## 구현사항 25 §6: 서버 매칭으로 판 열기·나가기·연결 끊김 (가짜 연결)

const PATH := "user://test_server_profile.json"
const E := 1788220800
const CONFIG := {"seed_value": 4321, "difficulty": 0, "solo": false, "facility_bonus": [0, 0], "max_speed": [2, 2], "unit_meta_levels": [{}, {}]}

var app: App
var conns: Array = []


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _app(args: PackedStringArray) -> App:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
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


func _lobby(args := PackedStringArray(["--server=ws://test:8080/ws"])) -> LobbyScreen:
	app = _app(args)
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
	assert_eq(_conn().sent[1]["t"], "find_random")
	assert_eq(_conn().sent[1]["meta"], ServerProtocol.meta_of(app.ctx.profile, app.ctx.meta, app.ctx.defs, app.ctx.now()))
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


func test_connection_lost_goes_lobby_with_notice() -> void:
	var s := _server_match()
	s.step(0.05)
	_conn().simulate_close()
	s.step(0.05)
	var lobby := app.current as LobbyScreen
	assert_not_null(lobby, "끊기면 로비로")
	assert_true(lobby.toast.visible)
	assert_eq(lobby.toast.text_label.text, tr("SERVER_DISCONNECTED"))


func test_connection_lost_after_end_stays() -> void:
	var s := _server_match()
	s.session.sim.state.outcome = SimConst.Outcome.WIN
	_conn().simulate_close()
	s.step(0.05)
	assert_true(app.current is MatchScreen, "판이 끝난 뒤에는 그대로")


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
