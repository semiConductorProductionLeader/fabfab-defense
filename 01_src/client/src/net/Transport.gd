class_name Transport
extends RefCounted
## 입력 교환 인터페이스 (구현사항 11 §3). Sim을 모르고 정수 배열만 주고받는다.
## 보낸 입력은 보낸 쪽에도 돌아온다 (릴레이가 모두에게 뿌리는 것과 같다).

signal peer_disconnected(player_id: int)
signal peer_reconnected(player_id: int)

## 이 끝의 플레이어
var player_id := 0


## commands: 명령 5개씩 이어 붙인 배열 (빈 배열 가능)
func send_turn(_turn: int, _commands: PackedInt32Array) -> void:
	pass


func send_hash(_turn: int, _hash: int) -> void:
	pass


## [{kind: "turn", player_id, turn, commands} | {kind: "hash", player_id, turn, hash}]
func poll() -> Array:
	return []


static func turn_msg(p: int, turn: int, commands: PackedInt32Array) -> Dictionary:
	return {"kind": "turn", "player_id": p, "turn": turn, "commands": commands}


static func hash_msg(p: int, turn: int, h: int) -> Dictionary:
	return {"kind": "hash", "player_id": p, "turn": turn, "hash": h}
