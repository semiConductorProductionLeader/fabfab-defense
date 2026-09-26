extends GutTest
## 147 §3·§5: 출시 프리셋 `Android Release` (Gradle AAB, 비밀 없음, 버전)

var cfg := ConfigFile.new()


func before_all() -> void:
	assert_eq(cfg.load("res://export_presets.cfg"), OK)


func _section(name: String) -> String:
	for s in cfg.get_sections():
		if s.begins_with("preset.") and not s.ends_with(".options") and cfg.get_value(s, "name", "") == name:
			return s
	return ""


func test_release_preset_builds_signed_aab_with_gradle() -> void:
	var s := _section("Android Release")
	assert_ne(s, "", "Android Release 프리셋")
	if s == "":
		return
	var o := s + ".options"
	assert_eq(cfg.get_value(s, "platform"), "Android")
	assert_true(cfg.get_value(o, "gradle_build/use_gradle_build"), "Gradle 빌드")
	assert_eq(cfg.get_value(o, "gradle_build/export_format"), 1, "AAB")
	assert_true(cfg.get_value(o, "package/signed"))
	assert_true(cfg.get_value(o, "architectures/arm64-v8a"))
	assert_true(cfg.get_value(o, "architectures/armeabi-v7a"), "32비트 기기도")
	assert_true(String(cfg.get_value(s, "export_path")).ends_with(".aab"))


func test_release_preset_matches_debug_identity() -> void:
	var r := _section("Android Release") + ".options"
	var d := _section("Android") + ".options"
	for k in ["package/unique_name", "package/name", "permissions/internet", "launcher_icons/main_192x192", "launcher_icons/adaptive_foreground_432x432", "launcher_icons/adaptive_background_432x432"]:
		assert_eq(cfg.get_value(r, k), cfg.get_value(d, k), k)
	assert_eq(cfg.get_value(_section("Android Release"), "exclude_filter"), cfg.get_value(_section("Android"), "exclude_filter"), "테스트·도구 빼기")


func test_release_preset_has_no_secrets() -> void:
	var o := _section("Android Release") + ".options"
	for k in ["keystore/release", "keystore/release_user", "keystore/release_password"]:
		assert_eq(String(cfg.get_value(o, k, "")), "", k + " 은 환경 변수로")


func test_version_codes_in_step() -> void:
	var r: int = cfg.get_value(_section("Android Release") + ".options", "version/code", 0)
	var d: int = cfg.get_value(_section("Android") + ".options", "version/code", 0)
	assert_gte(r, 1)
	assert_eq(r, d, "--bump가 둘을 같이 올린다")
	assert_eq(cfg.get_value(_section("Android Release") + ".options", "version/name"), cfg.get_value(_section("Android") + ".options", "version/name"))


## 147 §3: 스토어 앱 id (올린 뒤 못 바꾼다). 세 프리셋 모두 같다
func test_package_name_is_store_id() -> void:
	for n in ["Android", "Android Emulator", "Android Release"]:
		assert_eq(cfg.get_value(_section(n) + ".options", "package/unique_name"), "com.factoryjam.fabfabdefense", n)
