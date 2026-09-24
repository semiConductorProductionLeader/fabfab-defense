class_name FakeAds
extends AdService
## 가짜 광고. 기본은 바로 끝난다. fail_next면 한 번 실패, hold면 resolve(ok)까지 결과를 미룬다 (13 §10).

var fail_next := false
var hold := false
var _pending: Array[String] = []


func show_rewarded(kind: String) -> void:
	if hold:
		_pending.append(kind)
		return
	var ok := not fail_next
	fail_next = false
	finished.emit(kind, ok)


## hold 중인 가장 오래된 광고를 끝낸다
func resolve(ok: bool) -> void:
	if _pending.size() > 0:
		finished.emit(_pending.pop_front(), ok)
