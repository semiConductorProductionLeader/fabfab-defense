class_name FakeServerConnection
extends ServerConnection
## 테스트용 서버 연결: 보낸 메시지를 모으고, 받을 메시지를 넣는다 (구현사항 25 §8).

var sent: Array = []
var _incoming: Array = []
var _fake_closed := false


func open(p_url: String) -> void:
	url = p_url


func send(msg: Dictionary) -> void:
	if not _fake_closed:
		sent.append(msg)


func push(msg: Dictionary) -> void:
	_incoming.append(msg)


func simulate_close() -> void:
	_fake_closed = true


func poll() -> Array:
	var out := _incoming
	_incoming = []
	return out


func is_open() -> bool:
	return not _fake_closed


func is_closed() -> bool:
	return _fake_closed


func close() -> void:
	_fake_closed = true
