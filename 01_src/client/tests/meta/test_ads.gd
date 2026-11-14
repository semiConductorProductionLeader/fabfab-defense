extends GutTest
## 구현사항 264: 광고 서비스 (FakeAds·UnavailableAds·AdMobAds 흐름·고르기·id·내보내기)

const Rules := preload("res://addons/fab_ads/export_rules.gd")
const REAL_ANDROID_APP := "ca-app-pub-8624014654298499~4427808433"
const REAL_IOS_APP := "ca-app-pub-8624014654298499~2295875244"

var _saved := {}


func after_each() -> void:
	for k: String in _saved:
		ProjectSettings.set_setting(k, _saved[k])
	_saved.clear()


## 테스트 동안 프로젝트 설정을 바꾼다 (after_each가 되돌림)
func _set_setting(key: String, value: String) -> void:
	if not _saved.has(key):
		_saved[key] = ProjectSettings.get_setting(key, "")
	ProjectSettings.set_setting(key, value)


## AdMobSdk와 같은 메서드를 가진 가짜 (Poing을 부르지 않는다)
class FakeSdk extends RefCounted:
	var consent_ok := true
	var form_needed := false
	var can_request := true
	var privacy := false
	var hold_init := false
	var calls: Array[String] = []
	var loads: Array = []  # [loaded, failed]
	var shown: Array = []  # [ad, user_id, custom_data]
	var cb := {}
	var destroyed: Array = []
	var init_done := Callable()

	func update_consent(done: Callable) -> void:
		calls.append("update")
		done.call(consent_ok)

	func consent_form_needed() -> bool:
		return form_needed

	func show_consent_form(done: Callable) -> void:
		calls.append("form")
		done.call()

	func can_request_ads() -> bool:
		return can_request

	func privacy_options_required() -> bool:
		return privacy

	func show_privacy_options(done: Callable) -> void:
		calls.append("privacy")
		done.call()

	func initialize(done: Callable) -> void:
		calls.append("init")
		if hold_init:
			init_done = done
		else:
			done.call()

	func load_rewarded(unit: String, loaded: Callable, failed: Callable) -> void:
		calls.append("load:" + unit)
		loads.append([loaded, failed])

	func show(ad: Object, user_id: String, custom_data: String, p_cb: Dictionary) -> void:
		shown.append([ad, user_id, custom_data])
		cb = p_cb

	func destroy(ad: Object) -> void:
		destroyed.append(ad)

	func load_count() -> int:
		return calls.filter(func(c: String) -> bool: return c.begins_with("load:")).size()


class Rec extends RefCounted:
	var done: Array = []
	var loading: Array = []
	var audio: Array = []


func _admob(sdk: FakeSdk, rec: Rec) -> AdMobAds:
	var a := AdMobAds.new(sdk, "unit-1")
	a.platform = AdsConfig.ANDROID
	a.audio_pause = func(on: bool) -> void: rec.audio.append(on)
	a.finished.connect(func(k: String, ok: bool) -> void: rec.done.append([k, ok, a.last_code]))
	a.loading.connect(func(on: bool) -> void: rec.loading.append(on))
	return a


# ---- 가짜·볼 수 없음·고르기 ----

func test_fake_ads_codes_and_verification() -> void:
	var ads := FakeAds.new()
	var got := []
	ads.finished.connect(func(k: String, ok: bool) -> void: got.append([k, ok, ads.last_code]))
	assert_true(ads.available())
	ads.set_verification("acc1", "gold.abc")
	ads.show_rewarded("gold")
	assert_eq(got[0], ["gold", true, ""])
	assert_eq(ads.shown_verifications[0], {"user_id": "acc1", "custom_data": "gold.abc"})
	ads.fail_next = true
	ads.fail_code = AdService.NO_FILL
	ads.show_rewarded("gold")
	assert_eq(got[1], ["gold", false, AdService.NO_FILL])
	ads.hold = true
	ads.emit_loading = true
	var loads := []
	ads.loading.connect(func(on: bool) -> void: loads.append(on))
	ads.show_rewarded("wafers")
	ads.cancel_load()
	assert_eq(got[2], ["wafers", false, AdService.CANCELLED])
	assert_eq(loads, [true, false])
	ads.unavailable = true
	assert_false(ads.available())
	ads.show_rewarded("gold")
	assert_eq(got[3], ["gold", false, AdService.UNAVAILABLE])


