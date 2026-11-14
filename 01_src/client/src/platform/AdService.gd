class_name AdService
extends RefCounted
## 보상형 광고 (구현사항 13 §10 → 264 §4-1). 진짜 = AdMobAds, 가짜 = FakeAds, 광고를 못 쓰는 출시 빌드 = UnavailableAds.

## rewarded = 끝까지 봐서 보상 신호가 왔다. 아니면 last_code가 까닭
signal finished(kind: String, rewarded: bool)
## 광고를 기다리는 동안 true (화면이 기다림 창을 띄운다)
signal loading(on: bool)

## 실패 까닭 (264 §4-1)
const CANCELLED := "CANCELLED"
const NO_FILL := "NO_FILL"
const FAILED := "FAILED"
const TIMEOUT := "TIMEOUT"
const UNAVAILABLE := "UNAVAILABLE"

## 마지막 finished(false)의 까닭 ("" = 성공)
var last_code := ""
## 까닭의 자세한 낱말 — 플레이 기록 `ad` k2용 (336 §1: `consent`·`load_<코드>`·`show_<코드>`·`busy`, 모르면 "")
var last_detail := ""


## 이 기기에서 광고를 보여 줄 수 있나 (false면 화면이 "광고 없음"으로 잠근다, 264 §5-1)
func available() -> bool:
	return true


## 앱 시작 때 한 번: 동의 → SDK 시작 → 미리 불러오기
func start() -> void:
	pass


## 다음 show_rewarded에 실을 서버 측 확인 값 (264 §7-1)
func set_verification(_user_id: String, _custom_data: String) -> void:
	pass


func show_rewarded(_kind: String) -> void:
	pass


## 불러오기를 기다리는 중이면 그만둔다 → finished(kind, false), CANCELLED
func cancel_load() -> void:
	pass


## 설정 창에 "광고 개인정보 설정"을 보이나 (UMP, 264 §6-1)
func privacy_options_required() -> bool:
	return false


func show_privacy_options() -> void:
	pass


## 매 프레임 (MetaContext.advance): 시간 넘김 등
func tick(_delta_sec: float) -> void:
	pass


## 264 §4-2: 서버 없음 → 가짜, 광고 SDK 싱글턴 + 단위 id → 진짜, 디버그 → 가짜, 그 밖 → 볼 수 없음
static func for_platform(has_server: bool) -> AdService:
	if not has_server:
		return FakeAds.new()
	var platform := AdsConfig.current_platform()
	var unit := AdsConfig.rewarded_unit(platform, OS.is_debug_build())
	if Engine.has_singleton(AdMobSdk.SINGLETON) and unit != "":
		return AdMobAds.new(AdMobSdk.new(), unit)
	if OS.is_debug_build():
		return FakeAds.new()
	return UnavailableAds.new()
