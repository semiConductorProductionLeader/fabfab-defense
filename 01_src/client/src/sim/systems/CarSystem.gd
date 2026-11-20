class_name CarSystem
extends RefCounted
## 미니카 (구현사항 345 §4). SkillSystem이 CAR 스킬로 차를 만들고, 틱마다 전투 뒤에 이 단계가 차를 움직인다.
## 차는 적과 반대로(진행이 줄어드는 쪽) 달리며 둘레의 살아 있는 적과 부딪혀 피해를 주고 그 적의 루프를 따라 뒤로 민다.
## 보스는 피해만 받고 밀리지 않는다. 밀린 진행은 0 아래로 내려가지 않는다 (§4-4). 정수만, 차·적 배열 차례대로.


## 대상(적 배열 번호 target) 자리에 차 하나를 만든다 (SkillSystem._attack_effect, 대상 있는 발동만)
static func spawn(state: MatchState, defs: Defs, u: UnitState, skill_index: int, s: SkillDef, target: int, dmg: int, boss_bp: int) -> CarState:
	var tgt := state.enemies[target]
	var c := CarState.new()
	c.id = state.next_entity_id
	state.next_entity_id += 1
	c.owner = u.owner
	c.unit_id = u.id
	c.skill_index = skill_index
	c.loop_id = tgt.loop_id
	c.progress = tgt.progress
	var center := defs.map.tile_center(u.tile)
	c.cx = center.x
	c.cy = center.y
	c.reach = u.def.attack_range
	c.dmg = dmg
	c.boss_bp = boss_bp
	c.push = s.push
	c.radius = s.radius
	c.hits_left = maxi(1, s.hops)
	c.ticks_left = s.duration_ticks
	state.cars.append(c)
	return c


## 한 틱 (Simulation.step_tick: CombatSystem 뒤, cleanup_kills 앞)
static func step(state: MatchState, defs: Defs) -> void:
	if state.cars.is_empty():
		return
	var map := defs.map
	var speed := defs.rules.car_speed_per_tick
	var keep: Array[CarState] = []
	for c in state.cars:
		var pos := map.enemy_pos(c.loop_id, c.progress)
		if c.ticks_left <= 0 or MapModel.dist2(pos, Vector2i(c.cx, c.cy)) > c.reach * c.reach:
			continue
		_bump(state, map, c, pos)
		if c.hits_left <= 0:
			continue
		c.progress -= speed
		c.ticks_left -= 1
		keep.append(c)
	state.cars = keep


## 차 자리 pos에서 반경 안의 적과 부딪힌다 — 루프는 가리지 않는다 (8자 맵 가운데 같이 쓰는 길, 345 §4-3).
## 적 id 차례, 차마다 한 적 한 번, hits_left까지
static func _bump(state: MatchState, map: MapModel, c: CarState, pos: Vector2i) -> void:
	var r2 := c.radius * c.radius
	for e in state.enemies:
		if c.hits_left <= 0:
			return
		if e.hp <= 0 or c.hit.has(e.id):
			continue
		if MapModel.dist2(map.enemy_pos(e.loop_id, e.progress), pos) > r2:
			continue
		EnemyOps.damage(e, c.dmg, c.boss_bp)
		var pushed := not e.def.is_boss and c.push > 0
		if pushed:
			e.progress = maxi(0, e.progress - c.push)
		c.hit.append(e.id)
		c.hits_left -= 1
		state.emit(SimConst.Ev.CAR_HIT, {"car_id": c.id, "enemy_id": e.id, "pushed": pushed})
