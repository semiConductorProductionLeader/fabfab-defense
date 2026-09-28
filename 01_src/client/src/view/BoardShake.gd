class_name BoardShake
extends RefCounted
## 판 흔들림 (구현사항 254 §5): 노드 몇 개(판 바닥·유닛/적 무리·연출 층)의 자리를 잠깐 흔들고 정확히 되돌린다.
## 흔들기 시작 때 자리를 적어 두고, 흔드는 중 다시 흔들면 적은 자리는 그대로 시간·크기만 늘린다 (밀려 쌓이지 않음).
## Control(HUD·버튼)은 넣지 않는다. 입력은 ViewTransform이 화면 좌표로 바꾸므로 노드 자리와 무관하다.

## 가로·세로 떨림 빠르기 (Hz) — 서로 달라 떨림이 둥글다
const FREQ_X := 47.0
const FREQ_Y := 61.0

var enabled := true
var _nodes: Array = []
var _base: Array[Vector2] = []
var _left := 0.0
var _dur := 0.0
var _amp := 0.0
var _t := 0.0


func _init(nodes: Array = []) -> void:
	set_nodes(nodes)


## 흔들 노드. 흔드는 중이면 먼저 되돌린다
func set_nodes(nodes: Array) -> void:
	stop()
	_nodes = nodes.duplicate()


func is_shaking() -> bool:
	return _left > 0.0


## amp px 크기로 sec초. 흔드는 중이면 남은 시간·크기 중 큰 쪽
func start(amp: float, sec: float) -> void:
	if not enabled or _nodes.is_empty() or amp <= 0.0 or sec <= 0.0:
		return
	if _left <= 0.0:
		_base.clear()
		for n in _nodes:
			_base.append((n as Node2D).position if _alive(n) else Vector2.ZERO)
		_t = 0.0
		_dur = sec
		_left = sec
		_amp = amp
	else:
		_amp = maxf(_amp * _left / _dur, amp)
		_dur = maxf(_left, sec)
		_left = _dur


func advance(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_t += delta
	if _left <= 0.0:
		stop()
		return
	var k := _amp * (_left / _dur)
	var off := Vector2(sin(TAU * FREQ_X * _t), cos(TAU * FREQ_Y * _t)) * k
	off = off.round()
	for i in _nodes.size():
		if _alive(_nodes[i]):
			(_nodes[i] as Node2D).position = _base[i] + off


## 곧바로 적어 둔 자리로
func stop() -> void:
	if _left > 0.0 or not _base.is_empty():
		for i in mini(_nodes.size(), _base.size()):
			if _alive(_nodes[i]):
				(_nodes[i] as Node2D).position = _base[i]
	_base.clear()
	_left = 0.0


func offset() -> Vector2:
	if _left <= 0.0 or _nodes.is_empty() or not _alive(_nodes[0]) or _base.is_empty():
		return Vector2.ZERO
	return (_nodes[0] as Node2D).position - _base[0]


static func _alive(n: Variant) -> bool:
	return is_instance_valid(n)
