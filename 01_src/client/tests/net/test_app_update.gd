extends GutTest
## 구현사항 291 §2·§5-1: 앱 버전 비교, 강제·권장, UPDATE_REQUIRED, 스토어 주소


func _au(version := "1.0.0") -> AppUpdate:
	var a := AppUpdate.new()
	a.app_version = version
	return a


func test_compare() -> void:
	assert_eq(AppUpdate.compare("1.0.0", "1.0.10"), -1)
	assert_eq(AppUpdate.compare("1.0.10", "1.0.9"), 1, "숫자로 (글자 순서 아님)")
	assert_eq(AppUpdate.compare("1.0", "1.0.0"), 0)
	assert_eq(AppUpdate.compare("1.0.0", "1.0.0"), 0)
	assert_eq(AppUpdate.compare("2.0", "1.99.99"), 1)
	assert_eq(AppUpdate.compare("1.0.1-beta", "1.0.1"), 0, "뒤 꼬리는 버린다")
	assert_eq(AppUpdate.compare("1.0.1-beta", "1.0.2"), -1)
	assert_eq(AppUpdate.compare("10.0.0", "9.9.9"), 1)


func test_valid() -> void:
	for v in ["1", "1.0", "1.0.2", "1.0.1-beta", "0.9.12"]:
		assert_true(AppUpdate.valid(v), v)
	for v in ["", "v1.0", "1..0", ".1", "abc", "-1.0", "1."]:
		assert_false(AppUpdate.valid(v), v)


func test_forced_recommended_none() -> void:
	var a := _au("1.0.0")
	var seen := [0]
	a.changed.connect(func() -> void: seen[0] += 1)
	a.apply_policy({"ios": {"min": "1.0.1", "latest": "1.0.2"}}, "iOS")
	assert_true(a.forced())
	assert_true(a.recommended)
	assert_false(a.should_recommend(), "강제면 권장 창은 없다")
	assert_eq(seen[0], 1)
	a.apply_policy({"ios": {"min": "1.0.0", "latest": "1.0.2"}}, "iOS")
	assert_false(a.forced(), "min과 같으면 강제 아님 (운영자가 내리면 풀린다)")
	assert_true(a.should_recommend())
	a.apply_policy({"ios": {"min": "1.0.0", "latest": "1.0.0"}}, "iOS")
	assert_false(a.recommended, "최신")
	assert_eq(seen[0], 3)
	a.apply_policy({"ios": {"min": "1.0.0", "latest": "1.0.0"}}, "iOS")
	assert_eq(seen[0], 3, "같으면 신호 없음")


func test_platform_field_and_desktop() -> void:
	var a := _au("1.0.0")
	var app := {"ios": {"min": "2.0"}, "android": {"latest": "1.0.5"}}
	a.apply_policy(app, "Android")
	assert_false(a.forced(), "iOS 칸은 안드로이드에 안 듣는다")
	assert_true(a.recommended)
	var d := _au("1.0.0")
	d.apply_policy(app, "macOS")
	assert_false(d.forced())
	assert_false(d.recommended, "에디터·데스크톱은 정책을 보지 않는다")
	d.apply_policy(app, "Linux")
	assert_false(d.recommended)


func test_bad_values_ignored() -> void:
	var a := _au("1.0.0")
	a.apply_policy({"ios": {"min": "x.y", "latest": ""}}, "iOS")
	assert_false(a.forced(), "틀린 값으로 모두가 막히지 않는다")
	a.apply_policy({"ios": "1.0.1"}, "iOS")
	assert_false(a.forced())
	a.apply_policy("nope", "iOS")
	assert_false(a.forced())
	var b := _au("")
	b.apply_policy({"ios": {"min": "9.9"}}, "iOS")
	assert_false(b.forced(), "앱 버전을 모르면 아무것도")


func test_require_stays() -> void:
	var a := _au("1.0.0")
	a.apply_policy({"ios": {"latest": "1.0.1"}}, "iOS")
	var seen := [0]
	a.changed.connect(func() -> void: seen[0] += 1)
	assert_true(a.require("iOS"))
	assert_true(a.require("iOS"))
	assert_eq(seen[0], 1)
	assert_true(a.forced())
	a.apply_policy({}, "iOS")
	assert_true(a.forced(), "UPDATE_REQUIRED는 이 실행 동안 그대로")


## 받을 새 버전을 모르면 강제하지 않는다 (막다른 창 대신 예전 안내 글)
func test_require_needs_newer_version() -> void:
	var a := _au("1.0.0")
	assert_false(a.require("iOS"), "정책 없음")
	a.apply_policy({"ios": {"min": "1.0.0", "latest": "1.0.0"}}, "iOS")
	assert_false(a.require("iOS"), "스토어 최신이 이 앱")
	var d := _au("1.0.0")
	d.apply_policy({"ios": {"latest": "2.0"}}, "macOS")
	assert_false(d.require("macOS"), "에디터·데스크톱")
	assert_false(a.forced())
	assert_false(d.forced())


func test_store_urls_and_fallback() -> void:
	assert_eq(AppUpdate.store_urls("iOS"), ["itms-apps://apps.apple.com/app/id6816638757",
		"https://apps.apple.com/app/id6816638757"])
	assert_eq(AppUpdate.store_urls("Android"), ["market://details?id=com.factoryjam.fabfabdefense",
		"https://play.google.com/store/apps/details?id=com.factoryjam.fabfabdefense"])
	assert_eq(AppUpdate.store_urls("macOS"), [])
	var tried := []
	var opened := AppUpdate.open_store("Android", func(u: String) -> Error:
		tried.append(u)
		return ERR_CANT_OPEN if u.begins_with("market:") else OK)
	assert_eq(tried.size(), 2, "플레이 스토어 앱이 없으면 https로")
	assert_eq(opened, "https://play.google.com/store/apps/details?id=com.factoryjam.fabfabdefense")
	tried.clear()
	assert_eq(AppUpdate.open_store("iOS", func(u: String) -> Error:
		tried.append(u)
		return OK), "itms-apps://apps.apple.com/app/id6816638757")
	assert_eq(tried.size(), 1)
	assert_eq(AppUpdate.open_store("Windows", func(_u: String) -> Error: return OK), "", "데스크톱은 로그만")


## 291 §2: 앱이 읽는 config/version = iOS short_version = 안드로이드 version/name (스토어 출시마다 셋 다 올린다)
func test_config_version_matches_export_presets() -> void:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	assert_true(AppUpdate.valid(v), v)
	assert_eq(AppUpdate.new().app_version, v)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var n := 0
	for sec in cfg.get_sections():
		if not sec.ends_with(".options"):
			continue
		for key in ["version/name", "application/short_version"]:
			if cfg.has_section_key(sec, key):
				assert_eq(str(cfg.get_value(sec, key)), v, "%s %s" % [sec, key])
				n += 1
	assert_gt(n, 1, "프리셋 버전을 찾았다")
