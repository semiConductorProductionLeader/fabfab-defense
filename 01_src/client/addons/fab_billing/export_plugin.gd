@tool
extends EditorPlugin
## 안드로이드 결제 플러그인 (구현사항 215 §5): 안드로이드 내보내기에 AAR과 Maven 의존성을 넣는다.
## 플러그인 v2는 Gradle 빌드 내보내기에서만 들어간다. BILLING 권한은 결제 라이브러리 매니페스트가 합쳐 넣는다

var _export: AndroidExport


func _enter_tree() -> void:
	_export = AndroidExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class AndroidExport extends EditorExportPlugin:
	## android_plugins/billing/plugin/build.gradle의 버전과 같게 둔다
	const DEPENDENCIES := [
		"com.android.billingclient:billing:9.1.0",
	]

	func _get_name() -> String:
		return "FabBilling"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# res://addons/ 기준 경로
		return PackedStringArray(["fab_billing/bin/fab_billing.aar"])

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(DEPENDENCIES)
