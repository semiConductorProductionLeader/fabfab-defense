extends GutTest
## 구현사항 09 §8 오버레이. 프레임 대신 step()을 직접 부른다.

var screen: MatchScreen


func before_each() -> void:
	screen = _make(TestSim.config(11, true), 0)


func _make(cfg: MatchConfig, local_player: int) -> MatchScreen:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	s.start(cfg, local_player)
	add_child_autofree(s)
	return s


func _state() -> MatchState:
	return screen.session.sim.state


func _steps(n: int, dt: float = 0.05) -> void:
	for i in n:
		screen.step(dt)


func _give(zone: int, def_id: String, bench_idx: int) -> UnitState:
	var u := _state().new_unit(screen.defs.unit_by_id[def_id], zone)
	_state().players[zone].bench[bench_idx] = u
	return u


func test_slot_flow() -> void:
	screen.action_bar.slot_button.pressed.emit()
	assert_true(screen.slot_overlay.visible)
	assert_true(screen.slot_overlay.spinning)
	_steps(1)
	assert_eq(_state().players[0].pending_slot.size(), 3)
	_steps(10)
	assert_false(screen.slot_overlay.spinning)
	assert_eq(screen.slot_overlay.revealed, 3)
	var want: String = _state().players[0].pending_slot[1]
	screen.slot_overlay.reel_button(1).pressed.emit()
	assert_false(screen.slot_overlay.visible)
	_steps(1)
	assert_eq(_state().players[0].bench[0].def.id, want)


func test_slot_reopen_pending() -> void:
	screen.action_bar.slot_button.pressed.emit()
	screen.slot_overlay.close_button.pressed.emit()
	assert_false(screen.slot_overlay.visible)
	_steps(1)
	assert_eq(screen.action_bar.slot_state, HudModel.SLOT_PENDING)
	screen.action_bar.slot_button.pressed.emit()
	assert_true(screen.slot_overlay.visible)
	assert_eq(screen.slot_overlay.revealed, 3, "이미 나온 결과는 바로 보인다")


func test_recipe_overlay_combines() -> void:
	_give(0, "silicon", 0)
	_give(0, "germanium", 1)
	_give(0, "silicon_wafer", 2)
	screen.action_bar.recipe_button.pressed.emit()
	assert_true(screen.recipe_overlay.visible)
	screen.recipe_overlay.select_grade(2)
	screen.step(0.0)
	var idx := -1
	for r in screen.defs.recipes:
		if r.result == "transistor":
			idx = r.index
	var b := screen.recipe_overlay.combine_button(idx)
	assert_false(b.disabled)
	b.pressed.emit()
	_steps(1)
	var ids := []
	for u in _state().players[0].bench:
		if u != null:
			ids.append(u.def.id)
	assert_eq(ids, ["transistor"])


func test_recipe_button_disabled_without_materials() -> void:
	screen.action_bar.recipe_button.pressed.emit()
	screen.step(0.0)
	assert_true(screen.recipe_overlay.combine_button(0).disabled)


func test_upgrade_overlay_upgrades() -> void:
	_state().players[0].chips = 100
	screen.action_bar.upgrade_button.pressed.emit()
	screen.step(0.0)
	var b := screen.upgrade_overlay.upgrade_button(0)
	assert_false(b.disabled)
	b.pressed.emit()
	_steps(1)
	assert_eq(_state().players[0].grade_levels[0], 1)
	assert_eq(_state().players[0].chips, 92)


func test_unit_info_sell() -> void:
	_give(0, "silicon", 0)
	var tile: int = screen.defs.map.zone_tiles[0][4]
	screen.submit(Cmd.make(Cmd.PLACE, 0, 0, 0, tile))
	_steps(1)
	var coins := _state().players[0].coins
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_false(screen.unit_info.visible, "첫 탭 = 선택 (21 §2)")
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_true(screen.unit_info.visible, "같은 유닛 두 번 = 정보")
	assert_true(screen.unit_info.sell_button.visible)
	screen.unit_info.sell_button.pressed.emit()
	assert_false(screen.unit_info.visible)
	_steps(1)
	assert_false(_state().players[0].tiles.has(tile))
	assert_eq(_state().players[0].coins, coins + 8)


func test_bench_unit_info() -> void:
	_give(0, "cpu", 3)
	screen.step(0.0)
	screen.debug_tap(screen.bench_bar.slot_center(3))
	screen.debug_tap(screen.bench_bar.slot_center(3))
	assert_true(screen.unit_info.visible)
	assert_eq(screen.unit_info.title_label.text, screen.vd.name_of("units", "cpu"))


func test_partner_unit_info_has_no_sell() -> void:
	screen = _make(TestSim.config(11, false), 0)
	var tile: int = screen.defs.map.zone_tiles[1][0]
	var u := _state().new_unit(screen.defs.unit_by_id["silicon"], 1)
	u.tile = tile
	_state().players[1].tiles[tile] = u
	screen.step(0.0)
	assert_false(screen.action_bar.zone_button.visible, "협동은 내 구역만")
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_true(screen.unit_info.visible)
	assert_false(screen.unit_info.sell_button.visible)


