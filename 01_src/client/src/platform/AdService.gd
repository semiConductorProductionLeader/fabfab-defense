class_name AdService
extends RefCounted
## 보상형 광고 (구현사항 13 §10). 실제 SDK는 5단계에서 붙인다.

signal finished(kind: String, rewarded: bool)


func show_rewarded(_kind: String) -> void:
	pass
