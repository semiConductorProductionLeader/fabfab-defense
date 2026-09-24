class_name CombatSystem
extends RefCounted
## 틱 처리 5단계: 유닛 ID 순으로 쿨다운 → 대상 선정 → 피해.
## 대상 = 사거리 안에서 가장 가까운 살아 있는 적, 거리가 같으면 ID가 작은 적.
## 루프 소속과 무관하게 공격한다. 지원형과 스킬은 다음 계획(스킬·기믹)에서 추가한다.


static func step(state: MatchState, defs: Defs) -> void:
	var map := defs.map
	var enemies := state.enemies
	var epos: Array[Vector2i] = []
	for e in enemies:
		epos.append(map.enemy_pos(e.loop_id, e.progress))
	for u in state.placed_units_by_id():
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
		var owner := state.players[u.owner]
		var dmg := d.damage * (SimConst.BP + owner.grade_levels[d.grade] * defs.rules.grade_upgrade_bp) / SimConst.BP
		match d.attack_type:
			SimConst.AttackType.SINGLE:
				EnemyOps.damage(enemies[ti], dmg)
			SimConst.AttackType.PIERCE:
				_pierce(enemies, epos, ti, d, dmg)
			SimConst.AttackType.AOE:
				_aoe(enemies, epos, ti, upos, d, dmg)
		u.cooldown = d.attack_interval_ticks
		state.emit(SimConst.Ev.UNIT_ATTACK, {"unit_id": u.id, "target_id": enemies[ti].id})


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
