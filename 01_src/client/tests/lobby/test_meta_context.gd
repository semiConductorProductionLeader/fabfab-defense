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