func test_unavailable_ads_fails_at_once() -> void:
	var ads := UnavailableAds.new()
	var got := []
	ads.finished.connect(func(k: String, ok: bool) -> void: got.append([k, ok]))
	assert_false(ads.available())
	assert_false(ads.privacy_options_required())
	ads.start()
	ads.show_rewarded("free_box")
	assert_eq(got, [["free_box", false]])
	assert_eq(ads.last_code, AdService.UNAVAILABLE)


## 264 §4-2: 서버 없음 = 가짜, 데스크톱 디버그(싱글턴 없음) = 가짜
func test_for_platform_on_desktop_is_fake() -> void:
	assert_true(AdService.for_platform(false) is FakeAds)
	assert_false(Engine.has_singleton(AdMobSdk.SINGLETON))
	assert_true(AdService.for_platform(true) is FakeAds, "디버그 빌드, SDK 없음")


## 264 §3-1: 디버그 = 구글 테스트 id (출시 id가 있어도), 출시 = 프로젝트 설정
func test_ads_config_ids() -> void:
	assert_eq(AdsConfig.app_id("android", true), "ca-app-pub-3940256099942544~3347511713")
	assert_eq(AdsConfig.app_id("ios", true), "ca-app-pub-3940256099942544~1458002511")
	assert_eq(AdsConfig.rewarded_unit("android", true), "ca-app-pub-3940256099942544/5224354917")
	assert_eq(AdsConfig.rewarded_unit("ios", true), "ca-app-pub-3940256099942544/1712485313")
	assert_eq(AdsConfig.app_id("android", false), REAL_ANDROID_APP)
	assert_eq(AdsConfig.rewarded_unit("android", false), "ca-app-pub-8624014654298499/1973035488")
	assert_eq(AdsConfig.app_id("ios", false), REAL_IOS_APP)
	assert_eq(AdsConfig.rewarded_unit("ios", false), "ca-app-pub-8624014654298499/3417385227")
	_set_setting("fabdefense/ads/ios_app_id", "  ")
	assert_eq(AdsConfig.app_id("ios", false), "", "빈칸은 빈 값")
	assert_eq(AdsConfig.app_id("", false), "")


# ---- 내보내기 (264 §3-2) — EditorExportPlugin은 편집기 밖에서 만들 수 없어 규칙(export_rules.gd)을 본다 ----

func test_android_manifest_app_id_by_build() -> void:
	var debug: String = Rules.android_manifest(true, true)
	assert_string_contains(debug, "com.google.android.gms.ads.APPLICATION_ID")
	assert_string_contains(debug, 'android:value="%s"' % AdsConfig.TEST_APP_ID["android"], "디버그 내보내기 = 테스트 앱 id")
	assert_false(debug.contains(REAL_ANDROID_APP))
	var release: String = Rules.android_manifest(true, false)
	assert_string_contains(release, 'android:value="%s"' % REAL_ANDROID_APP, "출시 내보내기 = 진짜 앱 id")
	assert_false(release.contains(AdsConfig.TEST_APP_ID["android"]))
	assert_eq(Rules.setting_override("admob/general/android/app_id", true), AdsConfig.TEST_APP_ID["android"],
		"Poing 내보내기가 읽는 설정도 같은 규칙")
	assert_eq(Rules.setting_override("admob/general/android/app_id", false), REAL_ANDROID_APP)
	assert_null(Rules.setting_override("admob/general/android/enabled", false), "다른 설정은 그대로")


func test_android_export_skips_without_gradle_or_release_id() -> void:
	assert_false(Rules.android_include(false, true), "에뮬레이터 프리셋 (Gradle 아님)")
	assert_false(Rules.android_include(null, true), "프리셋 옵션을 못 읽으면 넣지 않음")
	assert_eq(Rules.android_manifest(false, false), "")
	assert_true(Rules.android_include(true, false))
	_set_setting("fabdefense/ads/android_app_id", "")
	assert_false(Rules.android_include(true, false), "출시 id가 비면 SDK 없음")
	assert_eq(Rules.android_manifest(true, false), "")
	assert_true(Rules.android_include(true, true), "디버그는 테스트 id로 그대로")


