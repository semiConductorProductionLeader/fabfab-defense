class_name MovementSystem
extends RefCounted
## 틱 처리 3단계: 적 이동 (구현사항 07 §5). 적 ID 순서.
## 속도 = 기본 × 루프 유물 감속(151 §4) × 대시 × 2페이즈 × 감속, 한 단계씩 곱하고 바로 나눈다. 기절이면 멈추지만 타이머는 줄어든다.


static func step(state: MatchState) -> void:
	for e in state.enemies:
		var stunned := e.stun_ticks > 0
		var v := e.def.speed_per_tick
		if e.loop_id < state.loop_speed_bp.size():
			var scaled := v * state.loop_speed_bp[e.loop_id] + e.move_rem
			e.move_rem = scaled % SimConst.BP
			v = scaled / SimConst.BP
		if e.dash_ticks > 0:
			v = v * e.def.g_speed_bp / SimConst.BP
		if e.phase2:
			v = v * e.def.g_speed_bp / SimConst.BP
		if e.slow_ticks > 0:
			v = v * e.slow_bp / SimConst.BP
		if e.stun_ticks > 0:
			e.stun_ticks -= 1
		if e.dash_ticks > 0:
			e.dash_ticks -= 1
		if e.slow_ticks > 0:
			e.slow_ticks -= 1
			if e.slow_ticks == 0:
				e.slow_bp = SimConst.BP
		if e.vuln_ticks > 0:
			e.vuln_ticks -= 1
			if e.vuln_ticks == 0:
				e.vuln_bp = SimConst.BP
		if not stunned:
			e.progress += v
