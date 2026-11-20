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
	# 넣는 파일(JSON 데이터)·빼는 파일이 세 프리셋 모두 같다 — 한쪽에만 넣으면 출시 AAB에서 데이터가 빠진다
	# 다른 점은 개발 주소 파일 dev_server.txt 하나: 디버그 둘은 넣고 출시는 뺀다 (25 §6)
	# Gradle이 아닌 에뮬레이터는 Sentry 확장(262 §6-1)과 AdMob 안드로이드 바이너리(264 §3-2)도 뺀다
	for n in ["Android Emulator", "Android Release"]:
		for k in ["export_filter", "include_filter", "exclude_filter"]:
			assert_eq(_without_dev(cfg.get_value(_section(n), k)), _without_dev(cfg.get_value(_section("Android"), k)), "%s %s" % [n, k])
	for n in ["Android", "Android Emulator"]:
		assert_true(_filters(cfg.get_value(_section(n), "include_filter")).has("dev_server.txt"), n)
	assert_false(_filters(cfg.get_value(_section("Android Release"), "include_filter")).has("dev_server.txt"))
	assert_true(_filters(cfg.get_value(_section("Android Release"), "exclude_filter")).has("dev_server.txt"))


const IOS_EXT := "addons/fab_social_auth_ios/*"


