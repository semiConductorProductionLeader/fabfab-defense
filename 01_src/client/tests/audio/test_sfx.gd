extends GutTest
## 구현사항 256 §3: 효과음 판정(간격·동시 수·잦은 소리 합·끊기·높낮이)·파일 없음·배경음 흐리기

var s: Sfx
var t := 100.0


func before_each() -> void:
	Sfx.enabled = true
	t = 100.0
	s = Sfx.new()
	s.now_fn = func() -> float: return t
	add_child_autofree(s)


func after_each() -> void:
	Sfx.enabled = true


## 짧은 조용한 WAV (파일 대신 끼움)
func _wav(sec: float = 1.0) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var d := PackedByteArray()
	d.resize(int(22050 * sec) * 2)
	w.data = d
	return w


func test_missing_file_is_silent_noop_and_cached() -> void:
	s.set_stream(SoundList.sfx_path(&"ui_tap"), null)  # 파일이 있어도 없는 것으로
	assert_true(s.play_id(&"ui_tap"), "판정은 통과")
	for i in Sfx.POOL:
		assert_false(s.player(i).playing, "소리는 없음")
	var n := s._streams.size()
	t += 1.0
	s.play_id(&"ui_tap")
	assert_eq(s._streams.size(), n, "다시 찾지 않는다")


func test_unknown_id_and_disabled() -> void:
	assert_false(s.play_id(&"no_such_sound"))
	Sfx.enabled = false
	assert_false(s.play_id(&"ui_tap"))
	assert_false(Sfx.play(&"ui_tap"))


func test_gap_blocks_repeat() -> void:
	var gap := float(SoundList.sfx(&"enemy_pop")["gap"])
	assert_true(s.play_id(&"enemy_pop"))
	t += gap * 0.5
	assert_false(s.play_id(&"enemy_pop"), "간격 안")
	t += gap
	assert_true(s.play_id(&"enemy_pop"), "간격 지남")


func test_voice_limit_per_id() -> void:
	var r := SoundList.sfx(&"enemy_pop")
	var n := int(r["voices"])
	for i in n:
		assert_true(s.play_id(&"enemy_pop"), "목소리 %d" % i)
		t += float(r["gap"]) + 0.001
	assert_false(s.play_id(&"enemy_pop"), "동시 수를 넘음")
	assert_eq(s.voice_count(&"enemy_pop"), n)
	t += float(r["sec"]) * 1.5
	assert_true(s.play_id(&"enemy_pop"), "앞 소리가 끝나면 다시")


func test_ui_sound_restarts_instead_of_dropping() -> void:
	# 256 바뀜 3: 탭을 빠르게 연달아 눌러도 매번 소리 (가장 오래된 같은 소리를 끊고)
	var r := SoundList.sfx(&"ui_tab")
	for i in int(r["voices"]) + 3:
		assert_true(s.play_id(&"ui_tab"), "누름 %d" % i)
		t += float(r["gap"]) + 0.001
	assert_eq(s.voice_count(&"ui_tab"), int(r["voices"]), "동시 수는 그대로")


func test_low_priority_total_cap() -> void:
	var ids := [&"shot_pop", &"shot_toss", &"shot_zap", &"shot_splash", &"shot_blast", &"enemy_pop", &"hit_soft"]
	var ok := 0
	for id in ids:
		if s.play_id(id):
			ok += 1
		t += 0.001
	assert_eq(ok, Sfx.LOW_VOICES, "잦은 소리는 합쳐 LOW_VOICES까지")


func test_steal_rules() -> void:
	for id in [&"shot_pop", &"shot_toss", &"shot_zap", &"shot_splash", &"shot_blast"]:
		s.play_id(id)
	for id in [&"coin", &"unit_place", &"skill_strike", &"wave_start", &"skill_blast"]:
		s.play_id(id)
	assert_eq(s.voice_count(), Sfx.POOL)
	assert_true(s.play_id(&"ui_tap"), "prio 2는 가장 오래된 낮은 것을 끊는다")
	assert_eq(s.voice_count(&"shot_pop"), 0, "가장 오래된 것(shot_pop)이 끊겼다")
	assert_eq(s.voice_count(), Sfx.POOL)
	assert_false(s.play_id(&"enemy_pop"), "prio 0은 끊을 것이 없다")


func test_pitch_jitter_range() -> void:
	var j := float(SoundList.sfx(&"ui_tap")["pitch"])
	for i in 20:
		t += 1.0
		s.play_id(&"ui_tap")
		assert_between(s.last_pitch(), 1.0 - j - 0.0001, 1.0 + j + 0.0001)
	t += 1.0
	s.play_id(&"victory", {"pitch": 0.5})
	assert_almost_eq(s.last_pitch(), 0.5, 0.0001, "흔들림 0 × 요청 0.5")


func test_real_stream_plays_on_sfx_bus() -> void:
	s.set_stream(SoundList.sfx_path(&"level_up"), _wav())
	assert_true(s.play_id(&"level_up", {"db": -2.0}))
	var p := s.player(0)
	assert_true(p.playing)
	assert_eq(p.bus, AudioSettings.BUS_SFX)
	assert_almost_eq(p.volume_db, float(SoundList.sfx(&"level_up")["db"]) - 2.0, 0.001)


