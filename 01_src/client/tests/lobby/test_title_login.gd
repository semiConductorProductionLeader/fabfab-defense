extends GutTest
## 구현사항 201 §2: 타이틀 시작 로그인 판

var _pressed: Array = []


func _title() -> TitleScreen:
	var t := TitleScreen.new()
	add_child_autofree(t)
	_pressed = []
	t.start_pressed.connect(func() -> void: _pressed.append("start"))
	t.login_pressed.connect(func(p: String) -> void: _pressed.append(p))
	t.guest_pressed.connect(func() -> void: _pressed.append("guest"))
	t.resume_pressed.connect(func() -> void: _pressed.append("resume"))
	return t


func test_login_hidden_until_shown() -> void:
	var t := _title()
	assert_false(t.login_panel.visible)
	assert_true(t.tap_pill.visible)


func test_show_login_buttons_in_provider_order_then_guest() -> void:
	var t := _title()
	t.show_login(["apple", "google"])
	assert_true(t.login_panel.visible)
	assert_false(t.tap_pill.visible, "터치해서 시작 자리를 숨긴다")
	assert_eq(t.login_buttons.size(), 2)
	assert_eq(t.login_buttons[0].text, tr("LOGIN_APPLE"))
	assert_eq(t.login_buttons[1].text, tr("LOGIN_GOOGLE"))
	assert_eq(t.guest_button.text, tr("LOGIN_GUEST"))
	assert_lt(t.login_buttons[1].position.y, t.guest_button.position.y, "게스트가 맨 아래")
	assert_lt(t.login_buttons[0].position.y, t.login_buttons[1].position.y)
	t.login_buttons[1].pressed.emit()
	t.guest_button.pressed.emit()
	assert_eq(_pressed, ["google", "guest"])


func test_login_buttons_have_brand_logos() -> void:
	var t := _title()
	t.show_login(["apple", "google"])
	assert_true(t.login_buttons[0] is AppleSignInButton, "201 바뀜 1: 애플 HIG 모양")
	var apple: AppleSignInButton = t.login_buttons[0]
	assert_eq(apple.icon_tex.resource_path, "res://assets/sprites/ui/siwa_logo_white.svg", "애플이 준 로고 그림")
	assert_eq(apple.text, tr("LOGIN_APPLE"))
	assert_eq((t.login_buttons[1] as UiButton).icon_tex.resource_path, UiKit.ICON_DIR + "google_logo.png", "구글로 시작에 G 로고")
	var lp := apple.layout_parts()
	assert_gt((lp["icon"] as Rect2).size.x, 0.0, "로고가 글자와 함께 보인다")


## 201 바뀜 1 (애플 HIG custom button): 로고 높이 = 버튼 높이, 글자 43%, 흰 글자·외곽선 없음, 양옆 8% 여백
func test_apple_button_follows_hig_proportions() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		var t := _title()
		t.show_login(["apple", "google"])
		await wait_process_frames(2)
		var b: AppleSignInButton = t.login_buttons[0]
		var p := b.layout_parts()
		var box: Rect2 = p["box"]
		var icon: Rect2 = p["icon"]
		assert_eq(box, Rect2(Vector2.ZERO, b.size), "%s: 젤리 버튼과 같은 칸" % loc)
		assert_eq(b.size, (t.login_buttons[1] as Control).size, "구글 버튼과 같은 크기")
		assert_eq(icon.size.y, box.size.y, "%s: 로고 높이 = 버튼 높이" % loc)
		assert_eq(icon.position.y, box.position.y)
		assert_lte(int(p["font_size"]), roundi(box.size.y * AppleSignInButton.TITLE_RATIO), "%s: 글자 43%% (안 들어가면 그보다 작게)" % loc)
		assert_gte(int(p["font_size"]), roundi(box.size.y * 0.35), "%s: 많이 줄지 않는다" % loc)
		assert_eq(p["text_color"], Color.WHITE)
		assert_eq(p["outline_size"], 0, "외곽선 없음")
		var font := b.get_theme_font(&"font")
		var tw := font.get_string_size(b.atr(b.text), HORIZONTAL_ALIGNMENT_LEFT, -1, p["font_size"]).x
		var right := b.size.x - ((p["text_pos"] as Vector2).x + tw)
		assert_gte(right, b.size.x * AppleSignInButton.SIDE_MARGIN - 1.0, "%s: 오른쪽 여백 8%% 이상" % loc)
		assert_gte(icon.position.x, b.size.x * AppleSignInButton.SIDE_MARGIN - 1.0, "%s: 왼쪽 여백" % loc)
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)


