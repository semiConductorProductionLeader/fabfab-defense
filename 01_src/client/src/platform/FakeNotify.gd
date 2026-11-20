class_name FakeNotify
extends NotifyService
## 가짜 로컬 알림 (구현사항 343 §5-0, 테스트·에디터용): 부른 것을 기록한다.
## available은 기본 false — 에디터·테스트의 설정 창 배치·로비 자동 창이 바뀌지 않게. 보려면 available_override를 true로

var available_override := false
## 권한 요청에 줄 답. auto_answer가 false면 answer()를 부를 때까지 기다린다
var grant := true
var auto_answer := true
## request_permission()을 부른 횟수
var permission_requests := 0
## 예약된 알림 [{id, at, title, body}] (cancel_all이 비운다)
var scheduled: Array = []
## schedule()을 부른 횟수 (지워도 남는다)
var schedule_calls := 0
var cancel_calls := 0


func available() -> bool:
	return available_override


func request_permission() -> void:
	permission_requests += 1
	if auto_answer:
		permission_result.emit(grant)


## 기다리던 권한 요청에 답한다 (auto_answer = false일 때)
func answer(granted: bool) -> void:
	permission_result.emit(granted)


func schedule(id: int, at_unix: int, title: String, body: String) -> void:
	schedule_calls += 1
	scheduled = scheduled.filter(func(e: Dictionary) -> bool: return e["id"] != id)
	scheduled.append({"id": id, "at": at_unix, "title": title, "body": body})


func cancel_all() -> void:
	cancel_calls += 1
	scheduled.clear()
