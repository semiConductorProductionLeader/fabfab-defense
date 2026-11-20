extends GutTest
## 구현사항 09 §10 인게임 씬 연기(smoke) 테스트. 프레임 대신 step(0.05)를 직접 부른다.

const SCENE := "res://scenes/Match.tscn"

var screen: MatchScreen


func before_each() -> void:
	screen = load(SCENE).instantiate()
	screen.auto_process = false
	screen.start(TestSim.config(11, true), 0)
	add_child_autofree(screen)


func _state() -> MatchState:
	return screen.session.sim.state


func _steps(n: int) -> void:
	for i in n:
		screen.step(0.05)


## 두 구역 조작 = 협동에서 동료 구역을 이어받은 상태 (혼자 하기는 구역 하나, 구현사항 75)
func _takeover() -> void:
	screen.start(TestSim.config(11, false), 0)
	_state().players[1].controlled_by = 0
	screen._on_overlay_event({"type": SimConst.Ev.CONTROL_CHANGED, "player": 1, "controlled_by": 0})
	screen.step(0.0)


func _give(zone: int, def_id: String, bench_idx: int) -> UnitState:
	var u := _state().new_unit(screen.defs.unit_by_id[def_id], zone)
	_state().players[zone].bench[bench_idx] = u
	return u


func test_runs_frames_without_errors() -> void:
	_steps(300)
	assert_gt(_state().tick, 0)
	assert_eq(_state().tick, 600, "2배속 300턴")


## 77 §4-4: 판 위 벨트도 _process로 흐른다 (auto_process와 상관없이)
func test_board_belt_flows_in_process() -> void:
	screen._process(0.5)
	assert_gt(screen.map_view.belt_phase, 0.0)


## 43 §4: 판 아래는 위 벽과 같은 로봇 줄 (전 칩 컨베이어 TextureRect는 없다), 연출은 _process로 흐른다
func test_bottom_robot_row_flows() -> void:
	assert_false("belt" in screen, "칩 컨베이어 없음")
	var x0: float = screen.map_view.bottom_xs()[0]
	screen.advance_decor(1.0)
	assert_ne(screen.map_view.bottom_xs()[0], x0)


## 33 §3: 유닛과 적이 한 무리로 발밑 y 정렬
func test_actors_are_y_sorted_together() -> void:
	assert_true(screen.actors.y_sort_enabled)
	assert_eq(screen.unit_layer.get_parent(), screen.actors)
	assert_eq(screen.enemy_layer.get_parent(), screen.actors)
	assert_true(screen.unit_layer.y_sort_enabled)
	assert_true(screen.enemy_layer.y_sort_enabled)


## 345 §5: 미니카는 유닛·적과 같은 y 정렬 무리 안에 그려지고, 판의 차 수와 그림 수가 맞는다 (부딪힘 이벤트도 지나감)
func test_cars_are_drawn_with_actors() -> void:
	var sim := screen.session.sim
	var d := TestSim.with_skill("electric_car", "electric_car_minicar",
			{"trigger": SimConst.Trigger.EVERY_N, "n": 1, "duration_ticks": 40})
	var tile := TestSim.tile(sim, 2, 6)
	TestSim.put_def(sim, 0, d, tile)
	# 유닛 칸에서 가장 가까운 길 자리에 적 하나 (죽지 않게)
	var center := sim.defs.map.tile_center(tile)
	var best := 0
	var best_d := -1
	for p in range(0, sim.defs.map.loop_length[0], 250):
		var dd := MapModel.dist2(sim.defs.map.enemy_pos(0, p), center)
		if best_d < 0 or dd < best_d:
			best_d = dd
			best = p
	TestSim.add_enemy(sim, "basic", 0, best, 1000000)
	assert_eq(screen.car_layer.get_parent(), screen.actors)
	assert_true(screen.car_layer.y_sort_enabled)
	var seen := 0
	var hits := 0
	for i in 40:
		screen.step(0.05)
		assert_eq(screen.car_layer.count(), _state().cars.size(), "차 그림 = 판의 차")
		seen = maxi(seen, screen.car_layer.count())
		for c in _state().cars:
			hits += c.hit.size()
	assert_gt(seen, 0, "미니카가 나와 그려짐")
	assert_gt(hits, 0, "부딪힘")


