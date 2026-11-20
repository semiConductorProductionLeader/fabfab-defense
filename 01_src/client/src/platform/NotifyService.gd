class_name NotifyService
extends RefCounted
## 로컬 알림 (구현사항 343 §5-0): 기기 안에서 예약하는 알림 (서버 푸시 아님).
## 기본 구현 = 플러그인이 없는 빌드(에디터·맥·헤드리스·에뮬레이터 프리셋): 아무것도 안 하고 available() = false
## → 묻는 창·설정 줄이 없다. 진짜 = NativeNotify (싱글톤 FabNotify — 안드로이드 플러그인 §5-1, iOS 확장 §5-2), 가짜 = FakeNotify.

const SINGLETON := "FabNotify"

## OS 권한 결과 (request_permission의 답 — 두 플랫폼 모두 낸다)
signal permission_result(granted: bool)


## 알림을 쓸 수 있는 빌드인가 (묻는 창·설정 줄을 보인다)
func available() -> bool:
	return false


## OS 알림 권한을 묻는다 → permission_result. 기본: 바로 거부
func request_permission() -> void:
	print("NotifyService: 이 빌드에는 알림이 없다")
	permission_result.emit(false)


## at_unix(유닉스 초)에 알림 하나. 같은 id는 바꾼다
func schedule(_id: int, _at_unix: int, _title: String, _body: String) -> void:
	pass


## 예약을 모두 지우고 떠 있는 알림도 지운다
func cancel_all() -> void:
	pass


## 343 §5-0: 싱글톤 FabNotify가 있으면 진짜, 없으면 기본
static func for_platform() -> NotifyService:
	if Engine.has_singleton(SINGLETON):
		return NativeNotify.new(Engine.get_singleton(SINGLETON))
	return NotifyService.new()
