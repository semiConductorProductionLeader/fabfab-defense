class_name IapService
extends RefCounted
## 인앱 결제 (구현사항 13 §10). 실제 스토어는 5단계에서 붙인다.

## receipt = 스토어 영수증 (서버가 확인한다, 구현사항 37 §3). 실패면 ""
signal purchased(product_id: String, ok: bool, receipt: String)


func purchase(_product_id: String) -> void:
	pass