## 최종 리뷰 I-1: 공격 이벤트 → 연출이 유닛·적 몸통 기준으로 생긴다 (33 §3, 234: 구슬)
func test_attack_event_spawns_fx_at_body_centers() -> void:
	var sim := screen.session.sim
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 2, 6))
	var e := TestSim.add_enemy(sim, "basic", 0, 500)
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	screen.enemy_layer.sync(screen.session, screen.vt)
	var uv := screen.unit_layer.view_of(u.id)
	var ev := screen.enemy_layer.view_of(e.id)
	assert_not_null(uv)
	assert_not_null(ev)
	screen._on_event({"type": SimConst.Ev.UNIT_ATTACK, "unit_id": u.id, "target_id": e.id})
	# 234: 직선 대신 등급색 구슬 하나 (유닛 몸통 → 적 몸통)
	assert_eq(screen.effect_layer.shot_count(), 1)
	assert_eq(screen.effect_layer.shots.shot_pos(0), uv.body_center())
	assert_eq(screen.effect_layer.shots.shot_to(0), ev.body_center())
	# 236: 유닛 종류 id를 넘겨 그 모양으로 (실리콘 = 결정 조각)
	assert_eq(String(screen.effect_layer.shots.style_of(0).get("sprite", "")), "shard")


## 236 §12: 관통형 공격 → 짧은 탄 + 연쇄로 맞은 적에게 튐. 튄 적은 Sim이 실제로 친 적과 같고(HP가 준 적만),
## 가까이 있어도 맞지 않은 적은 빠진다. 튄 적의 번쩍임은 튐이 닿는 때로 늦춘다
func test_pierce_attack_hops_to_chained_enemies() -> void:
	var sim := screen.session.sim
	var d := TestSim.with_skills("conductor", [])
	var u := TestSim.put_def(sim, 0, d, TestSim.tile(sim, 2, 6))
	u.cooldown = 0
	var es := []
	for p in [500, 1300, 2100, 2900]:
		es.append(TestSim.add_enemy(sim, "basic", 0, p))
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	screen.enemy_layer.sync(screen.session, screen.vt)
	var before := {}
	for e: EnemyState in es:
		before[e.id] = e.hp
	sim.state.events.clear()
	CombatSystem.step(sim.state, sim.defs)
	var atk: Array = sim.state.events.filter(func(x: Dictionary) -> bool: return x["type"] == SimConst.Ev.UNIT_ATTACK)
	assert_eq(atk.size(), 1)
	var hit := []
	for e: EnemyState in es:
		if e.hp < before[e.id] and e.id != atk[0]["target_id"]:
			hit.append(e.id)
	assert_eq(hit.size(), d.pierce_chain - 1, "Sim 연쇄: 첫 대상 + %d" % (d.pierce_chain - 1))
	screen._on_event(atk[0])
	var fx := screen.effect_layer.shot_fx()
	assert_eq(fx.shot_count(), 1)
	assert_eq(String(fx.style_of(0)["motion"]), "travel", "선이 아니라 짧은 탄")
	var chain: Array = fx._shots[0].chain
	var ids := chain.map(func(v: EnemyView) -> int: return v.enemy_id)
	ids.sort()
	hit.sort()
	assert_eq(ids, hit, "튄 적 = Sim이 연쇄로 친 적")
	for k in chain.size():
		assert_almost_eq((chain[k] as EnemyView).react_delay, ShotFx.hop_land_sec(k), 0.001, "튄 적 번쩍임은 튐이 닿을 때")
	# 동기화 뒤에도 늦춘 때가 그대로 (update_from이 HIT_DELAY로 덮지 않음)
	screen.enemy_layer.sync(screen.session, screen.vt)
	assert_gt((chain[0] as EnemyView).react_delay, EnemyView.HIT_DELAY)


