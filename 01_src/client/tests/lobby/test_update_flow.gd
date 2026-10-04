extends GutTest
## 구현사항 291 §5: 서버 앱 버전 정책 → 강제·권장 업데이트 창 (App 맨 위), 서버 없음이면 아무것도

const PATH := "user://test_update_profile.json"
const E := 1788220800
const SERVER := "--server=ws://test:8080/ws"

var app: App
var conns: Array = []
var quits := 0
var opened: Array = []


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _app(args: PackedStringArray, os_name := "iOS", version := "1.0.0") -> App:
	conns = []
	quits = 0
	opened = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	c.os_name = os_name
	c.app_update.app_version = version
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	a.quit_fn = func() -> void: quits += 1
	a.store_open_fn = func(u: String) -> Error:
		opened.append(u)
		return OK
	add_child_autofree(a)
	a.boot(args)
	app = a
	return a


## 메타 연결을 열고 서버 메시지를 넣는다
func _server_says(m: Dictionary) -> void:
	app.ctx.advance(0.016)
	(conns[0] as FakeServerConnection).push(m)
	app.ctx.advance(0.016)


func _on_top() -> bool:
	return app.get_child(app.get_child_count() - 1) == app.update_overlay


func test_forced_at_title_blocks_and_stays_on_top() -> void:
	_app([SERVER])
	assert_true(app.current is TitleScreen)
	_server_says({"t": "welcome", "app": {"ios": {"min": "1.0.1", "latest": "1.0.2"}, "android": {}}})
	assert_not_null(app.update_overlay)
	assert_true(app.update_overlay.is_forced())
	assert_true(_on_top())
	assert_false(app.update_overlay.later_button.visible, "나중에 없음")
	assert_false(app.update_overlay.close_button.visible, "X 없음")
	assert_eq(app.update_overlay.desc_label.text, tr("UPDATE_FORCED_DESC"))
	assert_ne(tr("UPDATE_FORCED_DESC"), "UPDATE_FORCED_DESC", "글이 있다")
	app.update_overlay.close()  # 바깥 누름과 같은 길
	assert_true(app.update_overlay.is_forced(), "닫히지 않는다")
	app.back()
	assert_eq(quits, 1, "뒤로 가기 = 앱 끄기")
	app.show_lobby()
	assert_true(app.update_overlay.is_forced(), "로비로 가도")
	assert_true(_on_top(), "화면을 바꿔도 맨 위")
	app.update_overlay.update_button.pressed.emit()
	assert_eq(opened, ["itms-apps://apps.apple.com/app/id6816638757"])
	assert_true(app.update_overlay.is_forced(), "스토어에 갔다 와도 그대로")


func test_forced_lifts_when_policy_lowered() -> void:
	_app([SERVER])
	_server_says({"t": "welcome", "app": {"ios": {"min": "1.0.1"}}})
	assert_true(app.update_overlay.is_forced())
	(conns[0] as FakeServerConnection).push({"t": "welcome"})
	app.ctx.advance(0.016)
	assert_true(app.update_overlay.is_forced(), "app 없는 welcome은 정책을 바꾸지 않는다")
	(conns[0] as FakeServerConnection).push({"t": "welcome", "app": {"ios": {"min": "1.0.0"}}})
	app.ctx.advance(0.016)
	assert_false(app.update_overlay.visible, "운영자가 min을 내렸다")


func test_recommend_once_per_run() -> void:
	_app([SERVER], "Android")
	_server_says({"t": "welcome", "app": {"android": {"latest": "1.0.3"}}})
	assert_true(app.update_overlay.visible)
	assert_eq(app.update_overlay.mode, "recommend")
	assert_true(app.update_overlay.later_button.visible)
	assert_eq(app.update_overlay.desc_label.text, tr("UPDATE_RECOMMEND_DESC"))
	app.update_overlay.later_button.pressed.emit()
	assert_false(app.update_overlay.visible)
	(conns[0] as FakeServerConnection).push({"t": "welcome", "app": {"android": {"latest": "1.0.4"}}})
	app.ctx.advance(0.016)
	app.show_lobby()
	assert_false(app.update_overlay.visible, "이번 실행에서는 한 번")


