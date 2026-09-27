extends GutTest
## 구현사항 203 §5: 웨이브 진행 줄 (받침 아래, 전 장식 램프 줄 45 §4-2 자리). 211 §4: 50웨이브, 보스 옆 넓은 간격

const BOSS: Array = [10, 20, 30, 40, 50]
const N := 50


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
	t.refresh(1, N, BOSS)
	assert_eq(t.node_count(), N)
	assert_eq(t.boss_icons.size(), 5, "보스 웨이브마다 적 얼굴")
	for k in 5:
		assert_eq(t.boss_icons[k].texture, UiKit.icon("enemy"))
		var cx := t.node_x(BOSS[k])
		assert_almost_eq(t.boss_icons[k].position.x + t.boss_icons[k].size.x / 2.0, cx, 0.51)
	# 보통 간격은 고르고, 보스 옆 간격은 BOSS_GAP_W배. 줄 끝 안
	assert_almost_eq(t.node_x(1), WaveTrack.TRACK_X0, 0.01)
	assert_almost_eq(t.node_x(N), WaveTrack.TRACK_X1, 0.01)
	var g := t.node_x(2) - t.node_x(1)
	assert_almost_eq(t.node_x(15) - t.node_x(14), g, 0.01)
	assert_almost_eq(t.node_x(10) - t.node_x(9), g * WaveTrack.BOSS_GAP_W, 0.01)
	assert_almost_eq(t.node_x(11) - t.node_x(10), g * WaveTrack.BOSS_GAP_W, 0.01)
	assert_gt(t.node_x(1), t.flag.position.x + t.flag.size.x - 4, "깃발 오른쪽")
	assert_lt(t.node_x(N) + WaveTrack.BOSS_R, t.size.x, "줄 안")
	# 겹치지 않음: 지금 마디(테두리 포함)와 지난 점, 보스 동그라미와 이웃 점
	assert_gt(g, WaveTrack.NOW_R + 2.0 + WaveTrack.DOT_R, "보통 간격에 지금 마디 + 이웃 점")
	assert_gt(t.node_x(10) - t.node_x(9), WaveTrack.BOSS_R + WaveTrack.NOW_R + 2.0, "보스 옆 간격에 보스 + 지금 마디")


func test_states() -> void:
	var t := _track()
	t.refresh(12, N, BOSS)
	assert_eq(t.node_state(1), WaveTrack.PAST)
	assert_eq(t.node_state(11), WaveTrack.PAST)
	assert_eq(t.node_state(12), WaveTrack.NOW)
	assert_eq(t.node_state(13), WaveTrack.NEXT)
	assert_eq(t.node_state(N), WaveTrack.NEXT)
	assert_true(t.is_boss(10))
	assert_false(t.is_boss(12))
	# 지난 보스는 얼굴을 흐리게, 앞 보스는 그대로
	assert_lt(t.boss_icons[0].modulate.a, 1.0)
	assert_eq(t.boss_icons[1].modulate, Color.WHITE)


func test_wave_zero_counts_as_first() -> void:
	var t := _track()
	t.refresh(0, N, BOSS)
	assert_eq(t.current, 1)
	assert_eq(t.node_state(1), WaveTrack.NOW)


func test_pulse_is_time_only() -> void:
	var t := _track()
	t.refresh(3, N, BOSS)
	assert_almost_eq(t.pulse(), 0.0, 0.001)
	t.advance(WaveTrack.PULSE_SEC * 0.5)
	assert_almost_eq(t.pulse(), 0.5, 0.001)
	t.advance(WaveTrack.PULSE_SEC * 0.5)
	assert_almost_eq(t.pulse(), 0.0, 0.001, "한 바퀴 돌면 처음")


func test_fewer_waves_rebuilds() -> void:
	var t := _track()
	t.refresh(1, N, BOSS)
	t.refresh(1, 12, [6, 12])
	assert_eq(t.node_count(), 12)
	assert_eq(t.boss_icons.size(), 2)
	assert_almost_eq(t.node_x(12), WaveTrack.TRACK_X1, 0.01)


## 203 최종 리뷰 M6: 같은 값이면 보스 얼굴을 다시 만들지 않는다, 총 웨이브를 넘으면 끝 마디
func test_same_refresh_keeps_icons_and_clamps() -> void:
	var t := _track()
	t.refresh(4, N, BOSS)
	var first: TextureRect = t.boss_icons[0]
	t.refresh(4, N, BOSS)
	t.refresh(5, N, BOSS)
	assert_same(t.boss_icons[0], first, "웨이브만 바뀌면 다시 그리기만")
	t.refresh(99, N, BOSS)
	assert_eq(t.current, N)


## 지금 웨이브가 보스면 얼굴은 흐리지 않는다
func test_current_boss_face_bright() -> void:
	var t := _track()
	t.refresh(10, N, BOSS)
	assert_eq(t.node_state(10), WaveTrack.NOW)
	assert_eq(t.boss_icons[0].modulate, Color.WHITE)
	t.refresh(11, N, BOSS)
	assert_lt(t.boss_icons[0].modulate.a, 1.0)