## 236 §12: HP가 줄지 않은 적(다른 유닛도 안 침)은 가까워도 튀지 않는다. 없어진(죽은) 적은 튄다
func test_pierce_chain_uses_hp_drop_only() -> void:
	var sim := screen.session.sim
	var u := TestSim.put(sim, 0, "supercomp", TestSim.tile(sim, 2, 6))
	var t := TestSim.add_enemy(sim, "basic", 0, 500)
	var a := TestSim.add_enemy(sim, "basic", 0, 1000)
	var b := TestSim.add_enemy(sim, "basic", 0, 1500)
	var c := TestSim.add_enemy(sim, "basic", 0, 2000)
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	screen.enemy_layer.sync(screen.session, screen.vt)
	var uv := screen.unit_layer.view_of(u.id)
	var tv := screen.enemy_layer.view_of(t.id)
	a.hp -= 5
	sim.state.enemies.erase(c)  # 이번 틱에 죽어 치워짐 (노드는 아직 있음)
	var ids := screen.pierce_chain(uv, tv).map(func(v: EnemyView) -> int: return v.enemy_id)
	assert_true(ids.has(a.id), "HP가 준 적")
	assert_true(ids.has(c.id), "죽은 적")
	assert_false(ids.has(b.id), "HP가 그대로인 적은 빠짐")
	assert_eq(screen.pierce_chain(uv, tv, false).size(), 3, "자리만 보면 셋 (캡처 도구)")
	var single := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 3, 6))
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	assert_eq(screen.pierce_chain(screen.unit_layer.view_of(single.id), tv, false), [], "관통형이 아니면 튀지 않음")


## 33 §4-5: 보관함·버튼 줄 뒤 어두운 받침 (밝은 바닥 위 글자 대비)
func test_bottom_dock_behind_bench() -> void:
	assert_not_null(screen.dock)
	assert_eq(screen.dock.position.y, ViewTransform.MAP_AREA.end.y)
	assert_gt(screen.dock.size.y, 1920.0 - ViewTransform.MAP_AREA.end.y)
	assert_lt(screen.dock.get_index(), screen.bench_bar.get_index())
	assert_gt(screen.dock.get_index(), screen.map_view.get_index())


func test_enemy_nodes_follow_state() -> void:
	for i in 10:
		_steps(30)
		assert_eq(screen.enemy_layer.count(), _state().enemies.size())
	assert_gt(_state().enemies.size(), 0)


func test_drag_bench_to_tile_places_unit() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_drag(screen.bench_bar.slot_center(0), screen.vt.tile_center_px(tile))
	_steps(1)
	assert_true(_state().players[0].tiles.has(tile))
	assert_eq(screen.unit_layer.count(), 1)


func test_drag_tile_to_bench_unplaces() -> void:
	_give(0, "silicon", 0)
	var tile: int = screen.defs.map.zone_tiles[0][2]
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, tile))
	_steps(1)
	screen.debug_drag(screen.vt.tile_center_px(tile), screen.bench_bar.slot_center(3))
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile))
	assert_eq(screen.unit_layer.count(), 0)


func test_flip_for_local_player_zero_in_coop() -> void:
	screen.start(TestSim.config(11, false), 0)
	assert_true(screen.vt.flip)
	var own: int = screen.defs.map.zone_tiles[0][0]
	assert_gt(screen.vt.tile_center_px(own).y, screen.vt.map_rect().get_center().y)


func test_speed_button_submits_set_speed() -> void:
	screen.hud.speed_button.pressed.emit()
	_steps(2)
	assert_eq(_state().speed, 2, "211 §2: 기본 1 → 2")


## 구현사항 75: 혼자 하기는 6×6 한 구역 — 구역 버튼 없음, 보드 8×8, 뒤집지 않음
func test_solo_uses_single_zone_map() -> void:
	screen.step(0.0)
	assert_false(screen.action_bar.zone_button.visible)
	assert_eq(screen.vt.map.rows, 8)
	assert_false(screen.vt.flip)
	assert_eq(screen.map_view.zone_rect(0).size, Vector2(768, 648))
	_steps(40)
	for e in _state().enemies:
		assert_eq(e.loop_id, 0)


