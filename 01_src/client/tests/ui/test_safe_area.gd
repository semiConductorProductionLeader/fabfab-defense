extends GutTest
## 구현사항 199 §6: 안전 영역 (노치·펀치홀·홈 표시줄) — 로비 위 줄·탭 줄, 판 화면을 비킨다

const PATH := "user://test_safe_area_profile.json"
const E := 1788220800

var app: App


func after_each() -> void:
	SafeArea.override_insets = null
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func _lobby() -> LobbyScreen:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return E + 3600, rng)
	c.profile.settings["guide_done"] = true
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app.show_lobby()


## 데스크톱·헤드리스는 안전 영역을 쓰지 않는다 (메뉴 막대·독은 여백이 아님)
func test_insets_zero_off_mobile() -> void:
	SafeArea.override_insets = null
	assert_eq(SafeArea.insets(), Vector2.ZERO)
	SafeArea.override_insets = Vector2(90, 30)
	assert_eq(SafeArea.insets(), Vector2(90, 30), "테스트·캡처 값")


## 화면 px 안전 영역 → 가상 px (폭 1080 맞춤), 이상한 값은 0
func test_insets_from_rect() -> void:
	# 1440×3200 화면, 위 120·아래 60 → ×0.75
	assert_eq(SafeArea.insets_from(Rect2i(0, 120, 1440, 3020), Vector2i(0, 0), Vector2i(1440, 3200)), Vector2(90, 45))
	assert_eq(SafeArea.insets_from(Rect2i(0, 0, 1440, 3200), Vector2i(0, 0), Vector2i(1440, 3200)), Vector2.ZERO)
	assert_eq(SafeArea.insets_from(Rect2i(), Vector2i(0, 0), Vector2i(1440, 3200)), Vector2.ZERO, "빈 영역")
	assert_eq(SafeArea.insets_from(Rect2i(0, 120, 1440, 3020), Vector2i(0, 0), Vector2i(0, 0)), Vector2.ZERO, "창 크기 0")
	# 9:16보다 넓은 창(아이패드 1668×2388)은 높이 배율 1920/2388 (keep_width 좌우 여백, 최종 리뷰 I1)
	var k := 1920.0 / 2388.0
	assert_eq(SafeArea.insets_from(Rect2i(0, 48, 1668, 2300), Vector2i(0, 0), Vector2i(1668, 2388)), Vector2(ceilf(48 * k), ceilf(40 * k)))
	# 창이 화면 안에서 옮겨져 있으면 창 기준
	assert_eq(SafeArea.insets_from(Rect2i(0, 120, 1080, 1800), Vector2i(0, 100), Vector2i(1080, 1820)), Vector2(ceilf(20 * 1920.0 / 1820.0), 0), "1080×1820은 9:16보다 넓어 높이 배율")


## 로비: 위 줄·탭 내용은 top만큼 내려가고 탭 줄은 bottom만큼 올라간다. 배경은 화면 전체
func test_lobby_fit_with_insets() -> void:
	var l := _lobby()
	l.fit_height(2400, 120, 60)
	assert_eq(l.top_bar.position.y, 120.0)
	for c in l.currency_chips:
		assert_gte(c.global_position.y - l.global_position.y, 120.0)
	for t in l.tabs:
		assert_eq(t.position.y, 260.0)
		assert_eq(t.size.y, 2400.0 - 340.0 - 180.0)
	assert_eq(l.tab_card.position.y, 260.0)
	assert_eq(l.tab_card.size.y, 2400.0 - 340.0 - 180.0)
	for b in l.tab_buttons:
		assert_eq(b.position.y, 2400.0 - 190.0 - 60.0)
	assert_eq(l._tab_bar_panel.position.y + l._tab_bar_panel.size.y, 2400.0, "탭 줄 판은 화면 아래 끝까지")
	assert_eq(l._tab_bar_panel.position.y, 2400.0 - 200.0 - 60.0)
	assert_eq(l._bg.position.y, 0.0)
	assert_eq(l._bg.size.y, 2400.0)
	var mail := l.battle_tab.mail_button.global_position.y - l.global_position.y
	assert_gte(mail, 120.0 + 140.0, "우편 버튼은 위 줄 아래")
	l.fit_height(1920)
	assert_eq(l.top_bar.position.y, 0.0, "여백 0이면 전과 같음")
	assert_eq(l.tabs[0].position.y, 140.0)
	assert_eq(l.tab_buttons[0].position.y, 1730.0)


