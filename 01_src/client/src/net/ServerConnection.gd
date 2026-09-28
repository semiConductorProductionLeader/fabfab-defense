class_name ServerConnection
extends RefCounted
## 서버 WebSocket 연결 (구현사항 25 §6). JSON 메시지 하나 = 텍스트 프레임 하나.
## 열리기 전에 보낸 것은 모았다가 열리면 보낸다. 5초 동안 보낸 것이 없으면 ping.
## 열린 뒤 10초 동안 받은 것이 없으면 닫는다 (27 §6, RecvWatchdog).

const PING_MS := 5000
const CONNECT_TIMEOUT_MS := 5000
## 재접속 스냅샷(최대 1MB)을 주고받는다. 기본 64KB (27 §6)
const BUFFER_BYTES := 2 * 1024 * 1024

var url := ""
var _ws := WebSocketPeer.new()
var _queue: Array = []
var _was_open := false
var _closed := false
var _opened_at := 0
var _last_send_ms := 0
var _watchdog := RecvWatchdog.new()


func open(p_url: String) -> void:
	url = p_url
	_opened_at = Time.get_ticks_msec()
	_ws.inbound_buffer_size = BUFFER_BYTES
	_ws.outbound_buffer_size = BUFFER_BYTES
	if _ws.connect_to_url(url) != OK:
		_closed = true


func send(msg: Dictionary) -> void:
	if _closed:
		return
	if _was_open and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_now(msg)
	else:
		_queue.append(msg)


## 받은 메시지 (숫자는 정수로). 닫히면 is_closed()가 참이 된다
func poll() -> Array:
	if _closed:
		return []
	_ws.poll()
	var out := []
	var st := _ws.get_ready_state()
	var now := Time.get_ticks_msec()
	if st == WebSocketPeer.STATE_OPEN and not _was_open:
		_was_open = true
		_watchdog.opened(now)
		for m in _queue:
			_send_now(m)
		_queue.clear()
	while _ws.get_available_packet_count() > 0:
		_watchdog.received(now)
		var d: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if d is Dictionary:
			out.append(ServerProtocol.ints(d))
	if st == WebSocketPeer.STATE_OPEN and _watchdog.expired(now):
		close()
	elif st == WebSocketPeer.STATE_OPEN and now - _last_send_ms >= PING_MS:
		_send_now({"t": "ping"})
	elif st == WebSocketPeer.STATE_CLOSED:
		_closed = true
	elif not _was_open and now - _opened_at >= CONNECT_TIMEOUT_MS:
		close()
	return out


func is_open() -> bool:
	return not _closed and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


## 한 번이라도 열렸나 (열리기 전에 닫힘 = 그 주소에 닿지 못함, 248 §7-2)
func was_opened() -> bool:
	return _was_open


## 한 번 열렸다가 닫혔거나, 열기에 실패했다
func is_closed() -> bool:
	return _closed


func close() -> void:
	if _closed:
		return
	_ws.poll()
	_ws.close()
	_closed = true


func _send_now(msg: Dictionary) -> void:
	_ws.send_text(JSON.stringify(msg))
	_last_send_ms = Time.get_ticks_msec()
