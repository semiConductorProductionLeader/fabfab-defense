class_name LockstepDriver
extends RefCounted
## 락스텝 드라이버 (구현사항 11 §4).


## 한 턴 = 턴을 시작할 때의 speed만큼 step_tick. 명령은 첫 틱에만 (구현사항 11 §2).
static func execute_turn(sim: Simulation, commands: Array, events_out: Array) -> void:
	var n := sim.state.speed
	for i in n:
		if sim.state.outcome != SimConst.Outcome.NONE:
			return
		sim.step_tick(commands if i == 0 else [])
		events_out.append_array(sim.state.events)
