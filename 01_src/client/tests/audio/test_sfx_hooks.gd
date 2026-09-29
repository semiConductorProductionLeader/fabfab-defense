extends GutTest
## 구현사항 256 §5: 소리를 부르는 자리 — 젤리 버튼 한 곳, 창 열림, 상자, 판 이벤트·맞음·핑

var _t := 1000.0


func before_each() -> void:
	Sfx.enabled = true
	Sfx.record = true
	var inst := Sfx.instance()
	inst.reset()
	# 부를 때마다 10초씩: 간격·동시 수에 막히지 않고 자리만 본다
	inst.now_fn = func() -> float:
		_t += 10.0
		return _t


func after_each() -> void:
	Sfx.record = false
	Sfx.instance().reset()
	Sfx.instance().now_fn = func() -> float: return Time.get_ticks_msec() / 1000.0


func _heard(id: StringName) -> int:
	return Sfx.recorded.count(id)


func _release(pos: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = pos
	return e


# ---- 버튼·창 ----

func test_jelly_button_tap_tab_none() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var b := UiKit.button(root, Vector2.ZERO, Vector2(200, 100), "OK") as UiButton
	# 256 바뀜 2: 닿자마자(button_down) 난다
	b.button_down.emit()
	assert_eq(_heard(&"ui_tap"), 1, "보통 버튼")
	b.toggle_mode = true
	b.button_down.emit()
	assert_eq(_heard(&"ui_tab"), 1, "토글(탭)")
	b.sfx = Sfx.NONE
	b.button_down.emit()
	assert_eq(Sfx.recorded.size(), 2, "소리 없음")
	b.sfx = &"reward_get"
	b.button_down.emit()
	assert_eq(_heard(&"reward_get"), 1, "버튼마다 바꿈")


func test_tap_sound_on_touch_down_not_on_release() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var b := UiKit.button(root, Vector2.ZERO, Vector2(200, 100), "OK") as UiButton
	b.button_down.emit()
	b.pressed.emit()
	assert_eq(_heard(&"ui_tap"), 1, "닿을 때 한 번, 뗄 때(확정)는 또 나지 않는다")


func test_button_in_scroll_list_sounds_on_release() -> void:
	# 목록을 끌려고 닿은 것일 수 있어 확정에서만
	var s := TouchScroll.new()
	add_child_autofree(s)
	var content := Control.new()
	s.add_child(content)
	var b := UiKit.button(content, Vector2.ZERO, Vector2(200, 100), "OK") as UiButton
	b.button_down.emit()
	assert_eq(_heard(&"ui_tap"), 0, "닿기만 하면 없음")
	b.pressed.emit()
	assert_eq(_heard(&"ui_tap"), 1)


func test_disabled_button_release_inside_plays_error() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var b := UiKit.button(root, Vector2.ZERO, Vector2(200, 100), "OK") as UiButton
	b.disabled = true
	b._gui_input(_release(Vector2(100, 50)))
	assert_eq(_heard(&"ui_error"), 1)
	b._gui_input(_release(Vector2(500, 50)))
	assert_eq(_heard(&"ui_error"), 1, "바깥에서 뗌은 없음")
	b.disabled = false
	b._gui_input(_release(Vector2(100, 50)))
	assert_eq(_heard(&"ui_error"), 1, "켜진 버튼은 오류 소리 없음")


func test_real_click_still_presses_and_taps() -> void:
	# 헤드리스 루트 창은 64×64라 입력이 버튼에 닿지 않는다 → 크기를 키운다 (test_ui_button과 같게)
	var old := get_tree().root.size
	get_tree().root.size = Vector2i(1080, 1920)
	var root := Control.new()
	root.size = Vector2(1080, 1920)
	add_child_autofree(root)
	var b := UiKit.button(root, Vector2(100, 100), Vector2(200, 100), "OK")
	watch_signals(b)
	for down in [true, false]:
		var e := _release(Vector2(200, 150))
		e.pressed = down
		e.global_position = e.position
		get_tree().root.push_input(e)
	await wait_process_frames(2)
	get_tree().root.size = old
	assert_signal_emit_count(b, "pressed", 1, "_gui_input을 둬도 누름은 그대로")
	assert_eq(_heard(&"ui_tap"), 1)


func test_overlay_open_once() -> void:
	var root := Control.new()
	add_child_autofree(root)
	var o := ConfirmOverlay.new()
	root.add_child(o)
	o.open()
	assert_eq(_heard(&"ui_open"), 1)
	o.open()
	assert_eq(_heard(&"ui_open"), 1, "열린 창을 다시 열면 없음")
	o.close()
	o.open()
	assert_eq(_heard(&"ui_open"), 2)
	var r := ResultOverlay.new()
	root.add_child(r)
	r.open()
	assert_eq(_heard(&"ui_open"), 2, "결과 창은 자기 소리")


func test_box_open_sounds_follow_time() -> void:
	var ctx := MetaContext.new()
	ctx.setup(LocalMetaStore.new("user://test_sfx_hooks.json"), func() -> int: return 1788224400, RandomNumberGenerator.new())
	var root := Control.new()
	root.size = Vector2(1080, 1920)
	add_child_autofree(root)
	var o := BoxResultOverlay.new()
	o.setup(ctx)
	root.add_child(o)
	o.set_process(false)
	o.show_items([{"kind": "gold", "amount": 300}, {"kind": "cores", "amount": 1}], "BOX_RESULT", "normal")
	assert_eq(_heard(&"ui_open"), 0, "상자 창은 창 소리 없음")
	o.advance(BoxResultOverlay.BOX_END)
	assert_eq(_heard(&"box_shake"), BoxResultOverlay.SHAKES.size())
	assert_eq(_heard(&"box_open"), 1)
	o.skip_intro()
	o.flip_all()
	o.advance(1.0)
	assert_eq(_heard(&"card_flip") + _heard(&"card_rare"), 2, "카드마다")
	assert_gte(_heard(&"card_rare"), 1, "코어는 좋은 카드")
	# 끝으로 건너뛴(skip) 카드는 소리 없음
	Sfx.recorded.clear()
	o.show_items([{"kind": "gold", "amount": 1}], "BOX_RESULT")
	o.skip()
	assert_eq(_heard(&"card_flip"), 0)
	o.show_items([{"kind": "gold", "amount": 1}], "MAIL", "", true)
	assert_eq(_heard(&"reward_get"), 1, "바로 보이는 보상")
	for f in ["user://test_sfx_hooks.json", "user://test_sfx_hooks.json.tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


# ---- 판 ----

func _screen() -> MatchScreen:
	var screen: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	screen.auto_process = false
	screen.start(TestSim.config(11, true), 0)
	add_child_autofree(screen)
	return screen


func test_match_flow_events() -> void:
	var screen := _screen()
	Sfx.recorded.clear()
	var E := SimConst.Ev
	screen._on_event({"type": E.WAVE_STARTED, "wave": 1, "boss": false})
	screen._on_event({"type": E.WAVE_STARTED, "wave": 2, "boss": false})
	screen._on_event({"type": E.WAVE_STARTED, "wave": 10, "boss": true})
	assert_eq(Sfx.recorded, [&"match_start", &"wave_start", &"boss_appear"] as Array[StringName])
	assert_eq(Sfx.instance().bgm_slot, &"boss")
	screen._on_event({"type": E.BOSS_CLEARED, "wave": 10, "fast": false})
	assert_eq(Sfx.instance().bgm_slot, &"match")
	screen._on_event({"type": E.EMOTE, "player": 0, "emote": 0})
	assert_eq(_heard(&"emote_pop"), 1)
	screen._on_event({"type": E.UNIT_SOLD, "player": 0, "unit_id": 1, "coins": 3})
	assert_eq(_heard(&"coin"), 1, "내 판매")
	screen.session.sim.state.outcome = SimConst.Outcome.WIN
	screen._on_event({"type": E.OUTCOME})
	assert_eq(_heard(&"victory"), 1)
	assert_eq(Sfx.instance().bgm_slot, &"", "배경음 멈춤")


func test_attack_hit_and_death_follow_fx_timing() -> void:
	var screen := _screen()
	var sim := screen.session.sim
	var u := TestSim.put(sim, 0, "silicon", TestSim.tile(sim, 2, 6))
	var e := TestSim.add_enemy(sim, "basic", 0, 500)
	screen.unit_layer.sync(sim.state, screen.vt, screen.vd)
	screen.enemy_layer.sync(screen.session, screen.vt)
	Sfx.recorded.clear()
	screen._on_event({"type": SimConst.Ev.UNIT_ATTACK, "unit_id": u.id, "target_id": e.id})
	assert_eq(Sfx.recorded, [&"shot_pop"] as Array[StringName], "실리콘 = 빛 조각 무리")
	var fx := screen.effect_layer.shot_fx()
	fx.advance(ShotFx.FLIGHT_SEC * 0.5)
	assert_eq(_heard(&"hit_soft"), 0, "날아가는 중")
	fx.advance(ShotFx.FLIGHT_SEC)
	assert_eq(_heard(&"hit_soft"), 1, "닿을 때")
	screen._on_event({"type": SimConst.Ev.ENEMY_KILLED, "enemy_id": e.id, "def_id": "basic", "loop": 0, "reward": 1})
	assert_eq(_heard(&"enemy_pop"), 0, "처치 틱에는 아직")
	screen.effect_layer.death_fx().advance(EnemyView.HIT_DELAY + DeathFx.PUFF_SEC + 0.01)
	assert_eq(_heard(&"enemy_pop"), 1, "핑 때")


func test_counter_warning_once_when_rising() -> void:
	var screen := _screen()
	var st := screen.session.sim.state
	Sfx.recorded.clear()
	var need := int(ceil(st.counter_limit * 0.8))
	for i in need:
		TestSim.add_enemy(screen.session.sim, "basic", 0, 100 + i)
	screen._refresh()
	screen._refresh()
	assert_eq(_heard(&"counter_warn"), 1, "넘을 때 한 번")