func test_ios_plist_app_id_by_build() -> void:
	assert_eq(Rules.ios_plist_app_id(true),
		"<key>GADApplicationIdentifier</key><string>%s</string>\n" % AdsConfig.TEST_APP_ID["ios"], "디버그 내보내기 = 테스트 앱 id")
	assert_eq(Rules.ios_plist_app_id(false),
		"<key>GADApplicationIdentifier</key><string>%s</string>\n" % REAL_IOS_APP, "출시 내보내기 = 진짜 앱 id")
	assert_eq(Rules.setting_override("admob/general/ios/app_id", true), AdsConfig.TEST_APP_ID["ios"])
	assert_eq(Rules.setting_override("admob/general/ios/app_id", false), REAL_IOS_APP)


func test_ios_export_skips_without_release_id() -> void:
	assert_true(Rules.ios_include(false))
	_set_setting("fabdefense/ads/ios_app_id", "")
	assert_false(Rules.ios_include(false), "출시 id가 비면 아무것도 넣지 않는다")
	assert_eq(Rules.ios_plist_app_id(false), "")
	assert_true(Rules.ios_include(true), "디버그는 테스트 id로 그대로")


## 플러그인 파일: Poing iOS 라이브러리는 ATT 문구를 넣지 않는다 (264 §6-3), fab_ads는 켜져 있다
func test_plugin_files() -> void:
	var ios_lib := FileAccess.get_file_as_string("res://addons/admob/ios/bin/ads/poing_godot_admob_ads.gd")
	assert_string_contains(ios_lib, "SKAdNetworkItems")
	assert_false(ios_lib.contains("NSUserTrackingUsageDescription"))
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	assert_true(enabled.has("res://addons/fab_ads/plugin.cfg"))
	assert_false(enabled.has("res://addons/admob/plugin.cfg"), "Poing 편집기 플러그인(내려받기)은 켜지 않는다")
	for f in ["res://addons/admob/android/bin/ads/libs/poing-godot-admob-ads-release.aar",
			"res://addons/admob/android/bin/ads/libs/poing-godot-admob-core-release.aar"]:
		assert_true(FileAccess.file_exists(f), f)
	assert_true(DirAccess.dir_exists_absolute("res://addons/admob/ios/bin/ads/libs/poing-godot-admob-ads.release.xcframework"))


# ---- AdMobAds 흐름 (264 §4-3) ----

func test_start_consent_init_and_preload() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	assert_false(a.privacy_options_required(), "동의 전에는 모른다")
	a.start()
	a.start()
	assert_eq(sdk.calls, ["update", "init", "load:unit-1"], "한 번만, 동의 → 시작 → 미리 불러오기")
	sdk.loads[0][0].call(RefCounted.new())
	assert_true(a.has_ad())
	assert_eq(rec.loading, [], "미리 불러오기는 기다림 창이 없다")
	sdk.privacy = true
	assert_true(a.privacy_options_required())
	a.show_privacy_options()
	assert_eq(sdk.calls.back(), "privacy")


func test_consent_form_shown_before_init() -> void:
	var sdk := FakeSdk.new()
	sdk.form_needed = true
	var a := _admob(sdk, Rec.new())
	a.start()
	assert_eq(sdk.calls, ["update", "form", "init", "load:unit-1"])


## 동의가 없으면 SDK를 시작하지 않고, 누르면 실패 → 다음에 다시 동의부터
func test_no_consent_means_no_ads_and_retry() -> void:
	var sdk := FakeSdk.new()
	sdk.can_request = false
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	assert_eq(sdk.calls, ["update"])
	a.show_rewarded("gold")
	assert_eq(rec.done, [["gold", false, AdService.FAILED]])
	assert_eq(sdk.calls, ["update", "update"], "누르면 동의부터 다시")
	assert_eq(rec.loading, [true, false])
	sdk.can_request = true
	a.show_rewarded("gold")
	assert_eq(sdk.calls.slice(2), ["update", "init", "load:unit-1"])


