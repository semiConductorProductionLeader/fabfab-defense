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


func test_no_server_has_no_sync() -> void:
	var c := _ctx()
	c.use_server("")
	assert_null(c.sync)
	c.advance(1.0)


func _server_ctx(conns: Array) -> MetaContext:
	var c := _ctx()
	c.connection_factory = func() -> ServerConnection:
		var fc := FakeServerConnection.new()
		conns.append(fc)
		return fc
	c.use_server("ws://test/ws")
	return c


func test_server_ctx_shares_accounts_and_marks_dirty() -> void:
	var conns := []
	var c := _server_ctx(conns)
	assert_not_null(c.sync)
	assert_eq((c.matchmaker as ServerMatchmaker).accounts, c.accounts, "매칭과 동기화가 같은 계정")
	c.advance(0.016)
	assert_eq(conns.size(), 1, "use_server가 start")
	conns[0].push({"t": "profile", "rev": c.profile.rev, "data": c.profile.to_dict()})
	c.advance(0.016)
	c.save()
	c.advance(2.1)
	var puts: Array = conns.back().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_put")
	assert_eq(puts.size(), 1, "save → 동기화 표시")


func test_adopted_updates_same_profile_object() -> void:
	var conns := []
	var c := _server_ctx(conns)
	var p := c.profile
	_changed = 0
	c.profile_changed.connect(func() -> void: _changed += 1)
	var server := Profile.new_from(c.meta)
	server.gold = 4321
	server.unit_levels["cpu"] = 6
	c.advance(0.016)
	conns[0].push({"t": "profile", "rev": 40, "data": JSON.parse_string(JSON.stringify(server.to_dict()))})
	c.advance(0.016)
	assert_same(c.profile, p, "화면이 들고 있는 참조가 그대로")
	assert_eq(p.gold, 4321)
	assert_eq(p.unit_level("cpu"), 6)
	assert_eq(p.rev, 40, "rev를 올리지 않는다")
	assert_eq(_changed, 1)
	var again := _ctx()
	assert_eq(again.profile.gold, 4321, "로컬 파일에도")
	assert_eq(again.profile.rev, 40)
	c.advance(5.0)
	assert_eq(conns.back().sent.filter(func(m: Dictionary) -> bool: return m["t"] == "profile_put"), [], "받은 것을 다시 올리지 않는다")