func test_recommend_update_opens_store_and_closes() -> void:
	_app([SERVER], "Android")
	_server_says({"t": "welcome", "app": {"android": {"latest": "1.0.3"}}})
	app.show_lobby()
	assert_true(app.update_overlay.visible, "보이는 권장 창은 로비로 가도 그대로")
	app.update_overlay.update_button.pressed.emit()
	assert_eq(opened, ["market://details?id=com.factoryjam.fabfabdefense"])
	assert_false(app.update_overlay.visible)


func test_recommend_back_is_later() -> void:
	_app([SERVER], "Android")
	_server_says({"t": "welcome", "app": {"android": {"latest": "1.0.3"}}})
	app.back()
	assert_false(app.update_overlay.visible)
	assert_eq(quits, 0)


func test_auth_failed_carries_policy() -> void:
	_app([SERVER])
	_server_says({"t": "error", "code": "AUTH_FAILED", "app": {"ios": {"min": "2.0"}}})
	assert_true(app.update_overlay.is_forced(), "로그인 못 하는 앱도")


func test_other_platform_and_newer_app_see_nothing() -> void:
	_app([SERVER], "iOS", "1.0.2")
	_server_says({"t": "welcome", "app": {"ios": {"min": "1.0.1", "latest": "1.0.2"}, "android": {"min": "9.0"}}})
	assert_true(app.update_overlay == null or not app.update_overlay.visible)


func test_not_during_match_then_on_lobby() -> void:
	_app([SERVER])
	(app.current as TitleScreen).tap()
	app.start_match("tutorial")
	assert_true(app.current is MatchScreen)
	_server_says({"t": "welcome", "app": {"ios": {"min": "1.0.1"}}})
	assert_true(app.ctx.app_update.forced())
	assert_true(app.update_overlay == null or not app.update_overlay.visible, "판 도중에는 띄우지 않는다")
	app.show_lobby()
	assert_true(app.update_overlay.is_forced(), "로비로 오면")


func test_offline_nothing() -> void:
	_app([], "iOS")
	assert_null(app.ctx.server, "서버 없음")
	app.ctx.advance(0.016)
	(app.current as TitleScreen).tap()
	assert_false(app.ctx.app_update.forced())
	assert_null(app.update_overlay)


## 291 §5-4: UPDATE_REQUIRED + 받을 새 버전(latest)이 있으면 강제 창 (판 시작 거절)
func test_update_required_with_newer_version_forces() -> void:
	_app([SERVER])
	_server_says({"t": "welcome", "app": {"ios": {"latest": "1.0.1"}}})
	app.update_overlay.later_button.pressed.emit()
	app.show_lobby()
	var l := app.current as LobbyScreen
	l.battle_tab.random_button.pressed.emit()
	assert_true(l.matchmaking.visible)
	l._on_match_failed("UPDATE_REQUIRED")
	assert_false(l.matchmaking.visible, "매칭 창 닫힘")
	assert_true(app.update_overlay.is_forced())
	assert_true(_on_top())


## 291 §5-4: 받을 새 버전을 모르면 강제하지 않는다 (예전 안내)
func test_update_required_without_newer_version_keeps_message() -> void:
	_app([SERVER])
	_server_says({"t": "welcome", "app": {"ios": {"latest": "1.0.0"}}})
	app.show_lobby()
	var l := app.current as LobbyScreen
	l._on_match_failed("UPDATE_REQUIRED")
	assert_false(app.ctx.app_update.forced())
	assert_true(app.update_overlay == null or not app.update_overlay.visible)


## 로비의 떠오르는 재화 글(z 2)보다 위에 그린다
func test_overlay_draws_above_gain_label() -> void:
	_app([SERVER])
	_server_says({"t": "welcome", "app": {"ios": {"min": "1.0.1"}}})
	app.show_lobby()
	var l := app.current as LobbyScreen
	assert_gt(app.update_overlay.z_index, l.diamond_gain_label.z_index)