func test_bgm_missing_file_is_silent() -> void:
	s.set_stream(SoundList.bgm_path(&"lobby"), null)
	s.play_bgm(&"lobby")
	assert_eq(s.bgm_slot, &"lobby")
	assert_eq(s.bgm_player_index(), -1, "파일이 없으면 조용")
	assert_false(s.bgm_player(0).playing)
	assert_false(s.bgm_player(1).playing)


func test_bgm_loops_and_crossfades() -> void:
	var a := _wav(2.0)
	var b := _wav(2.0)
	s.set_stream(SoundList.bgm_path(&"lobby"), a)
	s.set_stream(SoundList.bgm_path(&"boss"), b)
	s.play_bgm(&"lobby")
	var i := s.bgm_player_index()
	assert_eq(i, 0)
	assert_true(s.bgm_player(i).playing)
	assert_eq(s.bgm_player(i).bus, AudioSettings.BUS_BGM)
	assert_eq(a.loop_mode, AudioStreamWAV.LOOP_FORWARD, "반복")
	assert_almost_eq(s.bgm_player(i).volume_db, Sfx.BGM_FLOOR_DB, 0.01, "작게 시작")
	s.advance_bgm(Sfx.FADE_SEC)
	assert_almost_eq(s.bgm_player(i).volume_db, float(SoundList.bgm(&"lobby")["db"]), 0.01)
	s.play_bgm(&"lobby")
	assert_eq(s.bgm_player_index(), i, "같은 자리는 그대로")
	s.play_bgm(&"boss")
	assert_eq(s.bgm_player_index(), 1, "다른 플레이어로 엇갈린다")
	s.advance_bgm(Sfx.FADE_SEC / 2.0)
	assert_true(s.bgm_player(0).playing, "흐려 나가는 중")
	s.advance_bgm(Sfx.FADE_SEC)
	assert_false(s.bgm_player(0).playing, "옛 것은 멈춤")
	assert_almost_eq(s.bgm_player(1).volume_db, float(SoundList.bgm(&"boss")["db"]), 0.01)
	s.play_bgm(&"")
	s.advance_bgm(Sfx.FADE_SEC)
	assert_false(s.bgm_player(1).playing, "멈춤")
	assert_eq(s.bgm_player_index(), -1)


func test_bgm_tracks_play_in_turn() -> void:
	# 판 자리는 곡 둘 (256 바뀜 4): 반복 없이 끝까지, 끝나면 다음 곡, 자리에 들 때마다 시작 곡이 바뀐다
	var paths := SoundList.bgm_paths(&"match")
	var a := _wav(2.0)
	var b := _wav(2.0)
	s.set_stream(paths[0], a)
	s.set_stream(paths[1], b)
	s.play_bgm(&"match")
	var i := s.bgm_player_index()
	assert_eq(s.bgm_track(), 0)
	assert_eq(s.bgm_player(i).stream, a)
	assert_eq(a.loop_mode, AudioStreamWAV.LOOP_DISABLED, "곡이 여럿이면 반복하지 않는다")
	s.bgm_player(i).finished.emit()
	assert_eq(s.bgm_track(), 1)
	assert_eq(s.bgm_player(i).stream, b, "끝나면 다음 곡")
	assert_true(s.bgm_player(i).playing)
	s.bgm_player(i).finished.emit()
	assert_eq(s.bgm_player(i).stream, a, "다시 처음 곡")
	s.play_bgm(&"")
	s.advance_bgm(Sfx.FADE_SEC)
	s.play_bgm(&"match")
	assert_eq(s.bgm_track(), 1, "다음 판은 다른 곡부터")
	# 한 곡만 있으면 그 곡을 반복
	s.play_bgm(&"")
	s.advance_bgm(Sfx.FADE_SEC)
	s.set_stream(paths[1], null)
	s.play_bgm(&"match")
	assert_eq(s.bgm_player(s.bgm_player_index()).stream, a)
	assert_eq(a.loop_mode, AudioStreamWAV.LOOP_FORWARD, "하나뿐이면 반복")


func test_hook_button_plays_tap() -> void:
	Sfx.record = true
	var inst := Sfx.instance()
	inst.reset()
	inst.now_fn = func() -> float: return t
	var b := Button.new()
	add_child_autofree(b)
	Sfx.hook_button(b)
	b.pressed.emit()
	assert_eq(Sfx.recorded, [&"ui_tap"] as Array[StringName])
	Sfx.record = false
	inst.reset()


func test_warm_up_loads_every_sound_before_first_tap() -> void:
	# 256 바뀜 2: 처음 누를 때 디스크에서 읽느라 늦지 않게
	Sfx.warm_up()
	var inst := Sfx.instance()
	for id: String in SoundList.sfx_ids():
		assert_true(inst._streams.has(SoundList.sfx_path(StringName(id))), id)