func test_zone_toggle_switches_bench() -> void:
	_takeover()
	assert_true(screen.action_bar.zone_button.visible, "이어받으면 두 구역")
	assert_eq(screen.active_zone, 0)
	screen.action_bar.zone_button.pressed.emit()
	assert_eq(screen.active_zone, 1)
	_give(1, "copper", 4)
	screen.step(0.0)
	assert_not_null(screen.bench_bar.icon_texture(4))
	assert_null(screen.bench_bar.icon_texture(0))


# ── 탭으로 배치 (구현사항 21) ────────────────────────────────

func test_tap_bench_then_tile_places() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_tap(screen.bench_bar.slot_center(0))
	assert_eq(screen.selected, {"kind": "bench", "index": 0})
	assert_eq(screen.bench_bar.selected_index, 0, "보관함 선택 표시")
	assert_eq(screen.map_view.drop_zone, 0, "옮길 수 있는 구역 강조")
	assert_true(screen.info_bar.visible, "첫 탭에 상단 정보 띠 (153 §1)")
	assert_eq(screen.info_bar.unit, _state().players[0].bench[0])
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.selected["kind"], "none")
	assert_false(screen.info_bar.visible, "옮긴 뒤 선택이 풀리면 띠도 닫힘")
	assert_eq(screen.bench_bar.selected_index, -1)
	assert_eq(screen.map_view.drop_zone, -1)
	_steps(1)
	assert_true(_state().players[0].tiles.has(tile))


func test_tap_tile_then_bench_unplaces() -> void:
	_give(0, "silicon", 0)
	var tile: int = screen.defs.map.zone_tiles[0][2]
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, tile))
	_steps(1)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.map_view.selected_tile, tile, "칸 선택 표시")
	screen.debug_tap(screen.bench_bar.slot_center(4))
	assert_eq(screen.map_view.selected_tile, -1)
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile))
	assert_not_null(_state().players[0].bench[0])


func test_selection_cleared_on_zone_switch() -> void:
	_takeover()
	_give(0, "silicon", 0)
	_give(1, "copper", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	screen.action_bar.zone_button.pressed.emit()
	assert_eq(screen.selected["kind"], "none")
	assert_eq(screen.bench_bar.selected_index, -1)


func test_selection_cleared_when_unit_leaves() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	screen.session.submit(Cmd.make(Cmd.SELL, 0, 0, Cmd.bench_location(0)))
	_steps(1)
	assert_eq(screen.selected["kind"], "none")
	assert_eq(screen.bench_bar.selected_index, -1)


func test_drag_clears_selection() -> void:
	_give(0, "silicon", 0)
	_give(0, "copper", 1)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	var tile: int = screen.defs.map.zone_tiles[0][1]
	screen.debug_drag(screen.bench_bar.slot_center(1), screen.vt.tile_center_px(tile))
	assert_eq(screen.selected["kind"], "none")
	_steps(1)
	assert_eq(_state().players[0].tiles.get(tile).def.id, "copper", "드래그 명령만")
	assert_not_null(_state().players[0].bench[0])


## 리뷰 C1: 동료 복귀로 활성 구역이 자동으로 바뀌면 다른 구역 보관함 선택을 푼다 (같은 칸 번호로 PLACE 금지)
func test_selection_cleared_when_control_returns() -> void:
	_takeover()
	_give(0, "silicon", 0)
	_give(1, "copper", 0)
	screen.action_bar.zone_button.pressed.emit()
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	assert_eq(screen.selected["kind"], "bench")
	_state().players[1].controlled_by = 1
	screen._on_overlay_event({"type": SimConst.Ev.CONTROL_CHANGED, "player": 1, "controlled_by": 1})
	screen.step(0.0)
	assert_eq(screen.active_zone, 0)
	assert_eq(screen.selected["kind"], "none")
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_tap(screen.vt.tile_center_px(tile))
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile), "고르지 않은 유닛이 배치되면 안 된다")


