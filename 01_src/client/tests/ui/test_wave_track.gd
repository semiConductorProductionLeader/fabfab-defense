extends GutTest
## 구현사항 203 §5: 웨이브 진행 줄 (받침 아래, 전 장식 램프 줄 45 §4-2 자리)

const BOSS: Array = [10, 20, 30]


func _track() -> WaveTrack:
	var host := Control.new()
	host.theme = UiTheme.shared()
	add_child_autofree(host)
	var t := WaveTrack.new()
	host.add_child(t)
	return t


func test_layout() -> void:
	var t := _track()
	assert_eq(t.position, Vector2(30, 1852), "67 §2 램프 줄 자리 그대로")
	assert_eq(t.size, Vector2(1020, 56))
	assert_eq(t.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(t.plate is Panel)
	assert_eq(MetalPill.bg_of(t.plate), MetalPill.BG, "남색 금속판 알약")
	assert_eq(t.flag.texture, UiKit.icon("wave"), "위 HUD와 같은 깃발")


func test_nodes_match_waves_and_bosses() -> void:
	var t := _track()
	t.refresh(1, 30, BOSS)
	assert_eq(t.node_count(), 30)
	assert_eq(t.boss_icons.size(), 3, "보스 웨이브마다 적 얼굴")
	for k in 3:
		assert_eq(t.boss_icons[k].texture, UiKit.icon("enemy"))
		var cx := t.node_x(BOSS[k])
		assert_almost_eq(t.boss_icons[k].position.x + t.boss_icons[k].size.x / 2.0, cx, 0.51)
	# 고른 간격, 줄 끝 안
	assert_almost_eq(t.node_x(1), WaveTrack.TRACK_X0, 0.01)
	assert_almost_eq(t.node_x(30), WaveTrack.TRACK_X1, 0.01)
	assert_almost_eq(t.node_x(2) - t.node_x(1), t.node_x(30) - t.node_x(29), 0.01)
	assert_gt(t.node_x(1), t.flag.position.x + t.flag.size.x - 4, "깃발 오른쪽")
	assert_lt(t.node_x(30) + WaveTrack.BOSS_R, t.size.x, "줄 안")


func test_states() -> void:
	var t := _track()
	t.refresh(12, 30, BOSS)
	assert_eq(t.node_state(1), WaveTrack.PAST)
	assert_eq(t.node_state(11), WaveTrack.PAST)
	assert_eq(t.node_state(12), WaveTrack.NOW)
	assert_eq(t.node_state(13), WaveTrack.NEXT)
	assert_eq(t.node_state(30), WaveTrack.NEXT)
	assert_true(t.is_boss(10))
	assert_false(t.is_boss(12))
	# 지난 보스는 얼굴을 흐리게, 앞 보스는 그대로
	assert_lt(t.boss_icons[0].modulate.a, 1.0)
	assert_eq(t.boss_icons[1].modulate, Color.WHITE)


func test_wave_zero_counts_as_first() -> void:
	var t := _track()
	t.refresh(0, 30, BOSS)
	assert_eq(t.current, 1)
	assert_eq(t.node_state(1), WaveTrack.NOW)


func test_pulse_is_time_only() -> void:
	var t := _track()
	t.refresh(3, 30, BOSS)
	assert_almost_eq(t.pulse(), 0.0, 0.001)
	t.advance(WaveTrack.PULSE_SEC * 0.5)
	assert_almost_eq(t.pulse(), 0.5, 0.001)
	t.advance(WaveTrack.PULSE_SEC * 0.5)
	assert_almost_eq(t.pulse(), 0.0, 0.001, "한 바퀴 돌면 처음")


func test_fewer_waves_rebuilds() -> void:
	var t := _track()
	t.refresh(1, 30, BOSS)
	t.refresh(1, 12, [6, 12])
	assert_eq(t.node_count(), 12)
	assert_eq(t.boss_icons.size(), 2)
	assert_almost_eq(t.node_x(12), WaveTrack.TRACK_X1, 0.01)
