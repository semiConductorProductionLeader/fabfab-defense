@tool
extends EditorPlugin
## Firebase Analytics 내보내기 플러그인.
## 안드로이드 (구현사항 337 §2-2): 안드로이드 내보내기에 AAR과 Maven 의존성을 넣는다.
## AAR(google-services.json으로 만든 것)이 없으면 아무것도 넣지 않는다. 플러그인 v2는 Gradle 빌드 내보내기에서만 들어간다
## iOS (341 §4): 설정 파일 GoogleService-Info.plist를 앱 번들에, Info.plist에 앱 델리게이트 프록시 끔.
## SDK(FirebaseAnalyticsCore)는 AdMob 내보내기의 SPM 패키지에 들어 있고(341 §2), 싱글톤은 fab_social_auth 확장에 있다(§3)

const AAR := "fab_analytics/bin/fab_analytics.aar"
## iOS Firebase를 앱에 넣나 (341 §12: 2026-11-15 보류 — App Store 라벨·기기 확인 전). 켤 때는 AdMob SPM 목록의 firebase 줄도 함께
const IOS_FIREBASE := false
## iOS Firebase 설정 (저장소에 넣는다 — 앱 번들에 그대로 들어가는 공개 설정, 341 §9 판단 5)
const IOS_CONFIG := "res://ios_plugins/firebase/GoogleService-Info.plist"
## Firebase가 UIApplicationDelegate를 바꿔치기하지 않게 (로그인 URL 처리와 겹치지 않게, 341 §9 판단 4)
const IOS_PLIST := "<key>FirebaseAppDelegateProxyEnabled</key><false/>\n"

var _export: AndroidExport
var _ios_export: IOSExport


func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)
	_ios_export = IOSExport.new()
	add_export_plugin(_ios_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
	remove_export_plugin(_ios_export)
	_ios_export = null


class AndroidExport extends EditorExportPlugin:
	## android_plugins/analytics/plugin/build.gradle의 버전과 같게 둔다
	const DEPENDENCIES := [
		"com.google.firebase:firebase-analytics:23.2.0",
	]

	func _get_name() -> String:
		return "FabAnalytics"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _has_aar() -> bool:
		var ok := FileAccess.file_exists("res://addons/" + AAR)
		if not ok:
			push_warning("FabAnalytics: %s 없음 — Firebase 없이 내보낸다 (tools/build_analytics_plugin.sh)" % AAR)
		return ok

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# res://addons/ 기준 경로
		return PackedStringArray([AAR]) if _has_aar() else PackedStringArray()

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(DEPENDENCIES) if _has_aar() else PackedStringArray()


class IOSExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "FabAnalyticsIOS"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformIOS

	## 설정 파일이 없으면 아무것도 넣지 않는다 (싱글톤은 plist가 없으면 쉰다)
	func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		if not features.has("ios") or not IOS_FIREBASE:
			return
		if not FileAccess.file_exists(IOS_CONFIG):
			push_warning("FabAnalytics: %s 없음 — iOS는 Firebase 없이 내보낸다 (341 §4)" % IOS_CONFIG)
			return
		_add_bundle_file(IOS_CONFIG)
		_add_plist_content(IOS_PLIST)

	# Godot 4.7은 apple_embedded 이름, 그 전은 ios 이름 (AdMob 내보내기와 같은 대체)
	func _add_bundle_file(path: String) -> void:
		if has_method("add_apple_embedded_platform_bundle_file"):
			call("add_apple_embedded_platform_bundle_file", path)
		elif has_method("add_ios_bundle_file"):
			call("add_ios_bundle_file", path)

	func _add_plist_content(content: String) -> void:
		if has_method("add_apple_embedded_platform_plist_content"):
			call("add_apple_embedded_platform_plist_content", content)
		elif has_method("add_ios_plist_content"):
			call("add_ios_plist_content", content)
