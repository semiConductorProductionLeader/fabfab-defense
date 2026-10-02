@tool
extends EditorPlugin
## AdMob 보상형 광고 내보내기 (구현사항 264 §3). Poing `admob.gd`(편집기 메뉴·바이너리 내려받기)는 켜지 않고,
## Poing 내보내기 셋을 여기서 등록한다. 앱 id는 디버그 내보내기 = 구글 테스트 id, 출시 = fabdefense/ads/* 로 바꾸고,
## 이 내보내기에 넣지 않을 때(출시인데 id가 빔, 안드로이드는 Gradle 빌드가 아님)는 아무것도 넣지 않는다 → 앱에 싱글턴이 없어
## 런타임이 UnavailableAds·FakeAds를 고른다 (264 §4-2). 판단은 export_rules.gd (테스트가 직접 본다)

const MainExport := preload("res://addons/admob/internal/exporters/main_export_plugin.gd")
const Rules := preload("res://addons/fab_ads/export_rules.gd")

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

	func _gradle() -> Variant:
		return get_option("gradle_build/use_gradle_build")

	func _get_setting(setting_name: String, default_value):
		var v: Variant = Rules.setting_override(setting_name, _debug)
		return v if v != null else super(setting_name, default_value)

	func _get_android_libraries(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not Rules.android_include(_gradle(), debug):
			return PackedStringArray()
		return super(platform, debug)

	func _get_android_dependencies(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not Rules.android_include(_gradle(), debug):
			return PackedStringArray()
		return super(platform, debug)

	func _get_android_dependencies_maven_repos(platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		if not Rules.android_include(_gradle(), debug):
			return PackedStringArray()
		return super(platform, debug)

	## 매니페스트 앱 id는 내보내기 때 정해진다: 이 내보내기의 디버그/출시로 고른다 (Poing 것 대신 우리 규칙)
	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, debug: bool) -> String:
		return Rules.android_manifest(_gradle(), debug)

	func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
		_debug = is_debug
		if not features.has("android") or not Rules.android_include(_gradle(), is_debug):
			return
		super(features, is_debug, path, flags)


class IosExport extends "res://addons/admob/internal/exporters/ios/export_plugin.gd":
	var _debug := true

	func _get_name() -> String:
		return "FabAdsIOS"

	## Info.plist GADApplicationIdentifier도 이 값으로 (Poing _export_begin이 읽는다)
	func _get_setting(setting_name: String, default_value):
		var v: Variant = Rules.setting_override(setting_name, _debug)
		return v if v != null else super(setting_name, default_value)

	## 이 빌드의 앱 id가 비면 프레임워크·C++ 초기화·plist·SPM을 모두 넣지 않는다
	func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
		_debug = is_debug
		if not Rules.ios_include(is_debug):
			_spm_applied = false
			_pending_export_path = ""
			_spm_dependencies.clear()
			return
		super(features, is_debug, path, flags)