func test_speed_toast_and_boss_banner() -> void:
	screen.hud.speed_button.pressed.emit()
	_steps(1)
	assert_true(screen.toast.visible)
	assert_eq(screen.toast.text_label.text, tr("SPEED_SELF").format({"n": 1}))
	_steps(60)
	assert_false(screen.toast.visible, "2초 뒤 사라진다")
	screen._on_event({"type": SimConst.Ev.WAVE_STARTED, "wave": 10, "boss": true})
	assert_true(screen.banner.visible)


func test_partner_speed_toast() -> void:
	screen._on_event({"type": SimConst.Ev.SPEED_CHANGED, "player": 1, "speed": 4})
	assert_eq(screen.toast.text_label.text, tr("SPEED_PARTNER").format({"n": 4}))


func test_emote_bubble() -> void:
	screen.action_bar.emote_button.pressed.emit()
	assert_true(screen.emote_picker.visible)
	screen.emote_picker.emote_button(0).pressed.emit()
	assert_false(screen.emote_picker.visible)
	_steps(1)
	assert_eq(screen.last_bubble_text, EmotePicker.EMOTES[0])


func test_result_overlay_on_outcome() -> void:
	_steps(1)
	_state().counter_limit = 0
	_steps(1)
	assert_true(screen.result_overlay.visible)
	assert_eq(screen.result_overlay.reason_label.text, tr("REASON_COUNTER"))
	screen.result_overlay.retry_button.pressed.emit()
	assert_false(screen.result_overlay.visible)
	assert_eq(_state().tick, 0)
	assert_eq(screen.enemy_layer.count(), 0)


func test_retry_from_coop_player1_is_playable_solo() -> void:
	screen = _make(TestSim.config(11, false), 1)
	_steps(1)
	_state().counter_limit = 0
	_steps(1)
	screen.result_overlay.retry_button.pressed.emit()
	assert_eq(screen.session.local_player, 0, "다시 하기 = 혼자 하기 (로컬 0)")
	assert_eq(HudModel.controlled_zones(_state(), screen.session.local_player).size(), 2)


# ---- 인게임 메뉴 (구현사항 19) ----

func test_menu_button_opens_menu() -> void:
	screen.hud.menu_button.pressed.emit()
	assert_true(screen.menu.visible)
	var t := _state().tick
	_steps(3)
	assert_gt(_state().tick, t, "메뉴가 열려 있어도 게임은 진행된다")


func test_standalone_menu_hides_settings() -> void:
	screen.hud.menu_button.pressed.emit()
	assert_false(screen.menu.sound_button.visible, "단독 실행은 프로필이 없다")
	assert_false(screen.menu.vibration_button.visible)
	_steps(2)
	screen.menu.leave_button.pressed.emit()
	assert_true(screen.confirm.visible)
	assert_eq(screen.confirm.message_label.text, tr("LEAVE_CONFIRM_SOLO"))
	var old_session := screen.session
	screen.confirm.ok_button.pressed.emit()
	assert_false(screen.menu.visible)
	assert_false(screen.confirm.visible)
	assert_false(screen.result_overlay.visible, "결과 화면 없이")
	assert_ne(screen.session, old_session, "단독 실행은 새 혼자 하기")
	assert_false(screen.forfeited)
	var t := _state().tick
	_steps(2)
	assert_gt(_state().tick, t)


func test_leave_cancel_keeps_playing() -> void:
	screen.hud.menu_button.pressed.emit()
	screen.menu.leave_button.pressed.emit()
	screen.confirm.cancel_button.pressed.emit()
	assert_false(screen.confirm.visible)
	assert_false(screen.forfeited)
	var t := _state().tick
	_steps(2)
	assert_gt(_state().tick, t)


## 19 §2: 빠른 처치 글자가 모든 언어에서 칸(190px) 안에 들어간다 (보스 웨이브에 적 아이콘과 겹침 방지)
func test_fast_label_fits_all_locales() -> void:
	var l := screen.hud.fast_label
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		l.text = tr("FAST_SEC").format({"n": 45})
		assert_lte(l.get_minimum_size().x, l.size.x, "%s: %s" % [loc, l.text])
	TranslationServer.set_locale(prev)


## 37 §7: 서버 보상을 기다리는 동안·실패
func test_result_reward_pending_and_failed() -> void:
	var o := ResultOverlay.new()
	add_child_autofree(o)
	var m := ResultRewardModel.new({"gold": 0, "xp": 0})
	m.pending = true
	o.show_reward(m)
	assert_eq(o.reward_label.text, tr("REWARD_PENDING"))
	assert_true(o.double_button.disabled, "응답 전 2배 막힘")
	assert_false(o.lobby_button.disabled)
	assert_false(o.retry_button.disabled)
	m.pending = false
	m.reward = {"gold": 30, "xp": 2}
	o.show_reward(m)
	assert_true(o.reward_label.text.contains("30"))
	assert_false(o.double_button.disabled)
	m.double_busy = true
	o.show_reward(m)
	assert_true(o.double_button.disabled, "2배 요청 중")
	var f := ResultRewardModel.new({"gold": 0, "xp": 0})
	f.failed = true
	o.show_reward(f)
	assert_eq(o.reward_label.text, tr("REWARD_FAILED"))
	assert_true(o.double_button.disabled)
