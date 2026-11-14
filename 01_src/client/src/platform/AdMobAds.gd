class_name AdMobAds
extends AdService
## 진짜 보상형 광고 (구현사항 264 §4-3). 흐름(동의·시작·미리 불러오기·기다림·지급 판단·소리)만 여기, SDK 호출은 sdk(AdMobSdk 또는 테스트 가짜).
## 지급은 SDK의 보상 신호(earned)가 왔을 때만. 닫힘(dismissed)이 보상 신호보다 먼저 올 수 있어 잠깐 기다린다.

## 누르고 이만큼 안에 못 불러오면 TIMEOUT
const LOAD_TIMEOUT_SEC := 15.0
## 불러 둔 광고는 이만큼 지나면 버리고 다시 (구글 권장 1시간 안)
const AD_MAX_AGE_SEC := 55.0 * 60.0
## 닫힌 뒤 보상 신호를 기다리는 시간
const EARN_GRACE_SEC := 0.5
## 불러오기 실패 오류 코드 중 "채울 광고 없음" (안드로이드 GMA Next-Gen 3, iOS GADErrorNoFill 1)
const NO_FILL_CODES := {AdsConfig.ANDROID: 3, AdsConfig.IOS: 1}

enum Consent { IDLE, RUNNING, DONE }

var sdk: Object
var unit := ""
## 광고가 화면을 덮는 동안 게임 소리 끄기 (264 §5-3). 테스트가 바꾼다
var audio_pause: Callable = func(on: bool) -> void: Sfx.ad_pause(on)
var platform := AdsConfig.current_platform()

var _consent := Consent.IDLE
var _sdk_ready := false
var _initializing := false
var _loading_ad := false
## 불러 둔 광고와 그 나이
var _ad: Object = null
var _ad_age := 0.0
## 보여 주기를 기다리는 자리와 기다린 시간
var _want := ""
var _wait := 0.0
## loading(true)를 냈다 (false를 한 번 낼 차례)
var _loading_on := false
## 지금 화면에 있는 광고
var _showing := ""
var _showing_ad: Object = null
var _earned := false
var _dismissed := false
var _grace := 0.0
var _muted := false
var _ssv := {"user_id": "", "custom_data": ""}


func _init(p_sdk: Object, p_unit: String) -> void:
	sdk = p_sdk
	unit = p_unit


func available() -> bool:
	return true


func start() -> void:
	if _consent != Consent.IDLE:
		return
	_consent = Consent.RUNNING
	sdk.update_consent(_on_consent_updated)


func set_verification(user_id: String, custom_data: String) -> void:
	_ssv = {"user_id": user_id, "custom_data": custom_data}


func show_rewarded(kind: String) -> void:
	last_detail = ""
	if _want != "" or _showing != "":
		last_detail = "busy"
		_finish(kind, false, AdService.FAILED)
		return
	_want = kind
	_wait = 0.0
	if _ad != null:
		_present()
		return
	_set_loading(true)
	if _consent == Consent.IDLE:
		start()
	elif _consent == Consent.DONE:
		_init_sdk()  # 시작이 끝났으면 바로 불러오기 (_init_sdk가 이미 됐으면 _load)


func cancel_load() -> void:
	if _want == "":
		return
	var kind := _want
	_end_wait()
	_finish(kind, false, AdService.CANCELLED)


func privacy_options_required() -> bool:
	return _consent == Consent.DONE and sdk.privacy_options_required()


func show_privacy_options() -> void:
	sdk.show_privacy_options(func() -> void: pass)


func tick(delta_sec: float) -> void:
	if _want != "":
		_wait += delta_sec
		if _wait >= LOAD_TIMEOUT_SEC:
			var kind := _want
			_end_wait()
			_finish(kind, false, AdService.TIMEOUT)
	if _ad != null:
		_ad_age += delta_sec
		if _ad_age >= AD_MAX_AGE_SEC:
			sdk.destroy(_ad)
			_ad = null
			_load()
	if _showing != "" and _dismissed:
		_grace += delta_sec
		if _grace >= EARN_GRACE_SEC:
			_end_show()


## 테스트·화면용: 지금 불러 둔 광고가 있나, 기다리는 자리, 화면에 있는 자리
func has_ad() -> bool:
	return _ad != null


