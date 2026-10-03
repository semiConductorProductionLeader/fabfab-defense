class_name FakeMatchmaker
extends Matchmaker
## 가짜 매칭 (구현사항 15 §6): 정해진 시간 뒤 가짜 동료와 매칭된다. 로컬 플레이어는 0.

var match_seconds := 3.0
var _left := -1.0
var _rng := RandomNumberGenerator.new()


func find_random(_difficulty: int) -> void:
	names = []
	_left = match_seconds


func create_room(_difficulty: int) -> void:
	var code := ""
	for i in CODE_LEN:
		code += CODE_CHARS[_rng.randi_range(0, CODE_CHARS.length() - 1)]
	room_created.emit(code)
	_left = match_seconds


func join_room(code: String) -> void:
	if not code_valid(code):
		_left = -1.0
		failed.emit("ROOM_NOT_FOUND")
		return
	_left = match_seconds


func cancel() -> void:
	_left = -1.0


func advance(delta_sec: float) -> void:
	if _left < 0.0:
		return
	_left -= delta_sec
	if _left <= 0.0:
		_left = -1.0
		# 가짜 동료도 그럴듯한 닉네임 (272 §4-4). 로컬 자리 0은 App이 내 프로필로 채운다
		names = [{}, Nickname.random(_rng)]
		matched.emit(0)
