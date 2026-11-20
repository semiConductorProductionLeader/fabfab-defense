class_name SkillSystem
extends RefCounted
## 스킬 발동과 효과 (구현사항 07 §2~§4). CombatSystem이 유닛 ID 순서로 부른다.
## 곱셈은 한 단계씩 곱한 뒤 바로 나눈다. 피해는 모두 EnemyOps.damage를 거친다.

const E := SimConst.Effect
const T := SimConst.Trigger


static func _level(state: MatchState, u: UnitState) -> int:
	return state.players[u.owner].grade_levels[u.def.grade]


static func power_bp(state: MatchState, defs: Defs, u: UnitState) -> int:
	return SimConst.BP + _level(state, u) * defs.rules.skill_power_bp_per_level + CombatSystem.meta_bonus(state, u)[2]


static func proc_chance(state: MatchState, defs: Defs, u: UnitState, s: SkillDef) -> int:
	var meta: int = CombatSystem.meta_bonus(state, u)[3]
	return mini(SimConst.BP, s.proc_bp * (SimConst.BP + _level(state, u) * defs.rules.skill_proc_bp_per_level + meta) / SimConst.BP)


static func _roll(state: MatchState, defs: Defs, u: UnitState, s: SkillDef) -> bool:
	return state.combat_rng.next_int(SimConst.BP) < proc_chance(state, defs, u, s)


## 주 공격 뒤: skill 순서로 ON_ATTACK(확률)과 EVERY_N(atk_count % n == 0).
static func on_attack(state: MatchState, defs: Defs, u: UnitState, target: int, epos: Array[Vector2i], base: int) -> void:
	for i in CombatSystem.active_skill_count(state, u):
		var s := u.def.all_skills[i]
		var fire := false
		if s.trigger == T.ON_ATTACK:
			fire = _roll(state, defs, u, s)
		elif s.trigger == T.EVERY_N:
			fire = s.n > 0 and u.atk_count % s.n == 0
		if fire:
			_attack_effect(state, defs, u, s, target, epos, base)


## 주 대상이 이번 공격으로 죽었을 때 한 번.
static func on_kill(state: MatchState, defs: Defs, u: UnitState, target: int, epos: Array[Vector2i], base: int) -> void:
	for i in CombatSystem.active_skill_count(state, u):
		var s := u.def.all_skills[i]
		if s.trigger == T.ON_KILL and _roll(state, defs, u, s):
			_attack_effect(state, defs, u, s, target, epos, base)


## 주기 스킬: 누적 +1, interval 이상이면 0으로 되돌리고 발동.
static func periodic(state: MatchState, defs: Defs, u: UnitState, upos: Vector2i, epos: Array[Vector2i]) -> void:
	var skills := u.def.all_skills
	for i in CombatSystem.active_skill_count(state, u):
		var s := skills[i]
		if s.trigger != T.PERIODIC:
			continue
		u.periodic_acc[i] += 1
		if u.periodic_acc[i] < s.interval_ticks:
			continue
		u.periodic_acc[i] = 0
		var ev := _emit(state, u, s, -1)
		var hits: Array = ev["hit_ids"]
		var enemies := state.enemies
		var burn_total := _scaled(CombatSystem.roll_damage(state, defs, u), s.mult_bp, power_bp(state, defs, u)) if s.effect == E.BURN else 0
		var bb := CombatSystem.boss_bp(state, u)
		match s.effect:
			E.ALLY_BUFF:
				for o in state.placed_units_by_id():
					if o != u and MapModel.dist2(defs.map.tile_center(o.tile), upos) <= s.radius * s.radius:
						_buff(o, s.dmg_bp, s.speed_bp, s.duration_ticks)
						ev["ally_ids"].append(o.id)
			E.SLOW, E.STUN, E.VULN, E.BURN:
				if s.radius <= 0:
					continue
				for j in enemies.size():
					var d2 := MapModel.dist2(epos[j], upos)
					if d2 <= s.radius * s.radius:
						_status(enemies[j], s, MapModel.falloff(burn_total, d2, s.radius, defs.rules.splash_edge_bp), bb)
						hits.append(enemies[j].id)
			E.GLOBAL_DAMAGE:
				var dmg := _scaled(CombatSystem.roll_damage(state, defs, u), s.mult_bp, power_bp(state, defs, u))
				_area_damage(enemies, epos, upos, _area_radius(u, s), dmg, bb, hits, defs.rules.splash_edge_bp)


