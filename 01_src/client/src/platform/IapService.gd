class_name IapService
extends RefCounted
## 인앱 결제 (구현사항 13 §10). 실제 스토어는 5단계에서 붙인다.

signal purchased(product_id: String, ok: bool)


func purchase(_product_id: String) -> void:
	pass