## 리뷰 I1: 빈 곳에서 시작한 밀기는 선택과 강조를 함께 유지한다
func test_swipe_from_empty_keeps_highlight() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	var a: int = screen.defs.map.zone_tiles[0][0]
	var b: int = screen.defs.map.zone_tiles[0][5]
	screen.debug_drag(screen.vt.tile_center_px(a), screen.vt.tile_center_px(b))
	assert_eq(screen.selected["kind"], "bench")
	assert_eq(screen.map_view.drop_zone, 0)


## 리뷰 I2: 고른 칸의 유닛이 다른 유닛으로 바뀌면(교환 적용) 선택을 푼다
func test_selection_cleared_when_unit_swapped() -> void:
	_give(0, "silicon", 0)
	_give(0, "copper", 1)
	var a: int = screen.defs.map.zone_tiles[0][0]
	var b: int = screen.defs.map.zone_tiles[0][1]
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, a))
	screen.session.submit(Cmd.make(Cmd.PLACE, 0, 0, 1, b))
	_steps(1)
	screen.debug_tap(screen.vt.tile_center_px(b))
	assert_eq(screen.selected, {"kind": "tile", "tile": b})
	screen.session.submit(Cmd.make(Cmd.MOVE, 0, 0, a, b))
	_steps(1)
	assert_eq(_state().players[0].tiles[b].def.id, "silicon")
	assert_eq(screen.selected["kind"], "none")


## 45 §4: 받침 윗변 줄무늬, 203 §5: 받침 아래 웨이브 진행 줄 (전 램프 줄 자리)
func test_control_panel_decor() -> void:
	assert_not_null(screen.dock_stripe)
	assert_eq(screen.dock_stripe.position, Vector2(0, 1345))
	assert_eq(screen.dock_stripe.size * screen.dock_stripe.scale, Vector2(1080, 18))
	assert_eq(screen.dock_stripe.get_index(), screen.dock.get_index() + 1, "받침 바로 위")
	var l := screen.wave_track
	assert_not_null(l)
	assert_eq(l.position, Vector2(30, 1852))
	assert_eq(l.size, Vector2(1020, 56))
	assert_gte(l.position.y, screen.action_bar.position.y + 272.0, "버튼 줄 아래")
	assert_gt(l.get_index(), screen.dock.get_index())
	assert_lt(l.get_index(), screen.overlay_root.get_index(), "오버레이 아래")
	var t0 := l.time
	screen.advance_decor(0.5)
	assert_almost_eq(l.time - t0, 0.5, 0.001)


## 203 §5: 진행 줄이 지금 웨이브·보스 웨이브를 따른다
func test_wave_track_follows_wave() -> void:
	_steps(1)
	var st := _state()
	assert_eq(screen.wave_track.node_count(), screen.defs.rules.wave_count)
	assert_eq(screen.wave_track.boss_icons.size(), screen.defs.rules.boss_waves.size())
	assert_eq(screen.wave_track.current, maxi(1, st.wave.number))
	WaveSystem.start_wave(st, screen.defs, 7)
	_steps(1)
	assert_eq(screen.wave_track.current, st.wave.number)


## 8r (121 §3): 스킬 이벤트 → 연쇄 번개가 유닛 몸통에서 적 몸통으로, 이름 글자는 효과 종류 색
func test_skill_event_spawns_effect_fx() -> void:
	# 242: 표에 있는 스킬은 SkillFxView가 그린다 — 이름 글자·옛 시트 없음
	var sim := screen.session.sim
	var u := TestSim.put(sim, 0, "drone", TestSim.tile(sim, 2, 6))
	var e := TestSim.add_enemy(sim, "basic", 0, 500)
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	screen.enemy_layer.sync(screen.session, screen.vt)
	screen._on_event({"type": SimConst.Ev.SKILL_TRIGGERED, "unit_id": u.id, "skill_id": "drone_chain_missile",
		"effect": SimConst.Effect.CHAIN, "target_id": e.id, "hit_ids": [e.id], "ally_ids": [], "radius": 0})
	var sv := screen.effect_layer.skill_view()
	assert_gt(sv.item_count(), 0)
	for c in screen.effect_layer.get_children():
		assert_false(c is Label, "스킬 이름 글자 없음")
		assert_false(c.has_meta("zigzag"), "옛 연출 아님")