func waiting_kind() -> String:
	return _want


func showing_kind() -> String:
	return _showing


# ---- 동의·시작 ----

func _on_consent_updated(_ok: bool) -> void:
	if sdk.consent_form_needed():
		sdk.show_consent_form(_after_consent)
	else:
		_after_consent()


func _after_consent() -> void:
	if sdk.can_request_ads():
		_consent = Consent.DONE
		_init_sdk()
		return
	# 동의 정보를 못 받았거나 창이 닫히지 않음: 다음 광고 요청 때 다시
	_consent = Consent.IDLE
	if _want != "":
		var kind := _want
		_end_wait()
		last_detail = "consent"  # 콘솔에 동의 메시지가 없는 앱 id도 여기 (336 §0)
		_finish(kind, false, AdService.FAILED)


func _init_sdk() -> void:
	if _sdk_ready:
		_load()
		return
	if _initializing:
		return
	_initializing = true
	sdk.initialize(_on_initialized)


func _on_initialized() -> void:
	_initializing = false
	_sdk_ready = true
	_load()


# ---- 불러오기 ----

func _load() -> void:
	if _ad != null or _loading_ad or not _sdk_ready:
		return
	_loading_ad = true
	sdk.load_rewarded(unit, _on_loaded, _on_load_failed)


func _on_loaded(ad: Object) -> void:
	_loading_ad = false
	_ad = ad
	_ad_age = 0.0
	if _want != "":
		_present()


func _on_load_failed(code: int, message: String) -> void:
	_loading_ad = false
	if _want == "":
		return
	var kind := _want
	_end_wait()
	var no_fill := code == int(NO_FILL_CODES.get(platform, -999)) or message.to_lower().contains("no fill")
	if not no_fill:
		last_detail = detail_word("load_", code)
	_finish(kind, false, AdService.NO_FILL if no_fill else AdService.FAILED)


func _end_wait() -> void:
	_want = ""
	_wait = 0.0
	_set_loading(false)


func _set_loading(on: bool) -> void:
	if _loading_on == on:
		return
	_loading_on = on
	loading.emit(on)


# ---- 보여 주기 ----

func _present() -> void:
	var kind := _want
	_end_wait()
	var ad := _ad
	_ad = null
	_showing = kind
	_showing_ad = ad
	_earned = false
	_dismissed = false
	_grace = 0.0
	var ssv := _ssv
	_ssv = {"user_id": "", "custom_data": ""}
	sdk.show(ad, str(ssv["user_id"]), str(ssv["custom_data"]), {
		"showed": _on_showed,
		"earned": _on_earned,
		"dismissed": _on_dismissed,
		"show_failed": _on_show_failed,
	})


func _on_showed() -> void:
	_set_muted(true)


func _on_earned() -> void:
	if _showing == "":
		return
	_earned = true
	if _dismissed:
		_end_show()


func _on_dismissed() -> void:
	if _showing == "":
		return
	_dismissed = true
	_set_muted(false)
	if _earned:
		_end_show()


func _on_show_failed(code: int) -> void:
	if _showing == "":
		return
	var kind := _showing
	last_detail = detail_word("show_", code)
	_set_muted(false)
	_drop_showing()
	_finish(kind, false, AdService.FAILED)
	_load()


func _end_show() -> void:
	var kind := _showing
	var ok := _earned
	_drop_showing()
	_finish(kind, ok, AdService.CANCELLED)
	_load()


func _drop_showing() -> void:
	sdk.destroy(_showing_ad)
	_showing_ad = null
	_showing = ""
	_dismissed = false
	_earned = false
	_grace = 0.0


func _set_muted(on: bool) -> void:
	if _muted == on:
		return
	_muted = on
	audio_pause.call(on)


## 기록 낱말: 앞말 + 오류 코드 (음수는 x — 서버 낱말 규칙 [a-z0-9_], 336 §1)
static func detail_word(prefix: String, code: int) -> String:
	return prefix + ("x" if code < 0 else str(code))


func _finish(kind: String, ok: bool, code: String) -> void:
	last_code = "" if ok else code
	finished.emit(kind, ok)
