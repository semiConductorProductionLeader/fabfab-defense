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
	var apple: UiButton = t.login_buttons[0]
	assert_not_null(apple.icon_tex, "애플로 시작에 애플 로고")
	assert_eq(apple.icon_tex.resource_path, UiKit.ICON_DIR + "apple_logo.png")
	assert_eq((t.login_buttons[1] as UiButton).icon_tex.resource_path, UiKit.ICON_DIR + "google_logo.png", "구글로 시작에 G 로고")
	var lp := apple.layout_parts()
	assert_gt((lp["icon"] as Rect2).size.x, 0.0, "로고가 글자와 함께 보인다")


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
