class_name FakeAds
extends AdService
## 가짜 광고. 기본은 바로 끝난다. fail_next면 한 번 실패(fail_code, 기본 CANCELLED), hold면 resolve(ok)까지 결과를 미룬다 (13 §10).
## unavailable이면 available() == false (264 §4-1). 받은 서버 측 확인 값은 verification에 남는다 (테스트용)

var fail_next := false
var fail_code := AdService.CANCELLED
var hold := false
## hold 중에 loading(true/false)을 낸다 (진짜 광고의 불러오기 기다림 흉내)
var emit_loading := false
var unavailable := false
var started := 0
var cancelled := 0
var privacy_required := false
var privacy_shown := 0
## 마지막 set_verification {user_id, custom_data}
var verification := {}
## show_rewarded 때 실린 값 (보여 준 순서)
var shown_verifications: Array[Dictionary] = []
var _pending: Array[String] = []


func available() -> bool:
	return not unavailable


func start() -> void:
	started += 1


func set_verification(user_id: String, custom_data: String) -> void:
	verification = {"user_id": user_id, "custom_data": custom_data}


func show_rewarded(kind: String) -> void:
	shown_verifications.append(verification)
	verification = {}
	if unavailable:
		last_code = AdService.UNAVAILABLE
		finished.emit(kind, false)
		return
	if hold:
		_pending.append(kind)
		if emit_loading:
			loading.emit(true)
		return
	var ok := not fail_next
	fail_next = false
	last_code = "" if ok else fail_code
	finished.emit(kind, ok)


## hold 중인 가장 오래된 광고를 끝낸다
func resolve(ok: bool) -> void:
	if _pending.size() > 0:
		last_code = "" if ok else fail_code
		if emit_loading:
			loading.emit(false)
		finished.emit(_pending.pop_front(), ok)


func cancel_load() -> void:
	cancelled += 1
	if _pending.size() > 0:
		last_code = AdService.CANCELLED
		if emit_loading:
			loading.emit(false)
		finished.emit(_pending.pop_front(), false)


func privacy_options_required() -> bool:
	return privacy_required


func show_privacy_options() -> void:
	privacy_shown += 1
