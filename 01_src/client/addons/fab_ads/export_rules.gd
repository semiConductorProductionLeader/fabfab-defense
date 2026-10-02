extends RefCounted
## 광고 내보내기 규칙 (구현사항 264 §3-2). EditorExportPlugin은 편집기 밖(테스트)에서 만들 수 없어 판단은 여기 정적 함수로 두고,
## export_plugin.gd가 부른다. 테스트는 이 함수들을 직접 본다.

const ProjectSettingsService := preload("res://addons/admob/internal/services/project_settings_service.gd")
const AdsConfigScript := preload("res://src/platform/AdsConfig.gd")

const MANIFEST_APP_ID := "com.google.android.gms.ads.APPLICATION_ID"


## 안드로이드 내보내기에 SDK를 넣나: Gradle 빌드이고 이 빌드(디버그·출시)의 앱 id가 있을 때만
static func android_include(gradle: Variant, debug: bool) -> bool:
	return gradle == true and AdsConfigScript.app_id(AdsConfigScript.ANDROID, debug) != ""


## iOS 내보내기에 SDK를 넣나: 이 빌드의 앱 id가 있을 때만
static func ios_include(debug: bool) -> bool:
	return AdsConfigScript.app_id(AdsConfigScript.IOS, debug) != ""


## Poing 내보내기가 읽는 설정 값을 바꾼다: 앱 id는 디버그 = 구글 테스트 id, 출시 = fabdefense/ads/*. 그 밖은 null (바꾸지 않음)
static func setting_override(setting_name: String, debug: bool) -> Variant:
	if setting_name == ProjectSettingsService.get_android_setting_path("app_id"):
		return AdsConfigScript.app_id(AdsConfigScript.ANDROID, debug)
	if setting_name == ProjectSettingsService.get_ios_setting_path("app_id"):
		return AdsConfigScript.app_id(AdsConfigScript.IOS, debug)
	return null


## 매니페스트 application 안에 들어갈 앱 id 메타데이터 (Poing 내보내기와 같은 모양). 넣지 않으면 ""
static func android_manifest(gradle: Variant, debug: bool) -> String:
	if not android_include(gradle, debug):
		return ""
	return """
	<meta-data
		android:name="%s"
		android:value="%s"/>
	""" % [MANIFEST_APP_ID, AdsConfigScript.app_id(AdsConfigScript.ANDROID, debug)]


## Info.plist에 들어갈 앱 id (Poing 내보내기와 같은 모양). 넣지 않으면 ""
static func ios_plist_app_id(debug: bool) -> String:
	if not ios_include(debug):
		return ""
	return "<key>GADApplicationIdentifier</key><string>%s</string>\n" % AdsConfigScript.app_id(AdsConfigScript.IOS, debug)
