extends GutTest
## 구현사항 11 §8·§9: 가짜 협동 화면

var screen: MatchScreen


func _make(local_player: int, opts: Dictionary = {}) -> MatchScreen:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	s.start_fake_coop(local_player, opts)
	add_child_autofree(s)
	return s


func _steps(n: int) -> void:
	for i in n:
		screen.step(0.05)


func test_fake_coop_runs_and_partner_places_units() -> void:
	screen = _make(0)
	assert_eq(HudModel.controlled_zones(screen.session.sim.state, 0), [0] as Array[int], "협동 설정: 내 구역만")
	assert_eq(screen.session.delay_turns, 3)
	_steps(300)
	assert_gt(screen.session.turn, 250)
	assert_gt(screen.session.sim.state.players[1].tiles.size(), 0, "동료(녹화)가 유닛을 배치한다")
	assert_false(screen.session.desynced)
	assert_false(screen.action_bar.zone_button.visible, "내 구역만 조작")


func test_local_player_one_sees_own_zone_bottom() -> void:
	screen = _make(1)
	var my_tile: int = screen.defs.map.zone_tiles[1][0]
	assert_gt(screen.vt.tile_center_px(my_tile).y, screen.vt.map_rect().get_center().y)
	_steps(100)
	assert_gt(screen.session.sim.state.players[0].tiles.size(), 0, "동료 = 플레이어 0 녹화")


func test_waiting_banner_when_partner_is_slow() -> void:
	screen = _make(0, {"latency": 40})
	_steps(10)
	assert_false(screen.waiting_banner.visible)
	_steps(30)
	assert_true(screen.session.is_waiting())
	assert_true(screen.waiting_banner.visible)


func test_reconnect_wait_label_and_takeover() -> void:
	screen = _make(0, {"drop_at": 20, "back_at": 120})
	_steps(40)
	assert_true(screen.hud.status_label.visible)
	assert_eq(screen.hud.status_label.text, tr("RECONNECT_WAIT").format({"n": screen.session.reconnect_seconds_left(1)}))
	assert_true(screen.action_bar.zone_button.visible, "이어받기: 두 구역 조작")
	assert_eq(screen.toast.text_label.text, tr("CONTROL_TAKEOVER"))
	_steps(120)
	assert_false(screen.hud.status_label.visible, "돌아옴")
	assert_eq(screen.session.sim.state.players[1].controlled_by, 1)
	assert_false(screen.action_bar.zone_button.visible)


func test_partner_left_toast() -> void:
	screen = _make(0, {"drop_at": 20})
	screen.session._wait_turns = 10
	_steps(40)
	assert_true(screen.session.is_abandoned(1))
	assert_true(screen.toast.visible)
	assert_eq(screen.toast.text_label.text, tr("PARTNER_LEFT"))
	assert_false(screen.hud.status_label.visible, "포기 뒤에는 대기 줄이 없다")


func test_desync_banner() -> void:
	screen = _make(0)
	screen.session.desync.emit(39, 1, 2)
	assert_true(screen.desync_banner.visible)
	assert_eq(screen.desync_banner.text_label.text, tr("DESYNC").format({"n": 39}))


func test_parse_args() -> void:
	var o := MatchScreen.parse_args(PackedStringArray(["--fake-coop", "--local=1", "--latency=3", "--loss=500", "--drop-at=100", "--back-at=300"]))
	assert_eq(o, {"fake_coop": true, "local": 1, "latency": 3, "loss": 500, "drop_at": 100, "back_at": 300})
	assert_eq(MatchScreen.parse_args(PackedStringArray()), {})


## 203 §14: 동료 알약 없음 (구역 색 민트·주황으로 구분). 나감은 알림 한 번 + 이어받은 구역 칩·구역 버튼이 계속 남는다
func test_partner_tag_dims_when_partner_leaves() -> void:
	screen = _make(0, {"drop_at": 20})
	screen.session._wait_turns = 10
	_steps(1)
	# 272 §4-5: 203 §14가 없앤 동료 칩 자리(벽 줄)에 동료 이름표. 이름을 모르면 "동료"
	assert_true(screen.partner_pill.visible, "협동 판 이름표")
	assert_eq(screen.partner_tag.text(), tr("PARTNER"))
	assert_eq(screen.partner_pill.modulate.a, 1.0)
	assert_ne(screen.map_view.zone_colors(0)["top"], screen.map_view.zone_colors(1)["top"], "구역 색이 다르다")
	_steps(40)
	assert_true(screen.session.is_abandoned(1))
	assert_eq(screen.toast.text_label.text, tr("PARTNER_LEFT"))
	assert_eq(screen.partner_pill.modulate.a, MatchScreen.PARTNER_LEFT_ALPHA, "나가면 이름표가 흐려진다")
	assert_true(screen.action_bar.zone_button.visible, "나간 뒤에도 두 구역 조작이 남는다")
	assert_true(screen.action_bar.zone_chips[1].visible, "동료 구역 칩")


## 272 §4-5: 판 이름표는 동료 닉네임, 혼자 하기에는 없음, 재접속 줄·유닛 띠와 겹치지 않게 숨김
func test_partner_tag_shows_nickname() -> void:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	s.names = [{}, {"a": 0, "n": 0, "num": 482}]
	s.start_fake_coop(0)
	add_child_autofree(s)
	screen = s
	_steps(1)
	assert_eq(s.partner_tag.text(), Nickname.full_text({"a": 0, "n": 0, "num": 482}))
	assert_eq(s.partner_tag.num_label.text, "#0482")
	assert_lt(s.partner_tag.num_label.modulate.a, 1.0, "번호는 흐리게")
	var r := s.partner_pill.get_rect()
	assert_almost_eq(r.get_center().x, 540.0, 1.0, "가운데")
	assert_true(r.position.y >= ViewTransform.MAP_AREA.position.y, "판 위 벽 줄 (HUD 아래)")
	s.hud.set_reconnect_seconds(9)
	s._refresh_partner_tag()
	assert_false(s.partner_pill.visible, "재접속 줄과 겹치지 않게")
	s.hud.set_reconnect_seconds(-1)
	s._refresh_partner_tag()
	assert_true(s.partner_pill.visible)


func test_solo_has_no_partner_tag() -> void:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	s.start()
	add_child_autofree(s)
	assert_null(s.partner_pill)
