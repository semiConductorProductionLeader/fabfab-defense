class_name CombatSystem
extends RefCounted
## 틱 처리 5단계: 유닛 ID 순으로 쿨다운 → 대상 선정 → 피해.
## 대상 = 사거리 안에서 가장 가까운 살아 있는 적, 거리가 같으면 ID가 작은 적.
## 루프 소속과 무관하게 공격한다. 지원형은 공격하지 않는다.
## 버프·해킹 타이머를 먼저 줄인다 (구현사항 07 §4).


static func step(state: MatchState, defs: Defs) -> void:
	var map := defs.map
	var enemies := state.enemies
	var epos: Array[Vector2i] = []
	for e in enemies:
		epos.append(map.enemy_pos(e.loop_id, e.progress))
	var units := state.placed_units_by_id()
	for u in units:
		_tick_timers(u)
	for u in units:
		var d := u.def
		if d.attack_type == SimConst.AttackType.SUPPORT:
			continue
		if u.cooldown > 0:
			u.cooldown -= 1
			if u.cooldown > 0:
				continue
		var upos := map.tile_center(u.tile)
		var ti := nearest(enemies, epos, upos, d.attack_range, {})
		if ti < 0:
			continue
		var dmg := unit_damage(state, defs, u)
		match d.attack_type:
			SimConst.AttackType.SINGLE:
				EnemyOps.damage(enemies[ti], dmg)
			SimConst.AttackType.PIERCE:
				_pierce(enemies, epos, ti, d, dmg)
			SimConst.AttackType.AOE:
				_aoe(enemies, epos, ti, upos, d, dmg)
		u.cooldown = attack_interval(u)
		state.emit(SimConst.Ev.UNIT_ATTACK, {"unit_id": u.id, "target_id": enemies[ti].id})


## 유닛 공격력 = 기본 × 등급 강화 × 버프 (구현사항 07 §2).
static func unit_damage(state: MatchState, defs: Defs, u: UnitState) -> int:
	var lvl: int = state.players[u.owner].grade_levels[u.def.grade]
	return u.def.damage * (SimConst.BP + lvl * defs.rules.grade_upgrade_bp) / SimConst.BP * u.buff_dmg_bp / SimConst.BP


## 공격 간격(틱) = 기본 ÷ 버프 속도 ÷ 해킹 배율, 최소 1.
static func attack_interval(u: UnitState) -> int:
	return maxi(1, u.def.attack_interval_ticks * SimConst.BP * SimConst.BP / (u.buff_spd_bp * u.hack_bp))


static func _tick_timers(u: UnitState) -> void:
	if u.buff_ticks > 0:
		u.buff_ticks -= 1
		if u.buff_ticks == 0:
			u.buff_dmg_bp = SimConst.BP
			u.buff_spd_bp = SimConst.BP
	if u.hack_ticks > 0:
		u.hack_ticks -= 1
		if u.hack_ticks == 0:
			u.hack_bp = SimConst.BP


## 살아 있고(hp > 0) exclude에 없는 적 중 from에서 range 안의 가장 가까운 적의 인덱스. 없으면 -1.
static func nearest(enemies: Array[EnemyState], epos: Array[Vector2i], from: Vector2i, attack_range: int, exclude: Dictionary) -> int:
	var best := -1
	var best_d2 := attack_range * attack_range + 1
	for i in enemies.size():
		if enemies[i].hp <= 0 or exclude.has(i):
			continue
		var d2 := MapModel.dist2(epos[i], from)
		if d2 < best_d2:
			best = i
			best_d2 = d2
	return best


## 관통: 맞은 적 위치에서 사거리 안의 다음 적으로 이어진다. 단계마다 피해 × decay.
static func _pierce(enemies: Array[EnemyState], epos: Array[Vector2i], first: int, d: UnitDef, dmg: int) -> void:
	var hit := {}
	var cur := first
	var hop := dmg
	for i in d.pierce_chain:
		EnemyOps.damage(enemies[cur], maxi(1, hop))
		hit[cur] = true
		var nxt := nearest(enemies, epos, epos[cur], d.attack_range, hit)
		if nxt < 0:
			break
		cur = nxt
		hop = hop * d.pierce_decay_bp / SimConst.BP


## 범위: splash_radius가 있으면 대상 중심, 없으면 자기 중심 사거리 전체.
static func _aoe(enemies: Array[EnemyState], epos: Array[Vector2i], target: int, upos: Vector2i, d: UnitDef, dmg: int) -> void:
	var center := upos
	var radius := d.attack_range
	if d.splash_radius > 0:
		center = epos[target]
		radius = d.splash_radius
	for i in enemies.size():
		if enemies[i].hp > 0 and MapModel.dist2(epos[i], center) <= radius * radius:
			EnemyOps.damage(enemies[i], dmg)
