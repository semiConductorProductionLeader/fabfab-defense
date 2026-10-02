@tool
extends EditorPlugin
## AdMob 보상형 광고 내보내기 (구현사항 264 §3). Poing `admob.gd`(편집기 메뉴·바이너리 내려받기)는 켜지 않고,
## Poing 내보내기 셋을 여기서 등록한다. 앱 id는 AdsConfig 규칙(디버그 = 구글 테스트 id, 출시 = fabdefense/ads/*)으로 바꾸고,
## 이 내보내기에 넣지 않을 때(출시인데 id가 빔, 안드로이드는 Gradle 빌드가 아님)는 아무것도 넣지 않는다 → 앱에 싱글턴이 없어
## 런타임이 UnavailableAds·FakeAds를 고른다 (264 §4-2)

const MainExport := preload("res://addons/admob/internal/exporters/main_export_plugin.gd")

var _plugins: Array[EditorExportPlugin] = []


func _enter_tree() -> void:
	_plugins = [MainExport.new(), AndroidExport.new(), IosExport.new()]
	for p in _plugins:
		add_export_plugin(p)


func _exit_tree() -> void:
	for p in _plugins:
		remove_export_plugin(p)
	_plugins.clear()


class AndroidExport extends "res://addons/admob/internal/exporters/android/export_plugin.gd":
	var _debug := true

	func _get_name() -> String:
		return "FabAdsAndroid"

	## Gradle 빌드이고 이 빌드(디버그·출시)의 앱 id가 있을 때만 SDK를 넣는다
	func _include(debug: bool) -> bool:
		var gradle: Variant = get_option("gradle_build/use_gradle_build")
		return gradle == true and AdsConfig.app_id(AdsConfig.ANDROID, debug) != ""

	func _get_setting(setting_name: String, default_value):
		if setting_name == ProjectSettingsService.get_android_setting_path("app_id"):
			return AdsConfig.app_id(AdsConfig.ANDROID, _debug)
		return super(setting_name, default_value)

	func _get_android_libraries(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not _include(debug):
			return PackedStringArray()
		return super(platform, debug)

	func _get_android_dependencies(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not _include(debug):
			return PackedStringArray()
		return super(platform, debug)

	func _get_android_dependencies_maven_repos(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not _include(debug):
			return PackedStringArray()
		return super(platform, debug)

	func _get_android_manifest_application_element_contents(platform: EditorExportPlatform, debug: bool) -> String:
		if not _include(debug):
			return ""
		_debug = debug
		return super(platform, debug)

	func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
		_debug = is_debug
		if not features.has("android") or not _include(is_debug):
			return
		super(features, is_debug, path, flags)


class IosExport extends "res://addons/admob/internal/exporters/ios/export_plugin.gd":
	var _debug := true

	func _get_name() -> String:
		return "FabAdsIOS"

	func _get_setting(setting_name: String, default_value):
		if setting_name == ProjectSettingsService.get_ios_setting_path("app_id"):
			return AdsConfig.app_id(AdsConfig.IOS, _debug)
		return super(setting_name, default_value)

	## 출시인데 앱 id가 비면 프레임워크·C++ 초기화·plist·SPM을 모두 넣지 않는다
	func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
		_debug = is_debug
		if AdsConfig.app_id(AdsConfig.IOS, is_debug) == "":
			_spm_applied = false
			_pending_export_path = ""
			_spm_dependencies.clear()
			return
		super(features, is_debug, path, flags)
