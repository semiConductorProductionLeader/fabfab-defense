extends GutTest
## 구현사항 337 §4: Firebase로 보내는 이벤트 자리 (튜토리얼 시작·끝, 판 시작, 10웨이브). 서버와 상관없이 보낸다

const PATH := "user://test_analytics_hooks_profile.json"
const E := 1788220800

var app: App


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## 서버 없는 앱 (Firebase는 서버 모드가 아니어도 보낸다)
func _app(tutorial_done: bool) -> App:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	if tutorial_done:
		c.profile.settings["guide_done"] = true
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	return a


func _names() -> Array:
	return app.ctx.analytics.sent.map(func(e: Dictionary) -> String: return e["name"])


func _lobby() -> LobbyScreen:
	(app.current as TitleScreen).tap()
	var l := app.current as LobbyScreen
	l.step(0.016)
	return l


func test_tutorial_begin_and_complete() -> void:
	app = _app(false)
	_lobby().battle_tab.solo_button.pressed.emit()  # 튜토리얼 판
	var s := app.current as MatchScreen
	assert_true(s.tutorial)
	assert_eq(_names(), ["tutorial_begin"], "튜토리얼 판은 fab_match_start가 아니다")
	s.step(0.05)
	s.guide.skip_all()
	s.step(0.05)
	s.session.kills += 1  # 344 §3-1: 끝 단계에서 적이 쓰러짐
	s.step(0.05)
	assert_true(s.tutorial_over)
	assert_eq(_names(), ["tutorial_begin", "tutorial_complete"])


func test_tutorial_skip_sends_no_complete() -> void:
	app = _app(false)
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	s.step(0.05)
	s._quit_tutorial()
	assert_eq(_names(), ["tutorial_begin"], "건너뛰기는 완료가 아니다 (§4)")


func test_solo_match_start_and_wave10() -> void:
	app = _app(true)
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	assert_false(s.tutorial)
	assert_eq(app.ctx.analytics.sent, [{"name": "fab_match_start", "params": {"mode": "solo"}}])
	s.step(0.05)
	var w := s.session.sim.state.wave
	w.number = 10
	s._track_wave()
	assert_false(_names().has("fab_wave10"), "9웨이브까지 깸")
	w.number = 12
	s._track_wave()
	assert_eq(_names().count("fab_wave10"), 1, "10웨이브를 깬 순간 한 번 (11을 건너뛰어도)")
	assert_eq(app.ctx.analytics.sent.back()["params"], {"mode": "solo"})
	s._track_wave()
	assert_eq(_names().count("fab_wave10"), 1)


func test_tutorial_wave10_not_sent() -> void:
	app = _app(false)
	_lobby().battle_tab.solo_button.pressed.emit()
	var s := app.current as MatchScreen
	s.step(0.05)  # 처음 볼 때 지금 값(0)을 잡는다
	s.session.sim.state.wave.number = 12
	s._track_wave()
	assert_false(_names().has("fab_wave10"), "튜토리얼 판은 보내지 않는다")


func test_random_match_start() -> void:
	app = _app(true)
	var lobby := _lobby()
	lobby.battle_tab.random_button.pressed.emit()
	lobby.step(1.0)
	lobby.step(2.1)
	assert_true(app.current is MatchScreen)
	assert_eq(app.ctx.analytics.sent, [{"name": "fab_match_start", "params": {"mode": "random"}}])