func test_preloaded_ad_shows_with_verification_and_rewards() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	var ad := RefCounted.new()
	sdk.loads[0][0].call(ad)
	a.set_verification("acc1", "gold.00ff")
	a.show_rewarded("gold")
	assert_eq(sdk.shown, [[ad, "acc1", "gold.00ff"]], "서버 측 확인 값을 싣는다")
	assert_eq(rec.loading, [], "불러 둔 광고는 바로")
	assert_eq(a.showing_kind(), "gold")
	sdk.cb["showed"].call()
	assert_eq(rec.audio, [true], "광고 중 게임 소리 끔")
	sdk.cb["earned"].call()
	assert_eq(rec.done, [], "닫히기 전에는 끝내지 않는다")
	sdk.cb["dismissed"].call()
	assert_eq(rec.done, [["gold", true, ""]])
	assert_eq(rec.audio, [true, false], "닫히면 소리를 되돌린다")
	assert_eq(sdk.destroyed, [ad])
	assert_eq(sdk.load_count(), 2, "다음 광고를 미리 불러온다")
	sdk.loads[1][0].call(RefCounted.new())
	a.show_rewarded("wafers")
	assert_eq(sdk.shown[1][1], "", "확인 값은 한 번만 쓴다")


## 닫힘이 보상 신호보다 먼저 오면 잠깐 기다린다. 신호가 없으면 CANCELLED (지급 없음)
func test_dismiss_before_reward_waits_grace() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	sdk.loads[0][0].call(RefCounted.new())
	a.show_rewarded("free_box")
	sdk.cb["showed"].call()
	sdk.cb["dismissed"].call()
	a.tick(0.2)
	assert_eq(rec.done, [])
	sdk.cb["earned"].call()
	assert_eq(rec.done, [["free_box", true, ""]], "늦게 온 보상 신호")
	sdk.loads[1][0].call(RefCounted.new())
	a.show_rewarded("free_box")
	sdk.cb["dismissed"].call()
	a.tick(AdMobAds.EARN_GRACE_SEC)
	assert_eq(rec.done[1], ["free_box", false, AdService.CANCELLED], "끝까지 안 봄")
	sdk.cb["earned"].call()
	assert_eq(rec.done.size(), 2, "끝난 뒤 온 신호는 무시")


func test_load_on_demand_with_loading_signal() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.show_rewarded("wafers")
	assert_eq(rec.loading, [true])
	assert_eq(a.waiting_kind(), "wafers")
	a.tick(5.0)
	sdk.loads[0][0].call(RefCounted.new())
	assert_eq(rec.loading, [true, false])
	assert_eq(sdk.shown.size(), 1, "불러오면 바로 보여 준다")


func test_load_timeout_keeps_late_ad_for_next_time() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.show_rewarded("gold")
	a.tick(AdMobAds.LOAD_TIMEOUT_SEC)
	assert_eq(rec.done, [["gold", false, AdService.TIMEOUT]])
	assert_eq(rec.loading, [true, false])
	sdk.loads[0][0].call(RefCounted.new())
	assert_eq(sdk.shown.size(), 0, "늦게 온 광고는 보여 주지 않고 둔다")
	assert_true(a.has_ad())


func test_load_failures_map_to_codes() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.show_rewarded("gold")
	sdk.loads[0][1].call(3, "No fill.")
	assert_eq(rec.done[0], ["gold", false, AdService.NO_FILL])
	a.show_rewarded("gold")
	sdk.loads[1][1].call(2, "Network error")
	assert_eq(rec.done[1], ["gold", false, AdService.FAILED])
	a.platform = AdsConfig.IOS
	a.show_rewarded("gold")
	sdk.loads[2][1].call(1, "Request Error")
	assert_eq(rec.done[2], ["gold", false, AdService.NO_FILL], "iOS 채울 광고 없음 = 1")
	assert_eq(rec.loading, [true, false, true, false, true, false])


func test_cancel_load() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.cancel_load()
	assert_eq(rec.done, [], "기다리는 것이 없으면 아무것도")
	a.show_rewarded("double_reward")
	a.cancel_load()
	assert_eq(rec.done, [["double_reward", false, AdService.CANCELLED]])
	assert_eq(rec.loading, [true, false])


