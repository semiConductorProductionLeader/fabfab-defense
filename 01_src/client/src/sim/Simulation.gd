class_name Simulation
extends RefCounted
## 결정론 시뮬레이션 진입점 (구현사항 02 §9).

var state: MatchState
var defs: Defs


func init(config: MatchConfig, p_defs: Defs) -> void:
	# 오늘의 도전 수정자 (342 §1): 있으면 규칙 사본에 효과를 넣는다. 없으면 같은 정의 그대로
	defs = DailyRules.apply(p_defs.for_match(config.solo), config.modifiers)
	var r := defs.rules
	state = MatchState.new()
	state.difficulty = config.difficulty
	state.mode_hp_bp = SimConst.BP if config.solo else r.coop_hp_bp  # 285 §2
	state.mode_boss_hp_bp = SimConst.BP if config.solo else r.coop_boss_hp_bp
	state.mode_hp_from_wave = r.coop_hp_from_wave
	state.tutorial = config.tutorial
	state.wave_rng = DetRng.new(config.seed_value, 0)
	state.combat_rng = DetRng.new(config.seed_value, 3)
	var bonus := config.facility_bonus[0]
	var max_speed := config.max_speed[0]
	if not config.solo:
		bonus = (config.facility_bonus[0] + config.facility_bonus[1]) / 2
		max_speed = maxi(config.max_speed[0], config.max_speed[1])
	state.counter_limit = r.counter_base + bonus
	# 유물 (구현사항 151 §4): 혼자 하기는 [0]만. 보스 시간은 협동이면 두 사람 평균
	var relics := [config.relic_levels[0], config.relic_levels[0 if config.solo else 1]]
	var boss_ms := RelicMath.total(defs.relics, relics[0], "boss_time_ms")
	if not config.solo:
		boss_ms = (boss_ms + RelicMath.total(defs.relics, relics[1], "boss_time_ms")) / 2
	state.boss_time_limit_ticks = r.boss_time_limit_ticks + DefsLoader.ms_to_ticks(boss_ms)
	for owner in defs.map.loop_owner:
		var o: int = clampi(owner, 0, SimConst.PLAYER_COUNT - 1)
		state.loop_speed_bp.append(SimConst.BP - RelicMath.total(defs.relics, relics[o], "slow_bp"))
	state.max_speed = max_speed
	state.speed = mini(r.default_speed, max_speed)
	for i in SimConst.PLAYER_COUNT:
		var p := PlayerState.new()
		p.id = i
		# 혼자 하기: 구역이 없는 플레이어는 아무도 조작하지 않는다 (구현사항 75)
		p.controlled_by = (0 if i < defs.map.zone_tiles.size() else -1) if config.solo else i
		p.coins = r.start_coins
		var mode := 1 if config.solo else 0  # 285 §2: [협동, 혼자 하기]
		p.slot_step = r.slot_cost_step[mode]
		p.chip_step = r.chip_draw_cost_step[mode]
		p.kill_bp = r.kill_reward_bp[mode]  # 303 §3
		p.relic_dmg_bp = RelicMath.total(defs.relics, relics[i], "dmg_bp")
		p.relic_boss_bp = RelicMath.total(defs.relics, relics[i], "boss_dmg_bp")
		p.bench.resize(r.bench_size + RelicMath.total(defs.relics, relics[i], "bench"))
		p.unit_meta_levels = config.unit_meta_levels[0 if config.solo else i]
		for u in defs.units:
			var lv := clampi(p.unit_meta_levels.get(u.id, 1), 1, defs.unit_levels.max_level)
			p.meta_bonus.append(defs.unit_levels.bonus(u, lv))
			var n := 0
			for k in range(u.skills.size(), u.all_skills.size()):
				if u.skill_levels[k] <= lv:
					n += 1
			p.unlock_counts.append(n)
		p.slot_rng = DetRng.new(config.seed_value, 1 + i)
		p.chip_rng = DetRng.new(config.seed_value, 4 + i)
		# 튜토리얼 (93 §2): 플레이어 0은 첫 강화 값만큼 칩을 들고 시작
		if state.tutorial and i == 0:
			p.chips = r.grade_upgrade_chip_costs[0][0]
			# 재료 슬롯 3번을 시작 코인으로 돌릴 수 있게 (129 리뷰 I3)
			var need := 0
			for k in SlotSystem.TUTORIAL_SPINS:
				need += r.slot_cost_base + k * p.slot_step / r.slot_cost_step_div
			p.coins = maxi(p.coins, need)
		state.players.append(p)
	# 혼자 하기: 조작하지 않는 플레이어의 시작 코인도 플레이어 0에게 (111 §2)
	for p in state.players:
		if p.controlled_by < 0:
			state.players[0].coins += p.coins
			p.coins = 0


