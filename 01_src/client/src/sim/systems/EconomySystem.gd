class_name EconomySystem
extends RefCounted
## 틱 처리 6단계: HP ≤ 0 인 적 제거, 두 플레이어 모두 처치 보상 (요구사항 01 §5).


static func cleanup_kills(state: MatchState) -> void:
	var alive: Array[EnemyState] = []
	for e in state.enemies:
		if e.hp > 0:
			alive.append(e)
			continue
		for p in state.players:
			p.coins += e.def.reward
		state.emit(SimConst.Ev.ENEMY_KILLED, {"enemy_id": e.id, "def_id": e.def.id, "loop": e.loop_id, "reward": e.def.reward})
	state.enemies = alive