func _filters(v: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	for f in String(v).split(","):
		out.append(f.strip_edges())
	return out


func _without_dev(v: Variant) -> Variant:
	if not (v is String):
		return v
	var fs := _filters(v)
	for f in ["dev_server.txt", SENTRY_EXT, ADMOB_ANDROID]:
		var i := fs.find(f)
		if i >= 0:
			fs.remove_at(i)
	return ", ".join(fs)


const SENTRY_EXT := "addons/sentry/*"
const ADMOB_ANDROID := "addons/admob/android/*"
const ADMOB_IOS := "addons/admob/ios/*"


## 264 §3-2: AdMob 바이너리는 자기 플랫폼만. 안드로이드 셋은 iOS 것을 빼고, Gradle이 아닌 에뮬레이터는 안드로이드 것도 뺀다
func test_admob_binaries_per_platform() -> void:
	for n in ["Android", "Android Release"]:
		var ex := _filters(cfg.get_value(_section(n), "exclude_filter"))
		assert_true(ex.has(ADMOB_IOS), n)
		assert_false(ex.has(ADMOB_ANDROID), n)
	var emu := _filters(cfg.get_value(_section("Android Emulator"), "exclude_filter"))
	assert_true(emu.has(ADMOB_IOS) and emu.has(ADMOB_ANDROID), "에뮬레이터는 광고 SDK 없음 → FakeAds")
	var ios := _filters(cfg.get_value(_section("iOS"), "exclude_filter"))
	assert_true(ios.has(ADMOB_ANDROID))
	assert_false(ios.has(ADMOB_IOS))


## 262 §6-1: Sentry 안드로이드는 Gradle 빌드가 필요하다 — Gradle 프리셋·iOS는 넣고, Gradle이 아닌 에뮬레이터만 뺀다
func test_sentry_only_in_gradle_and_ios_presets() -> void:
	for n in ["Android", "Android Release", "iOS"]:
		assert_false(_filters(cfg.get_value(_section(n), "exclude_filter")).has(SENTRY_EXT), n)
	for n in ["Android", "Android Release"]:
		assert_true(cfg.get_value(_section(n) + ".options", "gradle_build/use_gradle_build"), n)
	assert_false(cfg.get_value(_section("Android Emulator") + ".options", "gradle_build/use_gradle_build"))
	assert_true(_filters(cfg.get_value(_section("Android Emulator"), "exclude_filter")).has(SENTRY_EXT))


## 262 §3: 기록·오류 보고의 앱 버전(application/config/version)이 스토어 버전과 같다 — 버전을 올릴 때 같이
func test_app_version_matches_store_versions() -> void:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	assert_ne(v, "")
	for n in ["Android", "Android Emulator", "Android Release"]:
		assert_eq(cfg.get_value(_section(n) + ".options", "version/name"), v, n)
	assert_eq(cfg.get_value(_section("iOS") + ".options", "application/short_version"), v, "iOS")


## 147 §2: 키 경로·비밀번호는 저장소에 없다. Godot 4는 키 칸을 .godot/export_credentials.cfg에 두므로 .godot/와 키 폴더가 git에서 빠져야 한다
func test_signing_secrets_stay_out_of_git() -> void:
	var o := _section("Android Release") + ".options"
	for k in ["keystore/release", "keystore/release_user", "keystore/release_password"]:
		assert_eq(String(cfg.get_value(o, k, "")), "", k + " 은 환경 변수로")
	var ig := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../../.gitignore"))
	for line in [".godot/", "01_src/signing/"]:
		assert_true(ig.split("\n").has(line), ".gitignore에 " + line)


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


## 17 §4: 모든 프리셋이 개발 전용 파일을 싣지 않는다
func test_presets_exclude_dev_files() -> void:
	var n := 0
	for sec in cfg.get_sections():
		if not sec.ends_with(".options") and sec.begins_with("preset."):
			n += 1
			var ex: String = cfg.get_value(sec, "exclude_filter", "")
			for f in ["tests/*", "tools/*", "addons/gut/*", "build/*"]:
				assert_true(ex.contains(f), "%s exclude_filter에 %s" % [sec, f])
	assert_eq(n, 4, "Android, Android Emulator, Android Release, iOS")


func test_scripts_mark_build_dir_gdignore() -> void:
	# build/는 git에 없으므로 만드는 스크립트가 .gdignore를 둔다 (캡처 PNG가 가져오기·내보내기에 안 들어가게)
	for p in ["res://tools/build_android.sh", "res://tools/run_android.sh", "res://tools/build_release.sh"]:
		assert_true(FileAccess.get_file_as_string(p).contains("touch build/.gdignore"), p)


## 147 §3: 서명 확인이 실패하거나 버전을 못 읽으면 빌드 스크립트가 실패로 끝난다 (서명 안 된 AAB를 올리지 않게)
func test_release_script_fails_on_bad_signature_or_version() -> void:
	var sh := FileAccess.get_file_as_string("res://tools/build_release.sh")
	assert_true(sh.contains("서명 확인 실패"), "서명 실패 메시지")
	assert_false(sh.contains("| grep -q \"jar verified\" && echo"), "&& 목록은 set -e가 실패를 무시한다")
	assert_true(sh.contains("버전을 못 읽었다"), "빈 버전 검사")


## 아이폰 디버그 빌드 (구현사항 17 §4-1): 번들 ID는 안드로이드 패키지와 같고, 넣는·빼는 파일은 디버그 안드로이드와 같다 (개발 주소 파일 포함)
func test_ios_preset_matches_android_debug() -> void:
	var s := _section("iOS")
	assert_ne(s, "", "iOS 프리셋")
	assert_eq(cfg.get_value(s, "platform"), "iOS")
	for k in ["export_filter", "include_filter"]:
		assert_eq(cfg.get_value(s, k), cfg.get_value(_section("Android"), k), k)
	# 빼는 파일도 같다 — iOS 로그인 확장(201 §4)만 안드로이드에서 빼고, 안드로이드 결제 플러그인(215 §5)만 iOS에서 뺀다
	var ios_ex := _filters(cfg.get_value(s, "exclude_filter"))
	assert_false(ios_ex.has(IOS_EXT), "iOS는 확장을 넣는다")
	assert_true(ios_ex.has("addons/fab_billing/*"), "iOS는 안드로이드 결제 플러그인을 뺀다")
	ios_ex.remove_at(ios_ex.find("addons/fab_billing/*"))
	assert_true(ios_ex.has("addons/fab_review/*"), "iOS는 안드로이드 스토어 평가 플러그인을 뺀다 (313 §5)")
	ios_ex.remove_at(ios_ex.find("addons/fab_review/*"))
	assert_true(ios_ex.has("addons/fab_notify/*"), "iOS는 안드로이드 로컬 알림 플러그인을 뺀다 (343 §5-1)")
	ios_ex.remove_at(ios_ex.find("addons/fab_notify/*"))
	assert_true(ios_ex.has("addons/fab_analytics/*"), "iOS는 안드로이드 Firebase 분석 플러그인을 뺀다 (337 §2-2)")
	ios_ex.remove_at(ios_ex.find("addons/fab_analytics/*"))
	# AdMob 바이너리는 서로 반대 (264 §3-2)
	ios_ex.remove_at(ios_ex.find(ADMOB_ANDROID))
	ios_ex.append(IOS_EXT)
	ios_ex.append(ADMOB_IOS)
	for n in ["Android", "Android Emulator", "Android Release"]:
		var ex := _filters(cfg.get_value(_section(n), "exclude_filter"))
		assert_true(ex.has(IOS_EXT), "%s는 iOS 확장을 뺀다" % n)
	assert_eq(Array(ios_ex).filter(func(f: String) -> bool: return f != "dev_server.txt"),
		Array(_filters(cfg.get_value(_section("Android"), "exclude_filter"))))
	var o := s + ".options"
	# 애플 로그인 권한 (201 §4)
	var ent := String(cfg.get_value(o, "entitlements/additional", ""))
	assert_string_contains(ent, "<key>com.apple.developer.applesignin</key>")
	assert_string_contains(ent, "<string>Default</string>")
	assert_eq(cfg.get_value(o, "application/bundle_identifier"), cfg.get_value(_section("Android") + ".options", "package/unique_name"))
	assert_eq(cfg.get_value(o, "application/app_store_team_id"), "DSA4DYT4R4")


# ---- 341: iOS Firebase 분석 ----

const ADMOB_IOS_CONFIG := "res://addons/admob/ios/bin/ads/poing_godot_admob_ads.gd"
const ANALYTICS_EXPORT := "res://addons/fab_analytics/export_plugin.gd"


## Poing 설정의 get_spm_packages() 목록 (EditorExportPlugin은 편집기 밖에서 만들 수 없어 글을 읽는다): return 뒤 배열 글을 값으로
func _admob_ios_spm_packages() -> Array:
	var src := FileAccess.get_file_as_string(ADMOB_IOS_CONFIG)
	var at := src.find("func get_spm_packages()")
	if at < 0:
		return []
	var kept := PackedStringArray()
	for line in src.substr(src.find("return", at) + "return".length()).split("\n"):
		if not line.strip_edges().begins_with("#"):
			kept.append(line)
	# 첫 [ 부터 짝이 맞는 ] 까지 (뒤에 함수가 더 생겨도)
	var body := "\n".join(kept)
	var start := body.find("[")
	if start < 0:
		return []
	var depth := 0
	for i in range(start, body.length()):
		if body[i] == "[":
			depth += 1
		elif body[i] == "]":
			depth -= 1
			if depth == 0:
				var v: Variant = str_to_var(body.substr(start, i - start + 1))
				return v if v is Array else []
	return []


## 341 §2·§12: Firebase iOS SDK 줄은 IOS_FIREBASE 스위치와 같이 간다 (지금 보류 → 목록에 없음). 표시 주석은 남는다
func test_firebase_in_admob_spm_packages_follows_switch() -> void:
	var exp: GDScript = load(ANALYTICS_EXPORT)
	var on: bool = exp.IOS_FIREBASE
	var pkgs := _admob_ios_spm_packages()
	var fb: Array = pkgs.filter(func(p: Dictionary) -> bool: return str(p.get("url", "")).contains("firebase-ios-sdk"))
	assert_eq(fb.size(), 1 if on else 0, "firebase-ios-sdk 줄 = IOS_FIREBASE")
	if on and fb.size() == 1:
		assert_eq(fb[0]["version"], "13.2.0")
		assert_eq(fb[0]["products"], ["FirebaseAnalyticsCore"], "IDFA 없는 Core만 (341 §9 판단 1)")
	assert_string_contains(FileAccess.get_file_as_string(ADMOB_IOS_CONFIG), "# 팹팹 341:", "남의 애드온을 고친 자리 표시")
	# 광고 패키지는 그대로
	var urls: Array = pkgs.map(func(p: Dictionary) -> String: return str(p.get("url", "")))
	assert_true(urls.has("https://github.com/googleads/swift-package-manager-google-mobile-ads.git"))
	assert_true(urls.has("https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git"))


## 341 §4: 설정 파일은 저장소에 있고 번들 ID가 iOS 프리셋과 같다. 내보내기는 그 파일과 프록시 끔 줄을 넣는다
func test_firebase_ios_config_and_export() -> void:
	var exp: GDScript = load(ANALYTICS_EXPORT)
	var path: String = exp.IOS_CONFIG
	assert_eq(path, "res://ios_plugins/firebase/GoogleService-Info.plist")
	assert_true(FileAccess.file_exists(path), path)
	var plist := FileAccess.get_file_as_string(path)
	var re := RegEx.create_from_string("<key>BUNDLE_ID</key>\\s*<string>([^<]*)</string>")
	var m := re.search(plist)
	assert_not_null(m, "BUNDLE_ID")
	if m != null:
		assert_eq(m.get_string(1), "com.factoryjam.fabfabdefense")
		assert_eq(m.get_string(1), cfg.get_value(_section("iOS") + ".options", "application/bundle_identifier"), "iOS 프리셋 번들 ID")
	var line: String = exp.IOS_PLIST
	assert_string_contains(line, "<key>FirebaseAppDelegateProxyEnabled</key>")
	assert_string_contains(line, "<false/>", "앱 델리게이트 바꿔치기 끔 (341 §9 판단 4)")
	# 안드로이드 쪽은 그대로 (337)
	assert_eq(exp.AAR, "fab_analytics/bin/fab_analytics.aar")


## 341 §3: iOS 확장이 안드로이드와 같은 이름의 싱글톤을 등록한다 (Analytics.for_platform이 그대로 고른다)
func test_ios_extension_registers_analytics() -> void:
	var scons := FileAccess.get_file_as_string("res://ios_plugins/social_auth/SConstruct")
	assert_string_contains(scons, "\"src/fab_analytics.mm\"")
	var entry := FileAccess.get_file_as_string("res://ios_plugins/social_auth/src/fab_social_auth.mm")
	assert_string_contains(entry, "fab_analytics_register();")
	assert_string_contains(entry, "fab_analytics_unregister();")
	var src := FileAccess.get_file_as_string("res://ios_plugins/social_auth/src/fab_analytics.mm")
	assert_string_contains(src, "register_singleton(\"%s\"" % Analytics.SINGLETON)
	for m in ["D_METHOD(\"logEvent\"", "D_METHOD(\"isReady\")"]:
		assert_string_contains(src, m)
	assert_false(src.contains("#import <Firebase"), "헤더 없이 ObjC 런타임으로 (341 §9 판단 3)")


# ---- 343: 로컬 알림 ----

## 343 §5-1: 안드로이드 내보내기 플러그인이 켜져 있고 AAR이 저장소에 있다
func test_notify_android_plugin() -> void:
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	assert_true(enabled.has("res://addons/fab_notify/plugin.cfg"))
	assert_true(FileAccess.file_exists("res://addons/fab_notify/bin/fab_notify.aar"))
	var exp := FileAccess.get_file_as_string("res://addons/fab_notify/export_plugin.gd")
	assert_string_contains(exp, "\"fab_notify/bin/fab_notify.aar\"")
	var gradle := FileAccess.get_file_as_string("res://android_plugins/notify/plugin/build.gradle")
	var ver := gradle.get_slice("coreVersion = \"", 1).get_slice("\"", 0)
	assert_ne(ver, "")
	assert_string_contains(exp, "\"androidx.core:core-ktx:%s\"" % ver, "Gradle과 같은 버전")
	var man := FileAccess.get_file_as_string("res://android_plugins/notify/plugin/src/main/AndroidManifest.xml")
	assert_string_contains(man, "android.permission.POST_NOTIFICATIONS")
	assert_string_contains(man, "org.godotengine.plugin.v2.%s" % NotifyService.SINGLETON)
	assert_string_contains(man, "android:exported=\"false\"")


## 343 §5-2: iOS 확장이 안드로이드와 같은 이름의 싱글톤을 등록한다 (NotifyService.for_platform이 그대로 고른다)
func test_ios_extension_registers_notify() -> void:
	var scons := FileAccess.get_file_as_string("res://ios_plugins/social_auth/SConstruct")
	assert_string_contains(scons, "\"src/fab_notify.mm\"")
	var entry := FileAccess.get_file_as_string("res://ios_plugins/social_auth/src/fab_social_auth.mm")
	assert_string_contains(entry, "fab_notify_register();")
	assert_string_contains(entry, "fab_notify_unregister();")
	var src := FileAccess.get_file_as_string("res://ios_plugins/social_auth/src/fab_notify.mm")
	assert_string_contains(src, "register_singleton(\"%s\"" % NotifyService.SINGLETON)
	for m in ["D_METHOD(\"requestPermission\")", "D_METHOD(\"schedule\"", "D_METHOD(\"cancelAll\")", "\"permission_result\""]:
		assert_string_contains(src, m)
	assert_string_contains(FileAccess.get_file_as_string("res://tools/build_social_auth_ios.sh"), "FabNotifyKit.swift")
