class_name MetaStore
extends RefCounted
## 영구 데이터 저장소 인터페이스 (구현사항 13 §4). 서버 단계에서 서버 저장으로 바꾼다.


func load_profile(_meta: MetaDefs) -> Profile:
	assert(false, "MetaStore.load_profile is abstract")
	return null


func save_profile(_p: Profile) -> bool:
	assert(false, "MetaStore.save_profile is abstract")
	return false
