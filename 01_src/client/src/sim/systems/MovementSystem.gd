class_name MovementSystem
extends RefCounted
## 틱 처리 3단계: 적 이동. 기믹의 속도 보정은 다음 계획(스킬·기믹)에서 추가한다.


static func step(state: MatchState) -> void:
	for e in state.enemies:
		e.progress += e.def.speed_per_tick