func test_show_failure_restores_audio_and_reloads() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	sdk.loads[0][0].call(RefCounted.new())
	a.show_rewarded("gold")
	sdk.cb["showed"].call()
	sdk.cb["show_failed"].call(4)
	assert_eq(rec.done, [["gold", false, AdService.FAILED]])
	assert_eq(rec.audio, [true, false])
	assert_eq(sdk.load_count(), 2)


func test_second_request_while_busy_fails() -> void:
	var sdk := FakeSdk.new()
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.show_rewarded("gold")
	a.show_rewarded("wafers")
	assert_eq(rec.done, [["wafers", false, AdService.FAILED]])
	assert_eq(a.waiting_kind(), "gold")


func test_old_preloaded_ad_is_replaced() -> void:
	var sdk := FakeSdk.new()
	var a := _admob(sdk, Rec.new())
	a.start()
	var old := RefCounted.new()
	sdk.loads[0][0].call(old)
	a.tick(AdMobAds.AD_MAX_AGE_SEC)
	assert_false(a.has_ad())
	assert_eq(sdk.destroyed, [old])
	assert_eq(sdk.load_count(), 2)


## SDK 시작 전에 눌러도 시작이 끝나면 불러와 보여 준다
func test_show_before_init_finishes() -> void:
	var sdk := FakeSdk.new()
	sdk.hold_init = true
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.show_rewarded("gold")
	assert_eq(sdk.calls, ["update", "init"], "시작 중이면 다시 시작하지 않는다")
	sdk.init_done.call()
	sdk.loads[0][0].call(RefCounted.new())
	assert_eq(sdk.shown.size(), 1)


## 264 §5-3: 광고 중 소리 — 마스터를 끄고, 끝나면 전의 상태로
func test_sfx_ad_pause_restores_master() -> void:
	var master := AudioServer.get_bus_index(&"Master")
	var before := AudioServer.is_bus_mute(master)
	Sfx.ad_pause(true)
	assert_true(AudioServer.is_bus_mute(master))
	assert_true(Sfx.ad_paused)
	Sfx.ad_pause(true)
	Sfx.ad_pause(false)
	assert_eq(AudioServer.is_bus_mute(master), before)
	assert_false(Sfx.ad_paused)


# ---- 실패 까닭 낱말 (336 §1) ----

func test_failure_details_for_telemetry() -> void:
	var sdk := FakeSdk.new()
	sdk.can_request = false
	var rec := Rec.new()
	var a := _admob(sdk, rec)
	a.start()
	a.show_rewarded("gold")
	assert_eq(a.last_detail, "consent", "동의 정보를 못 받으면 consent")
	sdk.can_request = true
	a.show_rewarded("gold")
	assert_eq(a.last_detail, "", "다시 누르면 비운다")
	sdk.loads[0][1].call(0, "Internal error")
	assert_eq(a.last_detail, "load_0")
	a.show_rewarded("gold")
	sdk.loads[1][1].call(-1, "")
	assert_eq(a.last_detail, "load_x", "음수 코드는 x (서버 낱말 규칙)")
	a.show_rewarded("gold")
	sdk.loads[2][1].call(3, "No fill.")
	assert_eq(rec.done[-1][2], AdService.NO_FILL)
	assert_eq(a.last_detail, "", "채울 광고 없음은 자세히 없음")
	a.show_rewarded("gold")
	a.show_rewarded("wafers")
	assert_eq(a.last_detail, "busy")
	sdk.loads[3][0].call(RefCounted.new())
	sdk.cb["show_failed"].call(3)
	assert_eq(a.last_detail, "show_3")


func test_ad_result_word() -> void:
	assert_eq(MetaContext.ad_result_word(AdService.FAILED, "consent"), "failed_consent")
	assert_eq(MetaContext.ad_result_word(AdService.FAILED, ""), "failed")
	assert_eq(MetaContext.ad_result_word(AdService.NO_FILL, "load_3"), "no_fill", "실패가 아니면 자세히를 붙이지 않는다")
	assert_eq(MetaContext.ad_result_word(AdService.CANCELLED, ""), "cancelled")
