class_name WebSocketTransport
extends Transport
## 서버 릴레이 Transport (구현사항 25 §6, 11 §3). 보낸 입력은 서버가 보낸 쪽에도 돌려준다.

var conn: ServerConnection
var _lost := false
## 매칭 연결에서 이미 읽은 메시지 (matched 뒤에 같은 묶음으로 온 것)
var _pending: Array = []
## 마지막 peer_reconnected 번호. 스냅샷에 실어 서버가 옛 스냅샷을 버리게 한다 (27 §4)
var _rejoin_n := 0


func _init(p_conn: ServerConnection, p_player: int) -> void:
	conn = p_conn
	player_id = p_player
	server_decides_abandon = true


func send_turn(turn: int, commands: PackedInt32Array) -> void:
	conn.send({"t": "turn", "n": turn, "c": Array(commands)})


func send_hash(turn: int, h: int) -> void:
	conn.send({"t": "hash", "n": turn, "h": h})


func poll() -> Array:
	var out := []
	var msgs := _pending
	_pending = []
	msgs.append_array(conn.poll())
	for m: Dictionary in msgs:
		match m.get("t"):
			"turn":
				out.append(Transport.turn_msg(m["p"], m["n"], PackedInt32Array(m["c"])))
			"hash":
				out.append(Transport.hash_msg(m["p"], m["n"], m["h"]))
			"peer_left":
				peer_left.emit(m["player"])
			"peer_disconnected":
				peer_disconnected.emit(m["player"])
			"peer_reconnected":
				_rejoin_n = int(m.get("n", 0))
				peer_reconnected.emit(m["player"])
	if conn.is_closed() and not _lost:
		_lost = true
		connection_lost.emit()
	return out


func send_snapshot(snapshot: Dictionary) -> void:
	conn.send({"t": "snapshot", "n": _rejoin_n, "data": snapshot})


func add_pending(msgs: Array) -> void:
	_pending.append_array(msgs)


func leave() -> void:
	conn.send({"t": "leave"})
	close()


func close() -> void:
	_lost = true
	conn.close()
