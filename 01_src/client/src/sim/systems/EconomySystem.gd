class_name EconomySystem
extends RefCounted
## 틱 처리 6단계: HP ≤ 0 인 적 제거, 두 플레이어 모두 처치 보상 (요구사항 01 §5, 배율 rules.kill_reward_bp — 303 §3).
## 분열 기믹 자식은 죽은 적 순서대로 살아 남은 적 목록 뒤에 붙는다 (구현사항 07 §5).


static func cleanup_kills(state: MatchState, defs: Defs) -> void:
	var alive: Array[EnemyState] = []
	var dead: Array[EnemyState] = []
	for e in state.enemies:
		if e.hp > 0:
			alive.append(e)
			continue
		dead.append(e)
		# 처치 숫자(+n)는 플레이어 0이 실제로 받은 코인 (혼자 하기는 혼자 몫 배율, 협동은 각자 한 몫)
		var shown := 0
		for p in state.players:
			var got := pay(p, e.def.reward)
			if p == state.players[0]:
				shown += got
		state.emit(SimConst.Ev.ENEMY_KILLED, {"enemy_id": e.id, "def_id": e.def.id, "loop": e.loop_id, "reward": shown})
	state.enemies = alive
	for e in dead:
		GimmickSystem.spawn_split_children(state, defs, e)


## 처치 보상 한 번 (구현사항 303 §3): 조작하는 플레이어는 reward × kill_bp / 10000, 나머지 bp는 kill_carry로 이월한다.
## 아무도 조작하지 않는 플레이어(혼자 하기의 빈 구역)는 받지 않는다 — 혼자 하기 몫은 kill_bp가 두 몫을 담는다 (전 111 §2: 두 몫 그대로).
## 받은 코인을 돌려준다
static func pay(p: PlayerState, reward: int) -> int:
	if p.controlled_by < 0:
		return 0
	var raw := reward * p.kill_bp + p.kill_carry
	var got := raw / SimConst.BP
	p.kill_carry = raw % SimConst.BP
	p.coins += got
	return got
