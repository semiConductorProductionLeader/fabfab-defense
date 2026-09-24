class_name EconomySystem
extends RefCounted
## 틱 처리 6단계: HP ≤ 0 인 적 제거, 두 플레이어 모두 처치 보상 (요구사항 01 §5).
## 분열 기믹 자식은 죽은 적 순서대로 살아 남은 적 목록 뒤에 붙는다 (구현사항 07 §5).


static func cleanup_kills(state: MatchState, defs: Defs) -> void:
	var alive: Array[EnemyState] = []
	var dead: Array[EnemyState] = []
	for e in state.enemies:
		if e.hp > 0:
			alive.append(e)
			continue
		dead.append(e)
		for p in state.players:
			p.coins += e.def.reward
		state.emit(SimConst.Ev.ENEMY_KILLED, {"enemy_id": e.id, "def_id": e.def.id, "loop": e.loop_id, "reward": e.def.reward})
	state.enemies = alive
	for e in dead:
		GimmickSystem.spawn_split_children(state, defs, e)
