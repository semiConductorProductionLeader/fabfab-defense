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
		# 처치 숫자(+n)는 플레이어 0이 실제로 받은 코인 (혼자 하기는 두 몫, 협동은 각자 한 몫)
		var shown := 0
		for p in state.players:
			var payee := _payee(state, p)
			payee.coins += e.def.reward
			if payee == state.players[0]:
				shown += e.def.reward
		state.emit(SimConst.Ev.ENEMY_KILLED, {"enemy_id": e.id, "def_id": e.def.id, "loop": e.loop_id, "reward": shown})
	state.enemies = alive
	for e in dead:
		GimmickSystem.spawn_split_children(state, defs, e)


## 혼자 하기(구현사항 111 §2): 아무도 조작하지 않는 플레이어 몫은 플레이어 0이 받는다 (협동 두 사람 몫 = 혼자 한 사람 몫)
static func _payee(state: MatchState, p: PlayerState) -> PlayerState:
	return state.players[0] if p.controlled_by < 0 else p
