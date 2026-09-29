extends GutTest
## 구현사항 15 §5 바뀜 1: 효과음·배경음 크기 (AudioSettings, Profile 옮기기, VolumeSlider, VolumeRow)

const PATH := "user://test_volume_profile.json"


func after_each() -> void:
	AudioSettings.apply({})
	for f in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _meta() -> MetaDefs:
	return MetaDefs.load_default()


func _ctx() -> MetaContext:
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new(PATH), func() -> int: return 1788220800, RandomNumberGenerator.new())
	return c


func _saved(c: MetaContext) -> Profile:
	return LocalMetaStore.new(PATH).load_profile(c.meta)


# ---- 버스 ----

func test_bus_layout_has_sfx_and_bgm_under_master() -> void:
	AudioSettings.ensure_buses()
	for b: StringName in [AudioSettings.BUS_SFX, AudioSettings.BUS_BGM]:
		var i := AudioServer.get_bus_index(b)
		assert_ne(i, -1, "버스 %s" % b)
		assert_eq(AudioServer.get_bus_send(i), &"Master")
	assert_true(ResourceLoader.exists("res://default_bus_layout.tres"), "기본 레이아웃 파일")


func test_volume_db_curve() -> void:
	assert_eq(AudioSettings.volume_db(100), 0.0, "100 = 0dB")
	assert_eq(AudioSettings.volume_db(0), -80.0, "0 = 끔")
	assert_almost_eq(AudioSettings.volume_db(50), linear_to_db(0.25), 0.01, "제곱 곡선")
	assert_gt(AudioSettings.volume_db(80), AudioSettings.volume_db(50))
	assert_eq(AudioSettings.volume_db(1), AudioSettings.MIN_DB, "아주 작은 값은 MIN_DB에서 멈춤")
	assert_eq(AudioSettings.volume_db(150), 0.0, "범위 밖은 자름")


func test_apply_sets_bus_volume_and_mute() -> void:
	AudioSettings.apply({"sfx_volume": 0, "bgm_volume": 40})
	var sfx := AudioServer.get_bus_index(AudioSettings.BUS_SFX)
	var bgm := AudioServer.get_bus_index(AudioSettings.BUS_BGM)
	assert_true(AudioServer.is_bus_mute(sfx))
	assert_false(AudioServer.is_bus_mute(bgm))
	assert_almost_eq(AudioServer.get_bus_volume_db(bgm), AudioSettings.volume_db(40), 0.01)
	AudioSettings.apply({})
	assert_false(AudioServer.is_bus_mute(sfx), "없으면 기본 80")
	assert_almost_eq(AudioServer.get_bus_volume_db(sfx), AudioSettings.volume_db(80), 0.01)


func test_toggle_mute_remembers_and_restores() -> void:
	var s := {"sfx_volume": 55, "sfx_restore": 80}
	AudioSettings.toggle_mute(s, "sfx_volume")
	assert_eq(s["sfx_volume"], 0)
	assert_eq(s["sfx_restore"], 55, "끄기 전 값을 기억")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioSettings.BUS_SFX)))
	AudioSettings.toggle_mute(s, "sfx_volume")
	assert_eq(s["sfx_volume"], 55, "다시 누르면 그 값")
	var z := {"bgm_volume": 0, "bgm_restore": 0}
	AudioSettings.toggle_mute(z, "bgm_volume")
	assert_eq(z["bgm_volume"], AudioSettings.DEFAULT_VOLUME, "기억한 값이 0이면 기본")


func test_commit_remembers_only_nonzero() -> void:
	var s := {"bgm_volume": 80, "bgm_restore": 80}
	AudioSettings.preview(s, "bgm_volume", 35)
	AudioSettings.commit(s, "bgm_volume")
	assert_eq(s["bgm_restore"], 35)
	AudioSettings.preview(s, "bgm_volume", 0)
	AudioSettings.commit(s, "bgm_volume")
	assert_eq(s["bgm_volume"], 0)
	assert_eq(s["bgm_restore"], 35, "0으로 끌어 끈 뒤 아이콘을 누르면 35로")
	AudioSettings.toggle_mute(s, "bgm_volume")
	assert_eq(s["bgm_volume"], 35)


# ---- 프로필 ----

func test_default_profile_volumes() -> void:
	var p := Profile.new_from(_meta())
	assert_eq(p.settings["sfx_volume"], 80)
	assert_eq(p.settings["bgm_volume"], 80)
	assert_false(p.settings.has("sound"))


func test_migrates_old_sound_off_to_zero() -> void:
	var p := Profile.from_dict({"settings": {"sound": false, "vibration": true}}, _meta())
	assert_eq(p.settings["sfx_volume"], 0, "옛 사운드 끔 → 둘 다 0")
	assert_eq(p.settings["bgm_volume"], 0)
	assert_eq(p.settings["sfx_restore"], 80, "다시 켜면 기본")
	assert_false(p.settings.has("sound"), "옛 키는 남기지 않는다")
	var on := Profile.from_dict({"settings": {"sound": true}}, _meta())
	assert_eq(on.settings["sfx_volume"], 80, "옛 사운드 켬 → 기본")
	var both := Profile.from_dict({"settings": {"sound": false, "sfx_volume": 40}}, _meta())
	assert_eq(both.settings["sfx_volume"], 40, "새 값이 있으면 새 값")
	assert_eq(both.settings["bgm_volume"], 0)


