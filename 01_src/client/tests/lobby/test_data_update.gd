extends GutTest
## 구현사항 329 §4-4~§4-6: 서버가 알린 데이터 받기·검사, 로비를 새로 열 때 바꾸기, 미루기, 앱 데이터로 돌아가기 (가짜 연결)

const H := preload("res://tests/session/test_data_hot_update.gd")
const PATH := "user://test_data_update_profile.json"
const RESUME := "user://test_data_update_resume.json"
const ROOT := "user://test_data_update_cache/"
const URL := "ws://test:8080/ws"
const E := 1788220800

var conns: Array = []


func after_each() -> void:
	await wait_process_frames(2)
	DataFiles.use_dir(DataFiles.DIR)
	DataCache.new(ROOT).clear_all()
	for f in [PATH, PATH + ".tmp", RESUME]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _conn() -> FakeServerConnection:
	return conns.back()


func _make() -> MetaContext:
	conns = []
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E, rng)
	c.profile.settings["guide_done"] = true
	c.profile.settings["nick_intro_done"] = true
	c.profile.nick_intro_seen = true
	c.resume.path = RESUME
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.data_cache = DataCache.new(ROOT)
	return c


## 서버에 붙은 MetaContext (부팅 profile_get까지 끝남)
func _ctx() -> MetaContext:
	var c := _make()
	c.use_server(URL)
	_answer_boot(c)
	return c


func _answer_boot(c: MetaContext) -> void:
	c.advance(0.016)
	_conn().push({"t": "welcome"})
	_conn().push({"t": "registered", "account_id": "ABCDEFGHJK", "secret": "s"})
	_conn().push({"t": "profile", "rev": 1, "data": c.profile.to_dict()})
	c.advance(0.016)


func _data_gets() -> Array:
	var out := []
	for fc: FakeServerConnection in conns:
		for m: Dictionary in fc.sent:
			if m.get("op", "") == "data_get":
				out.append(m)
	return out


## 서버가 welcome에 v를 알리고 data_get에 묶음으로 답한다
func _offer(c: MetaContext, files: Dictionary) -> String:
	var v := H.version_of(files)
	var before := _data_gets().size()
	_conn().push({"t": "welcome", "data": v})
	c.advance(0.016)
	assert_eq(_data_gets().size(), before + 1, "data_get")
	var q: Dictionary = _data_gets().back()
	assert_eq(q["version"], v)
	_conn().push({"t": "meta_result", "id": q["id"], "ok": true, "bundle": {"v": v, "z": DataBundle.encode(files)}})
	c.advance(0.016)
	return v


func test_fetches_checks_and_applies_when_lobby_opens() -> void:
	var c := _ctx()
	var app_version := ServerProtocol.logic_version()
	var changed: Array = []
	c.data_changed.connect(func(v: String) -> void: changed.append(v))
	var first := _conn()
	var v := _offer(c, H.tweaked())
	assert_eq(c.pending_data_version(), v, "받아 두기만")
	assert_eq(ServerProtocol.logic_version(), app_version, "아직 바꾸지 않는다")
	assert_eq(c.defs.rules.start_coins, H.app_coins())
	assert_true(c.apply_pending_data())
	assert_eq(ServerProtocol.logic_version(), v)
	assert_eq(c.defs.rules.start_coins, H.app_coins() + 15, "Defs를 새로")
	assert_eq(c.raw["rules"]["start_coins"], H.app_coins() + 15)
	assert_eq(c.pending_data_version(), "")
	assert_eq(changed, [v])
	assert_true(c.data_cache.is_booting(), "로비까지 가면 지운다")
	assert_true(first.is_closed(), "메타 연결을 닫는다")
	c.refresh_profile()
	c.advance(0.016)
	assert_ne(_conn(), first)
	assert_eq(_conn().sent[0]["t"], "hello")
	assert_eq(_conn().sent[0]["version"], v, "새 hello는 새 판 버전")
	c.data_boot_done()
	assert_false(c.data_cache.is_booting())
	# 다음 실행: 저장한 데이터로 켠다
	DataFiles.use_dir(DataFiles.DIR)
	assert_eq(DataCache.new(ROOT).pick(), v)