func test_skill_ground_sits_below_actors() -> void:
	var g := screen.effect_layer.skill_view().ground
	assert_eq(g.get_parent(), screen)
	assert_lt(g.get_index(), screen.actors.get_index(), "지대·범위 고리는 유닛 아래")


func test_support_periodic_skill_plays_attack() -> void:
	var sim := screen.session.sim
	var u := TestSim.put(sim, 0, "substrate", TestSim.tile(sim, 2, 6))
	var al := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 2, 7))
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	var uv := screen.unit_layer.view_of(u.id)
	screen._on_event({"type": SimConst.Ev.SKILL_TRIGGERED, "unit_id": u.id, "skill_id": "substrate_assist",
		"effect": SimConst.Effect.ALLY_BUFF, "target_id": -1, "hit_ids": [], "ally_ids": [al.id], "radius": 2000})
	if uv._anim != null:
		assert_true(uv._anim.is_playing(), "대상 없는 주기 스킬 = 공격 몸짓 (242 §6)")
	else:
		pending("substrate 공격 애니 없음")


func test_removed_unit_ends_its_aura() -> void:
	var sim := screen.session.sim
	var u := TestSim.put(sim, 0, "psu", TestSim.tile(sim, 2, 6))
	var al := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 2, 7))
	al.buff_ticks = 999
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	screen._on_event({"type": SimConst.Ev.SKILL_TRIGGERED, "unit_id": u.id, "skill_id": "psu_voltage_boost",
		"effect": SimConst.Effect.ALLY_BUFF, "target_id": -1, "hit_ids": [], "ally_ids": [al.id], "radius": 3000})
	var sv := screen.effect_layer.skill_view()
	assert_true(sv.has_aura(al.id))
	_state().players[0].tiles.erase(al.tile)  # 판 것과 같다: 칸에서 빠짐
	screen.unit_layer.sync(_state(), screen.vt, screen.vd)
	sv.advance(0.05)
	assert_false(sv.has_aura(al.id), "유닛이 없어지면 기운도 끝")

# ── 사거리 표시 (구현사항 123) ────────────────────────────────

func _placed(zone: int, def_id: String, tile: int) -> UnitState:
	var u := _state().new_unit(screen.defs.unit_by_id[def_id], zone)
	u.tile = tile
	_state().players[zone].tiles[tile] = u
	screen.step(0.0)
	return u


func test_tap_placed_unit_shows_range() -> void:
	var tile: int = screen.defs.map.zone_tiles[0][2]
	var u := _placed(0, "silicon", tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.map_view.range_tile, tile)
	var r := u.def.attack_range
	assert_eq(screen.map_view.range_radius_px(), Vector2(r * 128 / 1000.0, r * 108 / 1000.0))
	screen.debug_tap(Vector2(5, 5))
	assert_eq(screen.map_view.range_tile, -1, "빈 곳을 누르면 지움")


func test_bench_unit_has_no_range() -> void:
	_give(0, "silicon", 0)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(0))
	assert_eq(screen.map_view.range_tile, -1)