## 좁은 칸(설정 반 줄)이면 칸·로고 높이는 그대로, 글자만 줄여 양옆 8%를 지킨다
func test_apple_button_shrinks_only_title_when_narrow() -> void:
	var holder := Control.new()
	add_child_autofree(holder)
	var b := AppleSignInButton.make(holder, Vector2.ZERO, Vector2(410, 100), "Sign in with Apple", 34)
	var p := b.layout_parts()
	var icon: Rect2 = p["icon"]
	assert_eq(p["box"], Rect2(0, 0, 410, 100), "칸은 그대로 (옆 젤리 버튼과 같은 크기)")
	assert_eq(icon.size.y, 100.0, "로고 높이 = 버튼 높이")
	assert_lt(int(p["font_size"]), roundi(100 * AppleSignInButton.TITLE_RATIO), "안 들어가면 글자만 줄인다")
	var tw := b.get_theme_font(&"font").get_string_size("Sign in with Apple", HORIZONTAL_ALIGNMENT_LEFT, -1, p["font_size"]).x
	assert_lte(icon.size.x + tw, 410 * (1.0 - 2.0 * AppleSignInButton.SIDE_MARGIN) + 0.5, "양옆 8% 여백")
	b.disabled = true
	assert_eq((b.layout_parts()["icon_color"] as Color).a, AppleSignInButton.OFF_ALPHA, "꺼지면 로고·글자만 흐리게")
	b.apple_style = false
	assert_null(b.icon_tex, "보통 버튼으로")
	assert_eq(b.base_font, b.plain_font)


func test_tap_ignored_while_login_open() -> void:
	var t := _title()
	t.show_login(["google"])
	t.tap()
	assert_eq(_pressed, [], "판이 열리면 바탕을 눌러도 시작하지 않는다")


func test_busy_disables_buttons() -> void:
	var t := _title()
	t.show_login(["google"])
	t.set_login_busy(true)
	assert_true(t.login_buttons[0].disabled)
	assert_true(t.guest_button.disabled)
	assert_true(t.busy.is_showing(), "224 §8 공통 로딩")
	assert_true(t.busy.text_label.text.begins_with(tr("BUSY_LOGIN").trim_suffix("…")))
	t.set_login_busy(false)
	assert_false(t.login_buttons[0].disabled)
	assert_false(t.busy.is_showing())


func test_login_busy_close_after_slow() -> void:
	var t := _title()
	t.show_login(["google"])
	t.set_login_busy(true)
	t.advance(BusyOverlay.SLOW_SEC + 0.1)
	assert_eq(t.busy.text_label.text, tr("BUSY_SLOW"))
	assert_true(t.busy.close_button.visible)
	assert_false(t.busy.retry_button.visible, "로그인은 다시 시도 대신 닫기")
	t.busy.close_button.pressed.emit()
	assert_false(t.busy.is_showing())
	assert_false(t.login_buttons[0].disabled, "닫으면 다시 누를 수 있다")


func test_login_panel_follows_tall_screen() -> void:
	var t := _title()
	t.show_login(["google"])
	var y := t.guest_button.get_global_rect().end.y
	t.fit_height(2400)
	assert_almost_eq(t.guest_button.get_global_rect().end.y - y, 480.0, 0.5, "버튼도 아래끝 기준")


func test_login_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		var t := _title()
		t.show_login(["apple", "google"])
		await wait_process_frames(2)
		for b: UiButton in t.login_buttons + [t.guest_button]:
			var lp := b.layout_parts()
			assert_false(lp.has("text_scale_x"), "%s: %s 옆으로 눌림" % [loc, b.text])
			assert_gte(int(lp["font_size"]), 40, "%s: %s 글자가 너무 작음" % [loc, b.text])
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)


## 338 §2-1: 시작 로그인 전이면 "터치해서 시작" 아래 작은 "이어하기" 버튼. 누르면 신호만 (바탕 누름 아님), 판이 열리면 숨김
func test_resume_button_under_tap() -> void:
	var t := _title()
	assert_true(t.resume_button == null or not t.resume_button.visible, "부르기 전엔 없음")
	t.show_resume()
	var b := t.resume_button
	assert_true(b.visible)
	assert_eq(b.text, tr("LOGIN_RESUME"))
	var tap := t.tap_pill.get_global_rect()
	var r := b.get_global_rect()
	assert_gte(r.position.y, tap.end.y, "터치해서 시작 아래")
	assert_lte(r.end.y, t.size.y, "화면 안")
	assert_almost_eq(r.get_center().x, tap.get_center().x, 1.0, "가운데")
	b.pressed.emit()
	assert_eq(_pressed, ["resume"], "시작이 아니라 이어하기")
	t.show_login(["google"])
	assert_false(b.visible, "판이 열리면 숨김")


func test_resume_button_follows_tall_screen() -> void:
	var t := _title()
	t.show_resume()
	var gap := t.resume_button.get_global_rect().position.y - t.tap_pill.get_global_rect().end.y
	t.fit_height(2400)
	assert_almost_eq(t.resume_button.get_global_rect().position.y - t.tap_pill.get_global_rect().end.y, gap, 0.5)
	assert_lte(t.resume_button.get_global_rect().end.y, 2400.0)


func test_resume_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		UiTheme.apply_locale_font(loc)
		var t := _title()
		t.show_resume()
		var b := t.resume_button
		var font := b.get_theme_font("font")
		var fs := b.get_theme_font_size("font_size")
		var w := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		assert_lte(w, b.size.x - 20.0, "%s: %s 폭 %d" % [loc, b.text, w])
	TranslationServer.set_locale(prev)
	UiTheme.apply_locale_font(prev)