static func _attack_effect(state: MatchState, defs: Defs, u: UnitState, s: SkillDef, target: int, epos: Array[Vector2i], base: int) -> void:
	var enemies := state.enemies
	var tgt := enemies[target]
	var hits: Array = _emit(state, u, s, tgt.id)["hit_ids"]
	var p := power_bp(state, defs, u)
	var bb := CombatSystem.boss_bp(state, u)
	match s.effect:
		E.BURST_DAMAGE:
			EnemyOps.damage(tgt, _scaled(base, s.mult_bp, p), bb)
			hits.append(tgt.id)
		E.CRIT:
			EnemyOps.damage(tgt, _scaled(base, s.mult_bp - SimConst.BP, p), bb)
			hits.append(tgt.id)
		E.AOE_BURST:
			var dmg := _scaled(base, s.mult_bp, p)
			for j in enemies.size():
				var d2 := MapModel.dist2(epos[j], epos[target])
				if d2 <= s.radius * s.radius:
					EnemyOps.damage(enemies[j], MapModel.falloff(dmg, d2, s.radius, defs.rules.splash_edge_bp), bb)
					hits.append(enemies[j].id)
		E.SELF_HASTE:
			_buff(u, SimConst.BP, s.speed_bp, s.duration_ticks)
		E.LIFESTEAL:
			state.players[u.owner].coins += s.coin
		E.SLOW:
			_status(tgt, s, 0)
			hits.append(tgt.id)
		E.STUN, E.VULN, E.BURN:
			var total := _scaled(base, s.mult_bp, p) if s.effect == E.BURN else 0
			if s.radius <= 0:
				_status(tgt, s, total, bb)
				hits.append(tgt.id)
			else:
				for j in enemies.size():
					var d2 := MapModel.dist2(epos[j], epos[target])
					if d2 <= s.radius * s.radius:
						_status(enemies[j], s, MapModel.falloff(total, d2, s.radius, defs.rules.splash_edge_bp), bb)
						hits.append(enemies[j].id)
		E.GLOBAL_DAMAGE:
			var dmg := _scaled(base, s.mult_bp, p)
			_area_damage(enemies, epos, defs.map.tile_center(u.tile), _area_radius(u, s), dmg, bb, hits, defs.rules.splash_edge_bp)
		E.CHAIN:
			hits.append(tgt.id)
			_chain(enemies, epos, target, base * p / SimConst.BP, s, hits, bb, defs.rules.range_max)
		E.EXECUTE:
			if tgt.hp > 0 and tgt.hp * SimConst.BP <= tgt.max_hp * s.threshold_bp:
				EnemyOps.damage(tgt, tgt.hp)
				hits.append(tgt.id)
		E.CAR:
			# 345 §4-2: 대상 자리에 미니카. 부딪힘은 CarSystem.step이 이 틱 전투 뒤에 (CAR_HIT)
			CarSystem.spawn(state, defs, u, u.def.all_skills.find(s), s, target, _scaled(base, s.mult_bp, p), bb)


## 전체 피해(GLOBAL_DAMAGE)의 반경 (282 §2): 스킬 radius, 0이면 유닛 공격 사거리. 둘 다 상한(rules.range_max) 안
static func _area_radius(u: UnitState, s: SkillDef) -> int:
	return s.radius if s.radius > 0 else u.def.attack_range


## center에서 radius 안의 살아 있는 적 전부에게 dmg (282 §2 — 전에는 판 위 모든 적). 301 §3: 멀수록 줄어듦 (끝 edge_bp)
static func _area_damage(enemies: Array[EnemyState], epos: Array[Vector2i], center: Vector2i, radius: int, dmg: int, bb: int, hits: Array, edge_bp: int = SimConst.BP) -> void:
	for j in enemies.size():
		var d2 := MapModel.dist2(epos[j], center)
		if d2 <= radius * radius:
			EnemyOps.damage(enemies[j], MapModel.falloff(dmg, d2, radius, edge_bp), bb)
			hits.append(enemies[j].id)


## 대상 위치에서 hops번 점프. 점프마다 먼저 decay를 곱한다. 대상 자신은 맞지 않는다.
## 한 번 튀는 거리는 hop_max 안 (282 §2, 전에는 거리 제한 없음). 0 이하면 제한 없음
## bb = 보스 피해 배율 (151 §4)
static func _chain(enemies: Array[EnemyState], epos: Array[Vector2i], target: int, start: int, s: SkillDef, hits: Array, bb: int = SimConst.BP, hop_max: int = 0) -> void:
	var hit := {target: true}
	var cur := target
	var dmg := start
	for h in s.hops:
		dmg = dmg * s.decay_bp / SimConst.BP
		var best := -1
		var best_d2 := 0
		for j in enemies.size():
			if enemies[j].hp <= 0 or hit.has(j):
				continue
			var d2 := MapModel.dist2(epos[j], epos[cur])
			if hop_max > 0 and d2 > hop_max * hop_max:
				continue
			if best < 0 or d2 < best_d2:
				best = j
				best_d2 = d2
		if best < 0:
			return
		EnemyOps.damage(enemies[best], dmg, bb)
		hits.append(enemies[best].id)
		hit[best] = true
		cur = best


static func _scaled(base: int, mult_bp: int, p: int) -> int:
	return base * mult_bp / SimConst.BP * p / SimConst.BP


static func _buff(u: UnitState, dmg_bp: int, spd_bp: int, ticks: int) -> void:
	u.buff_dmg_bp = dmg_bp
	u.buff_spd_bp = spd_bp
	u.buff_ticks = ticks


## 상태 효과 하나 (burn_total은 과열 총량, 141 §3). 과열은 걸 때 보스면 bb(보스 피해 배율, 151 §4)를 곱한다
static func _status(e: EnemyState, s: SkillDef, burn_total: int, bb: int = SimConst.BP) -> void:
	match s.effect:
		E.SLOW:
			EnemyOps.slow(e, s.speed_bp, s.duration_ticks)
		E.STUN:
			EnemyOps.stun(e, s.duration_ticks)
		E.VULN:
			EnemyOps.vuln(e, s.dmg_bp, s.duration_ticks)
		E.BURN:
			EnemyOps.burn(e, burn_total * bb / SimConst.BP if e.def.is_boss else burn_total, s.duration_ticks)


## 연출용 필드 (121 §2): 효과를 처리하며 hit_ids·ally_ids를 채운다. 이벤트는 상태가 아니다 (해시·녹화 밖)
static func _emit(state: MatchState, u: UnitState, s: SkillDef, target_id: int) -> Dictionary:
	var d := {"unit_id": u.id, "skill_id": s.id, "effect": s.effect, "target_id": target_id,
		"hit_ids": [], "ally_ids": [], "radius": s.radius}
	state.emit(SimConst.Ev.SKILL_TRIGGERED, d)
	return d