func test_apply_waits_for_resumable_match_and_busy_connection() -> void:
	var c := _ctx()
	var v := _offer(c, H.tweaked())
	c.resume.save(URL, "m1", "tok", 0)
	assert_false(c.apply_pending_data(), "돌아갈 판은 같은 판 버전이어야 한다")
	c.resume.clear()
	c.server.request("mail_list", {}, func(_ok: bool, _m: Dictionary) -> void: pass)
	c.advance(0.016)
	assert_false(c.apply_pending_data(), "답을 기다리는 요청")
	assert_eq(c.pending_data_version(), v, "다음 로비로 미룬다")
	_conn().push({"t": "meta_result", "id": int(_conn().sent.back()["id"]), "ok": true, "mails": []})
	c.advance(0.016)
	assert_true(c.apply_pending_data())
	assert_eq(ServerProtocol.logic_version(), v)


func test_server_back_on_app_data_returns_to_app_data() -> void:
	var c := _ctx()
	_offer(c, H.tweaked())
	assert_true(c.apply_pending_data())
	c.data_boot_done()
	var app_version := ServerProtocol.version_of(DataFiles.embedded_hash())
	c.refresh_profile()
	c.advance(0.016)
	var n := _data_gets().size()
	_conn().push({"t": "welcome", "data": app_version})
	c.advance(0.016)
	assert_eq(_data_gets().size(), n, "앱 데이터는 받을 필요 없다")
	assert_eq(c.pending_data_version(), app_version)
	_conn().push({"t": "profile", "rev": 2, "data": c.profile.to_dict()})
	c.advance(0.016)
	assert_true(c.apply_pending_data())
	assert_true(DataFiles.is_embedded())
	assert_eq(c.defs.rules.start_coins, H.app_coins())
	assert_false(DirAccess.dir_exists_absolute(ROOT), "저장을 지운다")


func test_same_failed_and_rejected_versions_are_not_asked_again() -> void:
	var c := _ctx()
	_conn().push({"t": "welcome", "data": ServerProtocol.logic_version()})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 0, "같은 버전")
	_conn().push({"t": "welcome", "data": "p5-123"})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 0, "다른 PROTOCOL은 이 앱 코드로 못 쓴다")
	# 없음 → 이번 실행에 다시 묻지 않는다
	_conn().push({"t": "welcome", "data": "p7-77"})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 1)
	_conn().push({"t": "meta_result", "id": _data_gets().back()["id"], "ok": false, "code": "NOT_FOUND"})
	c.advance(0.016)
	_conn().push({"t": "welcome", "data": "p7-77"})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 1, "NOT_FOUND는 다시 묻지 않는다")
	# 검사에 걸린 묶음 (새 유닛) → 바꿀 때 검사해 거절, 쓰지 않고 다시 묻지 않는다
	var bad := H.with_json("units.json", func(d: Array) -> void:
		var u: Dictionary = (d[0] as Dictionary).duplicate(true)
		u["id"] = "new_unit_x"
		d.append(u))
	_offer(c, bad)
	assert_eq(c.pending_data_version(), H.version_of(bad), "받을 때는 풀고 해시만 (무거운 검사는 로비 바꾸기 때)")
	assert_false(c.apply_pending_data(), "거절")
	assert_eq(c.pending_data_version(), "")
	assert_true(DataFiles.is_embedded())
	assert_false(DirAccess.dir_exists_absolute(ROOT + H.version_of(bad)), "쓰지 않는다")
	_conn().push({"t": "welcome", "data": H.version_of(bad)})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 2)
	# 깨진 묶음 (해시 틀림) → 받을 때 거절
	var v3 := H.version_of(H.tweaked(3))
	_conn().push({"t": "welcome", "data": v3})
	c.advance(0.016)
	_conn().push({"t": "meta_result", "id": _data_gets().back()["id"], "ok": true,
		"bundle": {"v": v3, "z": DataBundle.encode(H.tweaked(4))}})
	c.advance(0.016)
	assert_eq(c.pending_data_version(), "")
	_conn().push({"t": "welcome", "data": v3})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 3, "해시가 틀린 묶음도 다시 묻지 않는다")


## 345 §7-1: 앞머리(PROTOCOL)가 다른 데이터는 받지 않는다. 1.0.10(p6)이 p7 서버를 만나도 같은 줄(_on_data_version)로
## 거른다 — 여기서는 이 앱(p7)이 더 옛(p6)·더 새(p8) 서버 데이터를 받지 않는 것으로 본다
func test_other_protocol_data_is_never_fetched() -> void:
	var c := _ctx()
	assert_eq(ServerProtocol.version_prefix(), "p7-")
	for v in ["p6-721301699", "p8-1", "p70-1", "7-1"]:
		_conn().push({"t": "welcome", "data": v})
		c.advance(0.016)
	assert_eq(_data_gets().size(), 0, "data_get 없음")
	assert_eq(c.pending_data_version(), "")
	assert_true(DataFiles.is_embedded())


