class_name AdsConfig
extends RefCounted
## AdMob id 고르기 (구현사항 264 §3-1). 디버그 빌드 = 구글 테스트 id (공개 값), 출시 = 프로젝트 설정 `fabdefense/ads/*`.
## 내보내기 플러그인(`addons/fab_ads`)과 런타임(`AdService.for_platform`)이 같이 쓴다.

const ANDROID := "android"
const IOS := "ios"

## 구글이 공개한 테스트 id (https://developers.google.com/admob — 테스트 광고)
const TEST_APP_ID := {
	ANDROID: "ca-app-pub-3940256099942544~3347511713",
	IOS: "ca-app-pub-3940256099942544~1458002511",
}
const TEST_REWARDED := {
	ANDROID: "ca-app-pub-3940256099942544/5224354917",
	IOS: "ca-app-pub-3940256099942544/1712485313",
}
const SETTING_APP_ID := "fabdefense/ads/%s_app_id"
const SETTING_REWARDED := "fabdefense/ads/%s_rewarded"


## 이 빌드의 앱 id. 출시인데 설정이 비면 "" (→ SDK를 넣지 않는다, 264 §3-2)
static func app_id(platform: String, debug: bool) -> String:
	if debug:
		return TEST_APP_ID.get(platform, "")
	return _setting(SETTING_APP_ID % platform)


## 이 빌드의 보상형 광고 단위 id. 출시인데 설정이 비면 ""
static func rewarded_unit(platform: String, debug: bool) -> String:
	if debug:
		return TEST_REWARDED.get(platform, "")
	return _setting(SETTING_REWARDED % platform)


## 지금 실행 중인 플랫폼 ("android"·"ios", 그 밖은 "")
static func current_platform() -> String:
	match OS.get_name():
		"Android":
			return ANDROID
		"iOS":
			return IOS
	return ""


static func _setting(key: String) -> String:
	if not ProjectSettings.has_setting(key):
		return ""
	return str(ProjectSettings.get_setting(key)).strip_edges()
