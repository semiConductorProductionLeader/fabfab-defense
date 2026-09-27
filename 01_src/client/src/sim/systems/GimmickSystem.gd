class_name GimmickSystem
extends RefCounted
## 틱 처리 4단계: 적 기믹 (구현사항 07 §5). 적 ID 순서로 과열(141 §3) → 재생 → 2페이즈 → 오라 → 해킹 → 소환 주기(230 §2).
## 소환 자식은 모든 적의 기믹을 처리한 뒤 목록 끝에 붙는다.
## 분열은 6단계(처치 정리)에서 spawn_split_children으로 처리한다.

const HP_PER_SEC_DIV := SimConst.TICKS_PER_SEC


static func step(state: MatchState, defs: Defs) -> void:
	var epos: Array[Vector2i] = []
	for e in state.enemies:
		epos.append(defs.map.enemy_pos(e.loop_id, e.progress))
	var summoners: Array[EnemyState] = []
	for i in epos.size():
		var e := state.enemies[i]
		if e.hp <= 0:
			continue
		EnemyOps.burn_tick(e)
		if e.hp <= 0:
			continue
		match e.def.gimmick_type:
			SimConst.Gimmick.REGEN:
				_regen(e)
			SimConst.Gimmick.PHASE2:
				_phase2(state, e)
			SimConst.Gimmick.AURA_REGEN:
				_aura(state, epos, i)
			SimConst.Gimmick.HACK:
				_hack(state, defs, e, epos[i])
			SimConst.Gimmick.SUMMON:
				e.hack_cd -= 1
				if e.hack_cd <= 0:
					e.hack_cd = e.def.g_interval_ticks
					summoners.append(e)
	for e in summoners:
		_spawn_children(state, defs, e)
		state.emit(SimConst.Ev.ENEMY_SUMMONED, {"enemy_id": e.id, "count": e.def.g_count})


static func _regen(e: EnemyState) -> void:
	if e.hp >= e.max_hp:
		return
	e.regen_acc += e.def.g_hp_per_sec
	var amount := e.regen_acc / HP_PER_SEC_DIV
	e.regen_acc %= HP_PER_SEC_DIV
	EnemyOps.heal(e, amount)


static func _phase2(state: MatchState, e: EnemyState) -> void:
	if e.phase2 or e.hp * SimConst.BP > e.max_hp * e.def.g_threshold_bp:
		return
	e.phase2 = true
	state.emit(SimConst.Ev.ENEMY_PHASE2, {"enemy_id": e.id})


static func _aura(state: MatchState, epos: Array[Vector2i], src: int) -> void:
	var e := state.enemies[src]
	e.regen_acc += e.def.g_hp_per_sec
	var amount := e.regen_acc / HP_PER_SEC_DIV
	e.regen_acc %= HP_PER_SEC_DIV
	if amount <= 0:
		return
	var r := e.def.g_radius
	for i in state.enemies.size():
		var o := state.enemies[i]
		if i == src or o.def.is_boss:
			continue
		if MapModel.dist2(epos[i], epos[src]) <= r * r:
			EnemyOps.heal(o, amount)


## 가장 가까운 지원형이 아닌 배치 유닛 (두 플레이어 모두, 거리 같으면 ID 작은 유닛)을 해킹한다.
static func _hack(state: MatchState, defs: Defs, e: EnemyState, pos: Vector2i) -> void:
	e.hack_cd -= 1
	if e.hack_cd > 0:
		return
	e.hack_cd = e.def.g_interval_ticks
	var best: UnitState = null
	var best_d2 := 0
	for u in state.placed_units_by_id():
		if u.def.attack_type == SimConst.AttackType.SUPPORT:
			continue
		var d2 := MapModel.dist2(defs.map.tile_center(u.tile), pos)
		if best == null or d2 < best_d2:
			best = u
			best_d2 = d2
	if best == null:
		return
	if e.def.g_speed_bp < best.hack_bp or best.hack_ticks <= 0:
		best.hack_bp = e.def.g_speed_bp
	best.hack_ticks = maxi(best.hack_ticks, e.def.g_ticks)
	state.emit(SimConst.Ev.UNIT_HACKED, {"unit_id": best.id, "enemy_id": e.id})


## 분열: 부모의 루프·진행도·웨이브 번호로 자식을 만든다. HP 배율은 부모 웨이브 기준.
## 자식은 state.enemies 끝에 붙는다 (새 ID가 가장 크다).
static func spawn_split_children(state: MatchState, defs: Defs, parent: EnemyState) -> void:
	if parent.def.gimmick_type != SimConst.Gimmick.SPLIT:
		return
	_spawn_children(state, defs, parent)


## 분열·소환 공통: 부모의 루프·진행도·웨이브 번호로 자식 g_count마리
static func _spawn_children(state: MatchState, defs: Defs, parent: EnemyState) -> void:
	var child := defs.enemies[parent.def.g_child_index]
	var hp_bp := defs.waves[parent.wave_number - 1].hp_bp
	for i in parent.def.g_count:
		WaveSystem.spawn_enemy(state, defs, child, parent.loop_id, hp_bp, parent.wave_number, parent.progress)