func test_load_clamps_volumes() -> void:
	var p := Profile.from_dict({"settings": {"sfx_volume": 150, "bgm_volume": -5, "sfx_restore": 0, "bgm_restore": "x"}}, _meta())
	assert_eq(p.settings["sfx_volume"], 100)
	assert_eq(p.settings["bgm_volume"], 0)
	assert_eq(p.settings["sfx_restore"], 80, "다시 켤 값은 0이 될 수 없다")
	assert_eq(p.settings["bgm_restore"], 80)
	var f := Profile.from_dict({"settings": {"sfx_volume": 42.6, "bgm_volume": "loud"}}, _meta())
	assert_eq(f.settings["sfx_volume"], 43, "JSON 수는 소수 → 반올림 정수")
	assert_true(f.settings["sfx_volume"] is int)
	assert_eq(f.settings["bgm_volume"], 80, "수가 아니면 기본")


func test_round_trip_keeps_volumes() -> void:
	var p := Profile.new_from(_meta())
	p.settings["sfx_volume"] = 12
	p.settings["bgm_restore"] = 66
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), _meta())
	assert_eq(q.settings["sfx_volume"], 12)
	assert_eq(q.settings["bgm_restore"], 66)


func test_volumes_kept_on_delete() -> void:
	for k in ["sfx_volume", "bgm_volume", "sfx_restore", "bgm_restore"]:
		assert_has(MetaContext.KEEP_SETTINGS_ON_DELETE, k)
	assert_does_not_have(MetaContext.KEEP_SETTINGS_ON_DELETE, "sound")


# ---- 슬라이더 ----

func _slider() -> VolumeSlider:
	var s := VolumeSlider.new("green")
	s.size = Vector2(450, 100)
	add_child_autofree(s)
	return s


func _press(s: VolumeSlider, x: float, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(x, 50)
	s._gui_input(e)


func _move(s: VolumeSlider, x: float) -> void:
	var e := InputEventMouseMotion.new()
	e.position = Vector2(x, 50)
	s._gui_input(e)


func test_slider_value_from_position() -> void:
	var s := _slider()
	assert_eq(s.value_at(0), 0, "왼쪽 끝 밖 → 0")
	assert_eq(s.value_at(VolumeSlider.KNOB / 2.0), 0)
	assert_eq(s.value_at(450 - VolumeSlider.KNOB / 2.0), 100)
	assert_eq(s.value_at(9999), 100, "오른쪽 밖 → 100")
	assert_eq(s.value_at(225), 50, "가운데")
	assert_eq(s.knob_x(50), 225.0)


func test_slider_drag_emits_changes_then_release() -> void:
	var s := _slider()
	watch_signals(s)
	_press(s, 225, true)
	assert_eq(s.value, 50, "누른 자리로")
	assert_true(s.dragging)
	_move(s, 450)
	assert_eq(s.value, 100)
	assert_signal_emit_count(s, "value_changed", 2)
	assert_signal_not_emitted(s, "drag_ended", "손을 떼기 전에는 끝나지 않음")
	_press(s, 450, false)
	assert_false(s.dragging)
	assert_signal_emitted_with_parameters(s, "drag_ended", [100])
	_move(s, 100)
	assert_eq(s.value, 100, "뗀 뒤 움직임은 무시")


func test_slider_hit_area_taller_than_row() -> void:
	var s := _slider()
	assert_true(s._has_point(Vector2(200, -VolumeSlider.HIT_PAD + 1)), "위 여유 안")
	assert_true(s._has_point(Vector2(200, 100 + VolumeSlider.HIT_PAD - 1)), "아래 여유 안")
	assert_false(s._has_point(Vector2(200, -VolumeSlider.HIT_PAD - 1)))


# ---- 줄 ----

func _row(c: MetaContext, key: String = "sfx_volume") -> VolumeRow:
	var r := VolumeRow.new(key)
	add_child_autofree(r)
	r.setup(c)
	return r


func test_row_saves_on_release_not_every_tick() -> void:
	var c := _ctx()
	var r := _row(c)
	c.save()
	for v in [70, 60, 50, 42]:
		r.slider.value_changed.emit(v)
	assert_eq(c.profile.settings["sfx_volume"], 42)
	assert_eq(_saved(c).settings["sfx_volume"], 80, "끄는 중에는 저장 안 함")
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioSettings.BUS_SFX)), AudioSettings.volume_db(42), 0.01, "버스는 바로")
	r.slider.drag_ended.emit(42)
	assert_eq(_saved(c).settings["sfx_volume"], 42)
	assert_eq(_saved(c).settings["sfx_restore"], 42)


func test_row_mute_toggle_restores_and_shows_icon() -> void:
	var c := _ctx()
	var r := _row(c, "bgm_volume")
	c.profile.settings["bgm_volume"] = 65
	r.refresh()
	assert_eq(r.percent_label.text, "65%")
	r.mute_button.pressed.emit()
	assert_eq(_saved(c).settings["bgm_volume"], 0)
	assert_eq(r.slider.value, 0)
	assert_eq(r.percent_label.text, "0%")
	assert_eq((r.mute_button as UiButton).icon_tex.resource_path.get_file(), "sound_bgm_off.png", "끈 아이콘")
	r.mute_button.pressed.emit()
	assert_eq(_saved(c).settings["bgm_volume"], 65, "기억한 값으로")
	assert_eq((r.mute_button as UiButton).icon_tex.resource_path.get_file(), "sound_bgm.png")


func test_row_parts_fit_inside() -> void:
	var r := VolumeRow.new("sfx_volume")
	add_child_autofree(r)
	var parts: Array[Control] = [r.mute_button, r.slider, r.percent_label]
	for i in parts.size() - 1:
		assert_lt(parts[i].position.x + parts[i].size.x, parts[i + 1].position.x, "겹치지 않음")
	assert_true(r.percent_label.position.x + r.percent_label.size.x <= VolumeRow.SIZE.x)
