class_name LocalTransport
extends Transport
## 혼자 하기. 보낸 입력을 그대로 돌려준다.

var _inbox := []


func _init(p: int = 0) -> void:
	player_id = p


func send_turn(turn: int, commands: PackedInt32Array) -> void:
	_inbox.append(Transport.turn_msg(player_id, turn, commands))


func send_hash(turn: int, h: int) -> void:
	_inbox.append(Transport.hash_msg(player_id, turn, h))


func poll() -> Array:
	var out := _inbox
	_inbox = []
	return out
