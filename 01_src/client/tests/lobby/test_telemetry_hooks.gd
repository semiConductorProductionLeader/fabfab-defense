extends GutTest
## 구현사항 262 §3: 플레이 기록을 남기는 곳 (앱 시작·화면·튜토리얼·판 시작·매칭 창)

const PATH := "user://test_telemetry_hooks_profile.json"
const E := 1788220800

var app: App


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## 서버 없는 앱인데 기록만 켠다 (보내지 않는 ServerMeta — advance를 부르지 않는다)
func _app() -> App:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.telemetry.server = ServerMeta.new("ws://test/ws", AccountStore.new())
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	return a


func _events(n: String) -> Array:
	return app.ctx.telemetry._queue.filter(func(e: Dictionary) -> bool: return e["n"] == n)


func _keys(n: String) -> Array:
	return _events(n).map(func(e: Dictionary) -> String: return e["k"])


func _lobby() -> LobbyScreen:
	(app.current as TitleScreen).tap()
	var l := app.current as LobbyScreen
	l.step(0.016)
	return l


func test_boot_title_and_lobby() -> void:
	app = _app()
	assert_eq(_keys("app_open"), [TranslationServer.get_locale()])
	assert_eq(_events("app_open")[0]["k2"], "first", "이 설치에서 처음 (메모리 기록이라 파일은 없음)")
	assert_eq(_keys("screen"), ["title"])
	_lobby()
	assert_eq(_keys("screen"), ["title", "lobby"])


func test_pause_writes_session_end() -> void:
	app = _app()
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(_events("session_end").size(), 1)


func test_tutorial_start_steps_and_done() -> void:
	app = _app()
	_lobby().battle_tab.solo_button.pressed.emit()  # 332 §2: 튜토리얼 전 큰 버튼
	var s := app.current as MatchScreen
	assert_true(s.tutorial)
	assert_eq(_keys("match_start"), ["tutorial"])
	assert_eq(_keys("tutorial"), ["start"])
	assert_eq(_events("tutorial")[0]["v"], 0)
	s.step(0.05)
	s.guide.skip_all()
	s.step(0.05)
	assert_eq(_keys("tutorial").slice(1), MatchGuide.TUTORIAL_STEPS, "단계마다 한 번, 순서대로")
	assert_eq(_events("tutorial")[3]["v"], 2, "단계 순서")
	s.session.kills += 1  # 344 §3-1: 끝 단계에서 적이 쓰러짐
	s.step(0.05)
	assert_true(s.tutorial_over)
	assert_eq(_keys("tutorial").back(), "done")
	assert_eq(_events("tutorial").back()["v"], MatchGuide.TUTORIAL_STEPS.size())


func test_tutorial_skip() -> void:
	app = _app()
	_lobby().battle_tab.solo_button.pressed.emit()  # 332 §2: 튜토리얼 전 큰 버튼
	var s := app.current as MatchScreen
	s.step(0.05)
	s._quit_tutorial()
	assert_eq(_keys("tutorial"), ["start", "skip"])
	assert_eq(_events("tutorial").back()["v"], 0)


func test_random_matching_wait_results() -> void:
	app = _app()
	var m := _lobby().matchmaking
	m.begin()
	m.close()
	m.close()
	assert_eq(_events("match_wait").size(), 1, "한 번만")
	assert_eq(_events("match_wait")[0]["k"], "random")
	assert_eq(_events("match_wait")[0]["k2"], "cancel")
	m.begin()
	m.solo_button.pressed.emit()
	assert_eq(_events("match_wait").map(func(e: Dictionary) -> String: return e["k2"]), ["cancel", "solo"],
		"혼자 시작은 취소로 따로 적지 않는다")
	m.begin()
	m._on_failed("MATCH_FAILED")
	m.close()
	assert_eq(_events("match_wait").back()["k2"], "fail")
	assert_eq(_events("match_wait").size(), 3)


func test_friend_room_wait_results() -> void:
	app = _app()
	var f := _lobby().friend_room
	f.begin()
	f.close()
	assert_eq(_events("match_wait").size(), 0, "방을 만들기 전 닫음은 기다림이 아니다")
	f.begin()
	f._on_create()
	f.close()
	assert_eq(_events("match_wait")[0]["k"], "friend_host")
	assert_eq(_events("match_wait")[0]["k2"], "cancel")
	f.begin()
	f.code_edit.text = "ABCDE"
	f._on_join()
	f._on_failed("ROOM_NOT_FOUND")
	assert_eq(_events("match_wait").back()["k"], "friend_join")
	assert_eq(_events("match_wait").back()["k2"], "fail")


func test_offline_app_records_nothing() -> void:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	(a.current as TitleScreen).tap()
	assert_eq(c.telemetry.pending_count(), 0, "서버 없음 → 기록 없음")


## 335 §4: 판 도중 깬 웨이브가 1·3·5의 배수가 될 때 wave 한 줄 (모드·깬 웨이브). 판을 처음 볼 때는 지금 값만 잡는다
func test_wave_marks_during_match() -> void:
	assert_true(MatchScreen.wave_mark(1) and MatchScreen.wave_mark(3) and MatchScreen.wave_mark(5) and MatchScreen.wave_mark(20))
	assert_false(MatchScreen.wave_mark(0) or MatchScreen.wave_mark(2) or MatchScreen.wave_mark(4) or MatchScreen.wave_mark(11))
	app = _app()
	_lobby().battle_tab.solo_button.pressed.emit()  # 튜토리얼 판
	var s := app.current as MatchScreen
	s.step(0.05)
	assert_eq(_events("wave"), [], "시작할 때는 적지 않는다")
	var w := s.session.sim.state.wave
	w.number = 2
	s._track_wave()
	w.number = 3
	s._track_wave()
	w.number = 6
	s._track_wave()
	assert_eq(_keys("wave"), ["tutorial", "tutorial", "tutorial"])
	assert_eq(_events("wave").map(func(e: Dictionary) -> int: return e["v"]), [1, 3, 5], "2·4는 건너뛴다, 건너뛴 웨이브의 표시는 채운다")
	s._track_wave()
	assert_eq(_events("wave").size(), 3, "같은 웨이브는 한 번")