## 한 틱 진행 (구현사항 02 §6). 판이 끝났으면 이벤트만 비우고 아무것도 하지 않는다.
func step_tick(commands: Array) -> void:
	state.events.clear()
	if state.outcome != SimConst.Outcome.NONE:
		return
	CommandApplier.apply_all(state, defs, commands)
	# 튜토리얼: 플레이어 0이 처음 슬롯을 돌리기 전엔 적·웨이브 시간이 멈춘다 (구현사항 97 §2)
	# 338 §1-1: 판에 유닛을 놓기 전에도 멈춘다 (보관함에만 두고 지는 일이 없게). 튜토리얼 판은 기기 안에서만 돈다
	var p0 := state.players[0]
	var hold := state.tutorial and (p0.spin_count == 0 or p0.tiles.is_empty())
	if not hold:
		WaveSystem.spawn_step(state, defs)
	MovementSystem.step(state)
	GimmickSystem.step(state, defs)
	CombatSystem.step(state, defs)
	CarSystem.step(state, defs)  # 345 §4-3
	EconomySystem.cleanup_kills(state, defs)
	if not hold:
		OutcomeSystem.check(state, defs)
	state.tick += 1


func compute_hash() -> int:
	var h := StateHasher.new()
	var s := state
	h.add_ints([s.tick, s.speed, s.max_speed, s.counter_limit, s.difficulty, s.next_entity_id, s.outcome, s.fast_boss_kills])
	h.add_ints([s.wave.number, s.wave.elapsed, s.wave.next, s.wave.schedule.size()])
	h.add_ints([s.boss_time_limit_ticks, s.mode_hp_bp, s.mode_boss_hp_bp, s.mode_hp_from_wave])
	h.add_ints(s.loop_speed_bp)
	h.add_ints(s.wave_rng.state())
	h.add_ints(s.combat_rng.state())
	for p in s.players:
		h.add_ints([p.id, int(p.connected), int(p.abandoned), p.controlled_by, p.coins, p.chips, p.spin_count, p.draw_count])
		h.add_ints(p.grade_levels)
		for b in p.meta_bonus:
			h.add_ints(b)
		h.add_ints(p.unlock_counts)
		h.add_ints([p.relic_dmg_bp, p.relic_boss_bp, p.bench.size(), p.slot_step, p.chip_step, p.kill_bp, p.kill_carry])
		h.add_ints(p.slot_rng.state())
		h.add_ints(p.chip_rng.state())
		h.add_int(p.pending_slot.size())
		for uid in p.pending_slot:
			h.add_int(defs.unit_by_id[uid].index)
		for u in p.bench:
			_hash_unit(h, u)
		var keys := p.tiles.keys()
		keys.sort()
		for k in keys:
			h.add_int(k)
			_hash_unit(h, p.tiles[k])
	h.add_int(s.enemies.size())
	for e in s.enemies:
		h.add_ints([e.id, e.def.index, e.loop_id, e.progress, e.hp, e.max_hp, e.wave_number])
		h.add_ints([e.slow_bp, e.slow_ticks, e.stun_ticks, e.dash_ticks, e.armor_charges, e.regen_acc, int(e.phase2), e.hack_cd])
		h.add_ints([e.vuln_bp, e.vuln_ticks, e.burn_left, e.burn_ticks, e.move_rem, e.boss_rem])
	# 미니카 (345 §4-5): 차가 있을 때만 — 차가 없는 판(CAR 없는 p6 데이터 포함)은 PROTOCOL 6 코드와 해시가 같다.
	# 그래서 서버가 p6 장부 판을 이 코드로 재생해도 같은 판·같은 해시 (345 §6 바뀜)
	if not s.cars.is_empty():
		h.add_int(s.cars.size())
	for c in s.cars:
		h.add_ints([c.id, c.owner, c.unit_id, c.skill_index, c.loop_id, c.progress, c.cx, c.cy, c.reach])
		h.add_ints([c.dmg, c.boss_bp, c.push, c.radius, c.hits_left, c.ticks_left, c.hit.size()])
		h.add_ints(c.hit)
	return h.value


static func _hash_unit(h: StateHasher, u: UnitState) -> void:
	if u == null:
		h.add_int(-1)
		return
	h.add_ints([u.id, u.def.index, u.owner, u.tile, u.cooldown, u.atk_count])
	h.add_ints(u.periodic_acc)
	h.add_ints([u.buff_dmg_bp, u.buff_spd_bp, u.buff_ticks, u.hack_bp, u.hack_ticks, u.dmg_rem])
