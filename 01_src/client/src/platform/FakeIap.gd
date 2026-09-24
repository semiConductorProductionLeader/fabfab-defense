class_name FakeIap
extends IapService
## 가짜 결제. 기본은 바로 끝난다. fail_next면 한 번 실패, hold면 resolve(ok)까지 결과를 미룬다 (13 §10).

var fail_next := false
var hold := false
var _pending: Array[String] = []


func purchase(product_id: String) -> void:
	if hold:
		_pending.append(product_id)
		return
	var ok := not fail_next
	fail_next = false
	purchased.emit(product_id, ok, _receipt(product_id, ok))


## hold 중인 가장 오래된 결제를 끝낸다
func resolve(ok: bool) -> void:
	if _pending.size() > 0:
		var id: String = _pending.pop_front()
		purchased.emit(id, ok, _receipt(id, ok))


## 가짜 영수증 fake:<id>:<무작위> (서버 FakeReceiptVerifier가 받는다)
static func _receipt(id: String, ok: bool) -> String:
	return "fake:%s:%d" % [id, randi()] if ok else ""
