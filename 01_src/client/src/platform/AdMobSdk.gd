class_name AdMobSdk
extends RefCounted
## Poing AdMob 플러그인을 부르는 얇은 다리 (구현사항 264 §2·§4-3). 흐름(상태·시간·지급 판단)은 AdMobAds가 갖는다.
## Poing 클래스 이름(MobileAds 등)을 코드에 쓰지 않고 스크립트를 load()한다: 그 클래스들은 불러오는 순간 정적 변수로
## 네이티브 싱글턴을 찾고, 편집기·헤드리스 테스트에서는 가짜 노드를 뿌리에 붙이기 때문이다 (CrashReport와 같은 방식).
## 그래서 이 객체는 싱글턴이 있을 때만 만든다 (AdService.for_platform). 테스트는 같은 메서드를 가진 가짜를 넣는다

const SINGLETON := "PoingGodotAdMob"
const SRC := "res://addons/admob/gdscript/src/"

## ConsentInformation.ConsentStatus / PrivacyOptionsRequirementStatus (Poing 값)
const CONSENT_NOT_REQUIRED := 1
const CONSENT_REQUIRED := 2
const CONSENT_OBTAINED := 3
const PRIVACY_REQUIRED := 2
## RequestConfiguration.TagForChildDirectedTreatment.FALSE, 최대 광고 등급 (264 §6-2)
const CHILD_DIRECTED_FALSE := 0
const MAX_RATING := "PG"


static func _script(path: String) -> Script:
	return load(SRC + path) as Script


func _consent_info() -> Object:
	return _script("ump/api/UserMessagingPlatform.gd").get("consent_information")


## 동의 정보 갱신 (UMP). done(ok: bool)
func update_consent(done: Callable) -> void:
	var params: Object = _script("ump/core/ConsentRequestParameters.gd").new()
	params.set("tag_for_under_age_of_consent", false)
	_consent_info().update(params, func() -> void: done.call(true), func(_e: Variant) -> void: done.call(false))


func consent_status() -> int:
	return int(_consent_info().get_consent_status())


## 동의 창을 띄워야 하나 (상태 REQUIRED이고 콘솔에 만든 창이 있음)
func consent_form_needed() -> bool:
	return consent_status() == CONSENT_REQUIRED and bool(_consent_info().get_is_consent_form_available())


## 동의 창을 불러와 보여 준다. 닫히거나 실패하면 done()
func show_consent_form(done: Callable) -> void:
	var ump := _script("ump/api/UserMessagingPlatform.gd")
	ump.call("load_consent_form", func(form: Object) -> void:
		form.show(func(_e: Variant) -> void: done.call()),
		func(_e: Variant) -> void: done.call())


## 광고를 요청해도 되나 (동의가 필요 없거나 받음)
func can_request_ads() -> bool:
	var st := consent_status()
	return st == CONSENT_NOT_REQUIRED or st == CONSENT_OBTAINED


func privacy_options_required() -> bool:
	return int(_consent_info().get_privacy_options_requirement_status()) == PRIVACY_REQUIRED


func show_privacy_options(done: Callable) -> void:
	_script("ump/api/UserMessagingPlatform.gd").call("show_privacy_options_form",
		func(_e: Variant) -> void: done.call())


## 요청 설정(아동 아님·최대 PG) 뒤 SDK 시작. done()
func initialize(done: Callable) -> void:
	var mobile_ads := _script("api/MobileAds.gd")
	var conf: Object = _script("api/core/RequestConfiguration.gd").new()
	conf.set("tag_for_child_directed_treatment", CHILD_DIRECTED_FALSE)
	conf.set("max_ad_content_rating", MAX_RATING)
	mobile_ads.call("set_request_configuration", conf)
	var listener: Object = _script("api/listeners/OnInitializationCompleteListener.gd").new()
	listener.set("on_initialization_complete", func(_status: Variant) -> void: done.call())
	mobile_ads.call("initialize", listener)


## 보상형 광고 불러오기. loaded(ad: Object) 또는 failed(code: int, message: String)
func load_rewarded(unit: String, loaded: Callable, failed: Callable) -> void:
	var cb: Object = _script("api/listeners/RewardedAdLoadCallback.gd").new()
	cb.set("on_ad_loaded", func(ad: Object) -> void: loaded.call(ad))
	cb.set("on_ad_failed_to_load", func(err: Object) -> void:
		failed.call(int(err.get("code")) if err != null else -1, str(err.get("message")) if err != null else ""))
	var loader: Object = _script("api/RewardedAdLoader.gd").new()
	loader.call("load", unit, _script("api/core/AdRequest.gd").new(), cb)


## 보여 주기. 서버 측 확인 값을 싣고, 신호마다 콜백: showed() · earned() · dismissed() · show_failed(code)
func show(ad: Object, user_id: String, custom_data: String, cb: Dictionary) -> void:
	var ssv: Object = _script("api/core/ServerSideVerificationOptions.gd").new()
	ssv.set("user_id", user_id)
	ssv.set("custom_data", custom_data)
	ad.call("set_server_side_verification_options", ssv)
	var fs: Object = ad.get("full_screen_content_callback")
	fs.set("on_ad_showed_full_screen_content", func() -> void: cb["showed"].call())
	fs.set("on_ad_dismissed_full_screen_content", func() -> void: cb["dismissed"].call())
	fs.set("on_ad_failed_to_show_full_screen_content", func(err: Object) -> void:
		cb["show_failed"].call(int(err.get("code")) if err != null else -1))
	var reward: Object = _script("api/listeners/OnUserEarnedRewardListener.gd").new()
	reward.set("on_user_earned_reward", func(_item: Variant) -> void: cb["earned"].call())
	ad.call("show", reward)


func destroy(ad: Object) -> void:
	if ad != null:
		ad.call("destroy")
