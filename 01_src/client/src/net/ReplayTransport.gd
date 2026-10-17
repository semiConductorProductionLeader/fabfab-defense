class_name ReplayTransport
extends Transport
## 가짜 동료 (구현사항 11 §3·§8). 내가 턴 T 입력을 보내면 녹화의 동료 턴 T 입력이 도착한다.
## 녹화가 끝난 뒤에는 빈 입력을 계속 보낸다. 지연·손실(재전송 흉내)·끊김을 흉내 낸다.

var recording: Recording
var partner := 1
## 동료 입력이 몇 poll 뒤에 도착하는가
var latency_polls := 0
## 메시지마다 이 확률(bp)로 latency_polls만큼 한 번 더 늦게 도착
var loss_bp := 0
var loss_seed := 1
## 내 송신 턴이 이 값에 이르면 동료가 끊긴다 / 돌아온다 (−1 = 없음)
var disconnect_at_turn := -1
var reconnect_at_turn := -1
## 튜토리얼: 켜져 있는 동안 동료는 빈 입력, 풀면 붙잡은 턴만큼 녹화를 늦춰 튼다 (구현사항 97 §2)
var hold_partner := false
var _held := 0
## 녹화가 지금 데이터로 만든 것이 아닐 때 (서버에서 받은 데이터, 329 §4-5): 녹화 대신 이 함수가 동료 입력을 낸다.
## func() -> Array (그 턴에 동료가 낼 명령들). 보낸 사람은 동료로 고친다
var live_partner := Callable()

var _inbox := []
var _rng: RandomNumberGenerator
var _offline := false
var _offline_from := -1


func _init(rec: Recording, local_player: int) -> void:
	recording = rec
	player_id = local_player
	partner = 1 - local_player


func send_turn(turn: int, commands: PackedInt32Array) -> void:
	_inbox.append([0, Transport.turn_msg(player_id, turn, commands)])
	if turn == disconnect_at_turn and not _offline:
		_offline = true
		_offline_from = turn
		peer_disconnected.emit(partner)
	if turn == reconnect_at_turn and _offline:
		_offline = false
		peer_reconnected.emit(partner)
		for t in range(_offline_from, turn):
			_deliver(Transport.turn_msg(partner, t, PackedInt32Array()))
	if not _offline:
		if hold_partner:
			_held += 1
			_deliver(Transport.turn_msg(partner, turn, PackedInt32Array()))
		else:
			_deliver(Transport.turn_msg(partner, turn, _partner_inputs(turn)))


func _partner_inputs(turn: int) -> PackedInt32Array:
	if not live_partner.is_valid():
		return recording.inputs_for(turn - _held, partner)
	var flat := PackedInt32Array()
	for c: PackedInt32Array in live_partner.call():
		var x := c.duplicate()
		if x.size() == Cmd.SIZE:
			x[1] = partner
		flat.append_array(x)
	return flat


func send_hash(turn: int, h: int) -> void:
	_inbox.append([0, Transport.hash_msg(player_id, turn, h)])


func poll() -> Array:
	var out := []
	var keep := []
	for item in _inbox:
		if item[0] <= 0:
			out.append(item[1])
		else:
			item[0] -= 1
			keep.append(item)
	_inbox = keep
	return out


func _deliver(msg: Dictionary) -> void:
	var wait := latency_polls
	if loss_bp > 0:
		if _rng == null:
			_rng = RandomNumberGenerator.new()
			_rng.seed = loss_seed
		if _rng.randi_range(0, 9999) < loss_bp:
			wait += latency_polls
	_inbox.append([wait, msg])
