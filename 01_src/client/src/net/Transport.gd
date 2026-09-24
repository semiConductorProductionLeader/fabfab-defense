class_name Transport
extends RefCounted
## 입력 교환 인터페이스 (구현사항 11 §3). Sim을 모르고 정수 배열만 주고받는다.
## 보낸 입력은 보낸 쪽에도 돌아온다 (릴레이가 모두에게 뿌리는 것과 같다).

signal peer_disconnected(player_id: int)
signal peer_reconnected(player_id: int)
## 동료가 나감 (서버 릴레이, 구현사항 25 §6). 재접속 대기 없이 이어받는다
signal peer_left(player_id: int)
## 이 끝의 서버 연결이 끊김 (판을 계속할 수 없다)
signal connection_lost

## 이 끝의 플레이어
var player_id := 0
## 서버가 재접속 마감을 정한다 (구현사항 27 §5): 드라이버는 스스로 포기하지 않고 peer_left를 기다린다
var server_decides_abandon := false


## commands: 명령 5개씩 이어 붙인 배열 (빈 배열 가능)
func send_turn(_turn: int, _commands: PackedInt32Array) -> void:
	pass


func send_hash(_turn: int, _hash: int) -> void:
	pass


## 재접속 스냅샷을 돌아오는 동료에게 (서버가 전달, 27 §3)
func send_snapshot(_snapshot: Dictionary) -> void:
	pass


## 판 나가기 (서버에 알리고 닫는다)
func leave() -> void:
	pass


## 판이 끝나 연결을 닫는다
func close() -> void:
	pass


## [{kind: "turn", player_id, turn, commands} | {kind: "hash", player_id, turn, hash}]
func poll() -> Array:
	return []


static func turn_msg(p: int, turn: int, commands: PackedInt32Array) -> Dictionary:
	return {"kind": "turn", "player_id": p, "turn": turn, "commands": commands}


static func hash_msg(p: int, turn: int, h: int) -> Dictionary:
	return {"kind": "hash", "player_id": p, "turn": turn, "hash": h}
