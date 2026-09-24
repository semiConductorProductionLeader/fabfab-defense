class_name FakeAds
extends AdService
## 바로 끝나는 광고. fail_next면 한 번 실패한다.

var fail_next := false


func show_rewarded(kind: String) -> void:
	var ok := not fail_next
	fail_next = false
	finished.emit(kind, ok)
