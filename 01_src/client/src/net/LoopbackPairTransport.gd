class_name LoopbackPairTransport
extends Transport
## 테스트용 한 쌍 (구현사항 11 §3). 한 프로세스 안에서 드라이버 두 개를 잇는다.
## 지연(poll 수), 도착 순서 섞기, 끊김·복구를 흉내 낸다.

## 상대 끝. 서로 강한 참조를 가지면 순환 참조로 해제되지 않으므로 약한 참조로 둔다
var _peer_ref: WeakRef
## 받는 쪽 poll 몇 번 뒤에 도착하는가
var latency_polls := 0
## [남은 poll 수, 메시지]
var _inbox := []
var _rng: RandomNumberGenerator
## 끊겼는가 (끊긴 끝은 보내지도 받지도 못한다)
var _cut := false


static func create_pair(latency: int = 0, shuffle_seed: int = 0) -> Array:
	var a := LoopbackPairTransport.new()
	var b := LoopbackPairTransport.new()
	a.player_id = 0
	b.player_id = 1
	a._peer_ref = weakref(b)
	b._peer_ref = weakref(a)
	for t: LoopbackPairTransport in [a, b]:
		t.latency_polls = latency
		if shuffle_seed != 0:
			t._rng = RandomNumberGenerator.new()
			t._rng.seed = shuffle_seed + t.player_id
	return [a, b]


func send_turn(turn: int, commands: PackedInt32Array) -> void:
	_broadcast(Transport.turn_msg(player_id, turn, commands))


func send_hash(turn: int, h: int) -> void:
	_broadcast(Transport.hash_msg(player_id, turn, h))


func poll() -> Array:
	if _cut:
		_inbox.clear()
		return []
	var out := []
	var keep := []
	for item in _inbox:
		if item[0] <= 0:
			out.append(item[1])
		else:
			item[0] -= 1
			keep.append(item)
	_inbox = keep
	if _rng != null:
		for i in range(out.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var tmp = out[i]
			out[i] = out[j]
			out[j] = tmp
	return out


## player 쪽을 끊는다. 남은 쪽에 peer_disconnected.
func cut(player: int) -> void:
	var gone := self if player == player_id else _peer()
	gone._cut = true
	gone._inbox.clear()
	# 끊기기 전에 보낸 메시지는 끊김 알림보다 먼저 전달된 것으로 친다 (구현사항 11 §3 순서 약속):
	# 아직 가는 중인 것은 버린다
	var stay = gone._peer()
	stay._inbox = stay._inbox.filter(func(q: Array) -> bool: return q[1]["player_id"] != player)
	stay.peer_disconnected.emit(player)


## 다시 잇는다. 남은 쪽에 peer_reconnected. 끊긴 동안의 메시지는 버렸다.
func restore(player: int) -> void:
	var back := self if player == player_id else _peer()
	back._cut = false
	back._inbox.clear()
	back._peer().peer_reconnected.emit(player)


func _broadcast(msg: Dictionary) -> void:
	if _cut:
		return
	_inbox.append([0, msg])
	var p := _peer()
	if p != null and not p._cut:
		p._inbox.append([latency_polls, msg])


func _peer() -> LoopbackPairTransport:
	return _peer_ref.get_ref()
