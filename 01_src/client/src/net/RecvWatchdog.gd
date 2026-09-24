class_name RecvWatchdog
extends RefCounted
## 받기 시간 제한 (구현사항 27 §6). 열린 뒤 TIMEOUT_MS 동안 받은 것이 없으면 만료.
## 멀쩡한 연결은 5초마다 pong, 판 중에는 50ms마다 turn이 온다.

const TIMEOUT_MS := 10000

var _last_ms := -1


func opened(now_ms: int) -> void:
	_last_ms = now_ms


func received(now_ms: int) -> void:
	if _last_ms >= 0:
		_last_ms = now_ms


func expired(now_ms: int) -> bool:
	return _last_ms >= 0 and now_ms - _last_ms >= TIMEOUT_MS
