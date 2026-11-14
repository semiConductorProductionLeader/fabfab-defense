@tool
extends EditorPlugin
## 안드로이드 Firebase Analytics 플러그인 (구현사항 337 §2-2): 안드로이드 내보내기에 AAR과 Maven 의존성을 넣는다.
## AAR(google-services.json으로 만든 것)이 없으면 아무것도 넣지 않는다. 플러그인 v2는 Gradle 빌드 내보내기에서만 들어간다

const AAR := "fab_analytics/bin/fab_analytics.aar"

var _export: AndroidExport


func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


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
