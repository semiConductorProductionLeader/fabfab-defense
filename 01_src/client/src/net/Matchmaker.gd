class_name Matchmaker
extends RefCounted
## 매칭 인터페이스 (구현사항 15 §6). 클라이언트 단계는 FakeMatchmaker, 실제 서버 매칭은 서버 단계.

signal matched(local_player: int)
signal room_created(code: String)
## reason = 글자 키 (예: "ROOM_NOT_FOUND"). 글자의 {…} 값은 fail_args
signal failed(reason: String)

## 방 코드 글자: 헷갈리는 0, O, 1, I를 뺀 32자
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LEN := 6

## 이번 매칭의 닉네임 (자리 순서, 각 {a, n, num} 또는 {}) — 272 §4-4. 성사 때 채운다
var names: Array = []

## 마지막 failed 글자에 넣을 값 (예: MATCH_RESTRICTED {n: 분}). 다른 실패는 {} (29 §5)
var fail_args := {}


static func code_valid(code: String) -> bool:
	if code.length() != CODE_LEN:
		return false
	for c in code:
		if not CODE_CHARS.contains(c):
			return false
	return true


## 자리 lp의 동료 닉네임. 모르면 {}
func partner_name(lp: int) -> Dictionary:
	var i := 1 - lp
	return names[i] if i >= 0 and i < names.size() and names[i] is Dictionary else {}


func find_random(_difficulty: int) -> void:
	pass


func create_room(_difficulty: int) -> void:
	pass


func join_room(_code: String) -> void:
	pass


func cancel() -> void:
	pass


## 가짜 구현의 시간 진행 (화면이 매 프레임 부른다)
func advance(_delta_sec: float) -> void:
	pass


## 매칭된 판 {config: MatchConfig, transport: Transport, delay: int, player: int}을 한 번 넘긴다.
## 빈 딕셔너리면 App이 가짜 협동(녹화 재생)으로 판을 만든다 (구현사항 25 §6)
func take_match() -> Dictionary:
	return {}
