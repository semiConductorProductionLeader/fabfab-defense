class_name FakeIap
extends IapService
## 가짜 결제. 기본은 바로 끝난다. fail_next면 한 번 실패, hold면 resolve(ok)까지 결과를 미룬다 (13 §10, 215 §3-1).

var fail_next := false
var hold := false
## 실패 코드 (fail_next·resolve(false) 때)
var fail_code := "FAILED"
## finish된 영수증 (테스트용)
var finished: Array[String] = []
## restore 부른 횟수 (테스트용)
var restores := 0
var _pending: Array[String] = []


func purchase(product_id: String) -> void:
	if hold:
		_pending.append(product_id)
		return
	var ok := not fail_next
	fail_next = false
	purchased.emit(product_id, ok, _receipt(product_id, ok), "" if ok else fail_code)


## hold 중인 가장 오래된 결제를 끝낸다
func resolve(ok: bool) -> void:
	if _pending.size() > 0:
		var id: String = _pending.pop_front()
		purchased.emit(id, ok, _receipt(id, ok), "" if ok else fail_code)


func finish(_product_id: String, receipt: String) -> void:
	finished.append(receipt)


## 복원은 없다 (can_restore 거짓). 부른 횟수만 센다 (테스트용)
func restore() -> void:
	restores += 1


## 가짜 영수증 fake:<id>:<무작위> (서버 FakeReceiptVerifier가 받는다)
static func _receipt(id: String, ok: bool) -> String:
	return "fake:%s:%d" % [id, randi()] if ok else ""