## 16:9 + 위 여백: 전투 탭 무대·시작 버튼이 겹치지 않는다
func test_battle_tab_short_with_notch() -> void:
	var l := _lobby()
	l.fit_height(1920, 110, 0)
	var b := l.battle_tab
	assert_lt(b.hero.position.y + b.hero.size.y, b.solo_button.position.y + 1.0)
	assert_gte(b.hero.position.y, 0.0)
	assert_lte(b.friend_button.position.y + b.friend_button.size.y, b.size.y, "아래 줄이 탭 안")
	assert_lte(l.toast.position.y + l.toast.size.y, l.tab_buttons[0].position.y, "토스트는 탭 줄 위")


## App: 로비에 여백을 넘기고, 판은 안전 영역 안 가운데 (모자라면 줄임)
func test_app_places_screens_in_safe_area() -> void:
	SafeArea.override_insets = Vector2(120, 60)
	var l := _lobby()
	app.fit_screen(Vector2(1080, 2400))
	assert_eq(l.top_bar.position.y, 120.0)
	assert_eq(l.size.y, 2400.0)
	l.battle_tab.solo_button.pressed.emit()
	var m := app.current as MatchScreen
	assert_not_null(m)
	assert_eq(m.scale, Vector2.ONE)
	assert_eq(m.position, Vector2(0, 120.0), "203 §12: 판을 안전 영역 높이로 펴서 위 여백에 붙인다")
	assert_eq(m.screen_h, 2400.0 - 180.0)
	SafeArea.override_insets = Vector2(100, 0)
	app.fit_screen(Vector2(1080, 1920))
	var s := (1920.0 - 100.0) / 1920.0
	assert_almost_eq(m.scale.x, s, 0.0001)
	assert_almost_eq(m.scale.y, s, 0.0001)
	assert_eq(m.position.y, 100.0)
	assert_almost_eq(m.position.x, (1080.0 - 1080.0 * s) / 2.0, 0.01, "가로 가운데")
	assert_eq(m.screen_h, 1920.0, "모자라면 1920 그대로 줄인다")
	assert_eq(m.tile_h, ViewTransform.TILE_H)
	SafeArea.override_insets = null
	app.fit_screen(Vector2(1080, 2424))
	assert_eq(m.scale, Vector2.ONE)
	assert_eq(m.position, Vector2(0, 0), "여백 0이면 화면 끝에 붙는다 (203 §12, 전 가운데 252)")
	assert_eq(m.screen_h, 2424.0)
	assert_eq(m.tile_h, ViewTransform.TILE_H_MAX)


## 203 §12: 아이폰 13 mini (1080×2340, 위 150·아래 100) — 판이 안전 영역을 채우고 칸이 커진다
func test_app_match_fills_mini() -> void:
	SafeArea.override_insets = Vector2(150, 100)
	var l := _lobby()
	app.fit_screen(Vector2(1080, 2340))
	l.battle_tab.solo_button.pressed.emit()
	var m := app.current as MatchScreen
	assert_eq(m.scale, Vector2.ONE)
	assert_eq(m.position, Vector2(0, 150))
	assert_eq(m.screen_h, 2090.0)
	assert_eq(m.tile_h, 126.0, "108 + floor(170 / 9)")
	assert_eq(m.vt.tile_h, 126.0)
	assert_lte(m.wave_track.position.y + m.wave_track.size.y, m.screen_h, "진행 줄이 아래 여백 위")
	assert_gte(m.dock.position.y + m.dock.size.y, 2340.0 - 150.0, "받침이 홈 표시줄 여백까지")
	assert_lte(m.hud.bg_panel.position.y, -150.0, "HUD 바탕이 노치 여백까지")


## 여백이 늦게 들어오면 (안드로이드 첫 프레임) 다시 배치한다 (최종 리뷰 I2)
func test_app_rechecks_late_insets() -> void:
	var l := _lobby()
	app.fit_screen(Vector2(1080, 2400))
	assert_eq(l.top_bar.position.y, 0.0)
	SafeArea.override_insets = Vector2(96, 0)
	app.recheck_insets()
	assert_eq(l.top_bar.position.y, 96.0)


## 판이 줄어도 판 입력(로컬 좌표)이 같은 칸으로 간다
func test_scaled_match_input_maps_to_local() -> void:
	SafeArea.override_insets = Vector2(100, 0)
	var l := _lobby()
	app.fit_screen(Vector2(1080, 1920))
	l.battle_tab.solo_button.pressed.emit()
	var m := app.current as MatchScreen
	assert_lt(m.scale.x, 1.0)
	var local := Vector2(540, 1200)
	var screen_pt: Vector2 = m.get_global_transform() * local
	assert_almost_eq(m.get_global_transform().affine_inverse() * screen_pt, local, Vector2(0.01, 0.01))
	assert_true(m.get_global_rect().has_point(screen_pt), "줄인 판 안")
