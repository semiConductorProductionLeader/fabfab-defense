@tool
extends EditorPlugin
## 안드로이드 로컬 알림 플러그인 (구현사항 343 §5-1): 안드로이드 내보내기에 AAR과 Maven 의존성을 넣는다.
## 플러그인 v2는 Gradle 빌드 내보내기에서만 들어간다

var _export: AndroidExport


func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class AndroidExport extends EditorExportPlugin:
	## android_plugins/notify/plugin/build.gradle의 버전과 같게 둔다
	const DEPENDENCIES := [
		"androidx.core:core-ktx:1.15.0",
	]

	func _get_name() -> String:
		return "FabNotify"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# res://addons/ 기준 경로
		return PackedStringArray(["fab_notify/bin/fab_notify.aar"])

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(DEPENDENCIES)
