extends GutTest
## 구현사항 41 §3: 스플래시 (회사 로고 → 엔진 로고), 시간은 step으로 넣는다

var s: SplashScreen
var _done := 0


func before_each() -> void:
	_done = 0
	s = SplashScreen.new()
	s.auto_process = false
	s.finished.connect(func() -> void: _done += 1)
	add_child_autofree(s)


func test_logo_order() -> void:
	assert_eq(SplashScreen.LOGOS.size(), 2)
	assert_string_contains(SplashScreen.LOGOS[0]["path"], "factoryjam")
	assert_string_contains(SplashScreen.LOGOS[1]["path"], "godot_logo")
	assert_eq(s.logo_index, 0)
	assert_eq(s.logo.texture.resource_path, SplashScreen.LOGOS[0]["path"])


func test_alpha_curve() -> void:
	assert_almost_eq(s.logo.modulate.a, 0.0, 0.01)
	s.step(0.2)
	assert_almost_eq(s.logo.modulate.a, 0.5, 0.01)
	s.step(0.8)
	assert_almost_eq(s.logo.modulate.a, 1.0, 0.01)
	s.step(0.8)
	assert_almost_eq(s.logo.modulate.a, 0.5, 0.01)


func test_next_logo_then_finished_once() -> void:
	s.step(1.0)
	s.step(1.0)
	assert_eq(s.logo_index, 1)
	assert_eq(s.logo.texture.resource_path, SplashScreen.LOGOS[1]["path"])
	assert_eq(_done, 0)
	s.step(2.0)
	assert_eq(_done, 1)
	s.step(5.0)
	assert_eq(_done, 1)


func test_skip() -> void:
	s.skip()
	assert_eq(s.logo_index, 1)
	assert_eq(_done, 0)
	s.skip()
	assert_eq(_done, 1)
	s.skip()
	assert_eq(_done, 1)


func test_tap_skips() -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	s._gui_input(up)
	assert_eq(s.logo_index, 1)


func test_missing_textures_are_skipped() -> void:
	var t: SplashScreen = autofree(SplashScreen.new([{"path": "res://nope.png", "scale": 3.0}, SplashScreen.LOGOS[1]]))
	t.auto_process = false
	assert_eq(t.logo_index, 1)
	var none: SplashScreen = autofree(SplashScreen.new([{"path": "res://nope.png", "scale": 3.0}]))
	none.auto_process = false
	var hits := [0]
	none.finished.connect(func() -> void: hits[0] += 1)
	none.step(0.01)
	assert_eq(hits[0], 1)


func test_fit_height_centers_logo() -> void:
	var y0 := s.logo.position.y + s.logo.size.y / 2
	s.fit_height(2400)
	assert_eq(s.size.y, 2400.0)
	assert_almost_eq(s.logo.position.y + s.logo.size.y / 2, 1200.0, 1.0)
	assert_almost_eq(y0, 960.0, 1.0)


func test_tick_caps_big_delta() -> void:
	s.tick(5.0)
	assert_eq(s.logo_index, 0, "느린 첫 프레임이 회사 로고를 건너뛰지 않는다")
	assert_almost_eq(s.logo.modulate.a, 0.25, 0.01)
	assert_eq(_done, 0)