## 리뷰 고침: 그 데이터로 켜다 멈춘 버전(DataCache가 막음)은 받지 않는다
func test_blocked_version_is_not_asked() -> void:
	var c := _ctx()
	var v := H.version_of(H.tweaked())
	c.data_cache.block(v)
	_conn().push({"t": "welcome", "data": v})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 0)
	assert_eq(c.pending_data_version(), "")


## 리뷰 고침: 없음·모양 틀림 말고 다른 실패(로그아웃·서버 오류)는 다음 welcome에 다시 묻는다
func test_other_failures_are_asked_again() -> void:
	var c := _ctx()
	var v := H.version_of(H.tweaked())
	_conn().push({"t": "welcome", "data": v})
	c.advance(0.016)
	_conn().push({"t": "meta_result", "id": _data_gets().back()["id"], "ok": false, "code": "INTERNAL"})
	c.advance(0.016)
	_conn().push({"t": "welcome", "data": v})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 2)


func test_offline_fetch_is_asked_again_on_next_welcome() -> void:
	var c := _ctx()
	var files := H.tweaked()
	var v := H.version_of(files)
	_conn().push({"t": "welcome", "data": v})
	c.advance(0.016)
	assert_eq(_data_gets().size(), 1)
	_conn().simulate_close()  # 끊김 → OFFLINE
	c.advance(0.016)
	assert_eq(c.pending_data_version(), "")
	c.advance(ServerMeta.RETRY_MAX_MS / 1000.0)
	c.advance(0.016)
	_conn().push({"t": "welcome", "data": v})
	_conn().push({"t": "profile", "rev": 2, "data": c.profile.to_dict()})  # 끊김 뒤 다시 받는 프로필
	c.advance(0.016)
	c.advance(0.016)
	assert_eq(_data_gets().size(), 2, "닿지 않음은 다시 묻는다")


func test_show_lobby_applies_pending_data_and_clears_boot_marker() -> void:
	var c := _make()
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray(["--server=" + URL]))
	_answer_boot(c)
	var v := _offer(c, H.tweaked())
	assert_true(a.current is TitleScreen)
	(a.current as TitleScreen).tap()
	assert_true(a.current is LobbyScreen)
	assert_eq(ServerProtocol.logic_version(), v, "로비를 열기 전에 바꾼다")
	assert_eq(c.defs.rules.start_coins, H.app_coins() + 15)
	assert_false(c.data_cache.is_booting(), "로비까지 왔다")
	# 녹화 동료는 앱 데이터로 만든 것 — 받은 데이터 판에서는 동료 봇이 그 자리에서 둔다 (리뷰 고침).
	# 344부터 튜토리얼은 혼자 맵이라 녹화 동료는 가짜 협동 판(매칭이 없는 랜덤)에서 본다
	a.start_match("random")
	var t := (a.current as MatchScreen).session.transport as ReplayTransport
	assert_true(t.live_partner.is_valid())


func test_fake_coop_partner_replays_recording_on_app_data() -> void:
	var c := _make()
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	add_child_autofree(a)
	a.boot(PackedStringArray())
	a.start_match("random")
	var t := (a.current as MatchScreen).session.transport as ReplayTransport
	assert_false(t.live_partner.is_valid(), "앱 데이터면 녹화 그대로")


## 리뷰 고침: 타이틀에서 앱을 끄거나 내리면 켜기 표시를 지운다 (멈춘 것이 아니다 — 다음 실행이 저장을 버리지 않게)
func test_quit_or_pause_clears_boot_marker() -> void:
	var c := _make()
	var a := App.new()
	a.ctx = c
	a.auto_boot = false
	a.auto_process = false
	a.splash_enabled = false
	var quits := [0]
	a.quit_fn = func() -> void: quits[0] += 1
	add_child_autofree(a)
	a.boot(PackedStringArray())
	c.data_cache.mark_booting("p7-1")
	a._notification(NOTIFICATION_APPLICATION_PAUSED)
	assert_false(c.data_cache.is_booting())
	c.data_cache.mark_booting("p7-1")
	assert_true(a.current is TitleScreen)
	a.back()
	assert_eq(quits[0], 1)
	assert_false(c.data_cache.is_booting())