## 153 §1: 고른 유닛을 한 번 더 누르면 풀린다 (정보 패널 없음)
func test_second_tap_on_own_unit_deselects() -> void:
	var tile: int = screen.defs.map.zone_tiles[0][2]
	var u := _placed(0, "silicon", tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_true(screen.info_bar.visible)
	assert_eq(screen.info_bar.unit, u)
	assert_eq(screen.map_view.range_tile, tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.selected["kind"], "none")
	assert_false(screen.info_bar.visible)
	assert_eq(screen.map_view.range_tile, -1)


## 153 §3: 띠는 판 위쪽만 덮는다 — 띠가 보여도 배치 칸 탭은 판으로 간다
func test_tile_taps_pass_while_bar_shown() -> void:
	var a: int = screen.defs.map.zone_tiles[0][0]
	var b: int = screen.defs.map.zone_tiles[0][1]
	var u := _placed(0, "silicon", a)
	screen.debug_tap(screen.vt.tile_center_px(a))
	assert_false(UnitInfoBar.RECT.has_point(screen.vt.tile_center_px(b)))
	screen.debug_tap(screen.vt.tile_center_px(b))
	_steps(1)
	assert_eq(u.tile, b, "옮겨짐")
	assert_false(screen.info_bar.visible)


## 153 §3: 띠가 보이는 동안 판 값이 바뀌면 다시 채운다
func test_bar_refreshes_with_state() -> void:
	var tile: int = screen.defs.map.zone_tiles[0][2]
	var u := _placed(0, "silicon", tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	u.buff_dmg_bp = SimConst.BP * 3
	screen.step(0.0)
	assert_eq(screen.info_bar.stat_labels[0].text, str(CombatSystem.unit_damage(_state(), screen.defs, u)))


func test_partner_unit_first_tap_peeks_range() -> void:
	screen.start(TestSim.config(11, false), 0)
	var tile: int = screen.defs.map.zone_tiles[1][0]
	_placed(1, "psu", tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.map_view.range_tile, tile)
	assert_true(screen.info_bar.visible, "첫 탭 = 사거리 + 상단 띠 (153 §1)")
	assert_false(screen.info_bar.sell_button.visible, "동료 유닛은 못 판다")
	assert_true(screen.info_bar.partner_label.visible)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_false(screen.info_bar.visible, "한 번 더 = 닫기")
	assert_eq(screen.map_view.range_tile, -1)


func test_partner_peek_cleared_by_other_tap() -> void:
	screen.start(TestSim.config(11, false), 0)
	var tile: int = screen.defs.map.zone_tiles[1][0]
	_placed(1, "psu", tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	screen.debug_tap(Vector2(5, 5))
	assert_eq(screen.map_view.range_tile, -1)
	assert_false(screen.info_bar.visible)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_true(screen.info_bar.visible, "엿보기가 풀린 뒤라 다시 첫 탭 = 보임")


func test_back_clears_peek_first() -> void:
	screen.start(TestSim.config(11, false), 0)
	var tile: int = screen.defs.map.zone_tiles[1][0]
	_placed(1, "psu", tile)
	screen.debug_tap(screen.vt.tile_center_px(tile))
	screen.back()
	assert_eq(screen.map_view.range_tile, -1)
	assert_false(screen.info_bar.visible)
	assert_false(screen.menu.visible, "메뉴는 다음 뒤로 가기에서")


## 151 §5, 226: 웨이퍼 이송 로봇 → 보관함 칸 수 = 두 플레이어 중 큰 값 (5레벨 = 10칸)
func test_bench_bar_follows_relic_bench() -> void:
	var c := TestSim.config(11, true)
	c.relic_levels = [{"wafer_cassette": 5}, {}]
	screen.start(c, 0)
	screen.step(0.0)
	assert_eq(_state().players[0].bench.size(), 10)
	assert_eq(screen.bench_bar.slot_count(), 10)
	assert_true(screen.bench_bar.slot_visible(9))
	screen.start(TestSim.config(11, true), 0)
	assert_eq(screen.bench_bar.slot_count(), 5)


## 226 §3: 10칸 보관함은 칸 크기 그대로 가로 스크롤. 가로로 밀면 스크롤(유닛 안 끌림), 세로로 끌면 배치
func test_bench_scrolls_sideways_with_ten_slots() -> void:
	var c := TestSim.config(11, true)
	c.relic_levels = [{"wafer_cassette": 5}, {}]
	screen.start(c, 0)
	_give(0, "silicon", 0)
	screen.step(0.0)
	var b := screen.bench_bar
	assert_eq(b.slot_rect(0).size, Vector2(170, 170), "칸 크기 그대로")
	assert_true(b.can_scroll())
	assert_eq(b.slot_at(b.slot_center(9)), -1, "막대 밖 칸은 못 누름")
	var y := b.slot_center(0).y
	screen.debug_drag(b.slot_center(0), b.slot_center(0) + Vector2(-600, 10))
	_steps(1)
	assert_almost_eq(b.scroll_x, 600.0, 0.5, "밀린 만큼 스크롤")
	assert_false(screen._ghost.visible)
	assert_eq(_state().players[0].bench[0].def.id, "silicon", "스크롤은 유닛을 옮기지 않는다")
	assert_eq(b.selected_index, -1, "스크롤은 탭이 아니다")
	screen.debug_drag(Vector2(500, y), Vector2(-2000, y))
	assert_eq(b.scroll_x, b.max_scroll(), "끝에서 멈춤")
	assert_eq(b.slot_at(b.slot_center(9)), 9, "끝 칸이 보이고 눌림")
	b.scroll_to(0.0)
	var tile: int = screen.defs.map.zone_tiles[0][0]
	screen.debug_drag(b.slot_center(0), screen.vt.tile_center_px(tile))
	_steps(1)
	assert_true(_state().players[0].tiles.has(tile), "세로로 끌면 배치")


## 254 §2: 처치 → 적 노드가 동기화 뒤에도 남아(죽는 중) 핑 때 지워진다. 옛 폭발 시트는 없다
func test_kill_keeps_node_until_pop() -> void:
	var sim := screen.session.sim
	var e := TestSim.add_enemy(sim, "basic", 0, 500)
	screen.enemy_layer.sync(screen.session, screen.vt)
	var v := screen.enemy_layer.view_of(e.id)
	assert_not_null(v)
	sim.state.enemies.erase(e)
	screen._on_event({"type": SimConst.Ev.ENEMY_KILLED, "enemy_id": e.id, "def_id": "basic", "loop": 0, "reward": 1})
	screen.enemy_layer.sync(screen.session, screen.vt)
	assert_true(is_instance_valid(v) and not v.is_queued_for_deletion(), "핑 전에는 남는다")
	assert_true(v.dying)
	assert_null(screen.enemy_layer.view_of(e.id), "죽은 적은 다시 겨누지 않는다")
	assert_eq(screen.effect_layer.fx_count(), 0, "옛 폭발 시트 없음")
	var d := screen.effect_layer.death_fx()
	for i in 20:
		d.advance(1.0 / 60.0)
	assert_true(v.is_queued_for_deletion())
	assert_gt(d.part_count(), 0)


## 254 §4: 분열 부모가 죽으면 자식이 핑 할 때까지 숨는다
func test_split_children_wait_for_pop() -> void:
	var sim := screen.session.sim
	var e := TestSim.add_enemy(sim, "carrier", 0, 500)
	screen.enemy_layer.sync(screen.session, screen.vt)
	e.hp = 0
	sim.state.events.clear()
	EconomySystem.cleanup_kills(sim.state, sim.defs)
	for ev in sim.state.events:
		screen._on_event(ev)
	screen.enemy_layer.sync(screen.session, screen.vt)
	var kids := []
	for c in sim.state.enemies:
		if c.def.id == "fast":
			kids.append(screen.enemy_layer.view_of(c.id))
	assert_eq(kids.size(), 2)
	for k: EnemyView in kids:
		assert_false(k.visible, "부모 핑 전에는 숨음")
	for k: EnemyView in kids:
		k.advance(EnemyView.HIT_DELAY + DeathFx.PUFF_SEC + 0.01)
		assert_true(k.visible)


## 254 §5: 흔들 노드는 판 Node2D만
func test_shake_targets_board_only() -> void:
	var s := screen.effect_layer.death_fx().shake
	assert_eq(s._nodes.size(), 4)
	for n in s._nodes:
		assert_true(n is Node2D)
