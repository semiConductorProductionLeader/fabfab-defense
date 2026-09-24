class_name LocalSession
extends RefCounted
## 2단계 임시 드라이버 (구현사항 09 §3). 락스텝 §1·§2의 입력 지연 0 경우와 같다.
## 3단계 LockstepDriver가 같은 공개 API로 대신한다.

const TURN_SEC := 0.05
const TURN_USEC := 50000
const MAX_TURNS_PER_FRAME := 4

var sim: Simulation
var local_player: int
## 판 전체 처치 수 (결과 화면)
var kills := 0

var _acc_usec := 0
var _queue: Array = []
var _events: Array = []
## 적 id → 마지막 턴 시작 때 진행도
var _prev := {}


func init(config: MatchConfig, defs: Defs, p_local_player: int) -> void:
	sim = Simulation.new()
	sim.init(config, defs)
	local_player = p_local_player


## 다음 턴 첫 틱에 적용한다. 보낸 사람은 이 기기의 플레이어로 고정한다.
func submit(cmd: PackedInt32Array) -> void:
	var c := cmd.duplicate()
	if c.size() == Cmd.SIZE:
		c[1] = local_player
	_queue.append(c)


func advance(delta_sec: float) -> int:
	if sim.state.outcome != SimConst.Outcome.NONE:
		return 0
	_acc_usec += int(round(delta_sec * 1000000.0))
	var turns := 0
	while _acc_usec >= TURN_USEC and turns < MAX_TURNS_PER_FRAME:
		_acc_usec -= TURN_USEC
		turns += 1
		_turn()
		if sim.state.outcome != SimConst.Outcome.NONE:
			_acc_usec = 0
			break
	if _acc_usec >= TURN_USEC:
		_acc_usec %= TURN_USEC
	return turns


func alpha() -> float:
	return float(_acc_usec) / TURN_USEC


func take_events() -> Array:
	var out := _events
	_events = []
	return out


func prev_progress(e: EnemyState) -> int:
	return _prev.get(e.id, e.progress)


func _turn() -> void:
	var st := sim.state
	_prev.clear()
	for e in st.enemies:
		_prev[e.id] = e.progress
	var n := st.speed
	var cmds := _queue
	_queue = []
	for i in n:
		sim.step_tick(cmds if i == 0 else [])
		for ev in st.events:
			_events.append(ev)
			if ev["type"] == SimConst.Ev.ENEMY_KILLED:
				kills += 1
		if st.outcome != SimConst.Outcome.NONE:
			break
