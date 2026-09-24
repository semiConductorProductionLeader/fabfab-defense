class_name FakeIap
extends IapService
## 바로 끝나는 결제. fail_next면 한 번 실패한다.

var fail_next := false


func purchase(product_id: String) -> void:
	var ok := not fail_next
	fail_next = false
	purchased.emit(product_id, ok)
