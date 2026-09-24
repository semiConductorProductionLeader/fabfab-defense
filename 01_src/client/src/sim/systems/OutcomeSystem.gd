class_name OutcomeSystem
extends RefCounted
## 틱 처리 7단계: 승패 판정 (요구사항 01 §2). 카운터 초과가 가장 먼저다.


static func check(state: MatchState, defs: Defs) -> void:
	if state.enemies.size() > state.counter_limit:
		state.outcome = SimConst.Outcome.LOSE_COUNTER
	else:
		WaveSystem.check_end(state, defs)
	if state.outcome != SimConst.Outcome.NONE:
		state.emit(SimConst.Ev.OUTCOME, {"outcome": state.outcome})
