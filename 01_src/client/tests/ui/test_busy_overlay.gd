extends GutTest
## 공통 로딩 표시 (구현사항 224 §8)


func _busy() -> BusyOverlay:
	var b := BusyOverlay.new()
	b.auto_process = false
	add_child_autofree(b)
	return b


func test_show_and_hide() -> void:
	var b := _busy()
	assert_false(b.is_showing())
	b.show_busy(tr("BUSY_PURCHASE"))
	assert_true(b.is_showing())
	assert_true(b.dim_rect.visible)
	assert_eq(b.mouse_filter, Control.MOUSE_FILTER_STOP, "어둡게 깔면 아래 입력을 막는다")
	assert_false(b.retry_button.visible or b.close_button.visible, "처음엔 버튼 없음")
	b.hide_busy()
	assert_false(b.is_showing())


func test_no_dim_passes_input() -> void:
	var b := _busy()
	b.show_busy("x", Callable(), Callable(), false)
	assert_false(b.dim_rect.visible)
	assert_eq(b.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_dots_cycle() -> void:
	var b := _busy()
	b.show_busy("결제 확인 중…")
	assert_eq(b.text_label.text, "결제 확인 중.")
	b.advance(BusyOverlay.DOT_SEC)
	assert_eq(b.text_label.text, "결제 확인 중..")
	b.advance(BusyOverlay.DOT_SEC * 2)
	assert_eq(b.text_label.text, "결제 확인 중.")


func test_slow_after_ten_seconds_shows_buttons() -> void:
	var b := _busy()
	var got := []
	b.show_busy(tr("BUSY_PURCHASE"), func() -> void: got.append("retry"), func() -> void: got.append("close"))
	b.advance(BusyOverlay.SLOW_SEC - 0.5)
	assert_false(b.is_slow())
	assert_false(b.retry_button.visible)
	b.advance(1.0)
	assert_true(b.is_slow())
	assert_eq(b.text_label.text, tr("BUSY_SLOW"))
	assert_true(b.retry_button.visible and b.close_button.visible)
	assert_eq(b.retry_button.text, tr("BUSY_RETRY"))
	assert_eq(b.close_button.text, tr("BUSY_CLOSE"))
	assert_false(b.retry_button.get_rect().intersects(b.close_button.get_rect()), "나란히")
	for c: Button in [b.retry_button, b.close_button]:
		assert_true(Rect2(Vector2.ZERO, b.panel.size).encloses(c.get_rect()), "판 안")
	b.retry_button.pressed.emit()
	assert_eq(got, ["retry"])
	assert_true(b.is_showing(), "다시 시도는 계속 기다린다")
	assert_false(b.is_slow(), "시계는 처음부터")
	b.advance(BusyOverlay.SLOW_SEC)
	b.close_button.pressed.emit()
	assert_eq(got, ["retry", "close"])
	assert_false(b.is_showing())


func test_close_only_is_centered() -> void:
	var b := _busy()
	b.show_busy("x", Callable(), b.hide_busy)
	b.show_retry()
	assert_false(b.retry_button.visible)
	assert_true(b.close_button.visible)
	assert_almost_eq(b.close_button.position.x + b.close_button.size.x / 2.0, b.panel.size.x / 2.0, 1.0)


func test_strings_fit_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	var b := _busy()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for k in ["BUSY_PURCHASE", "BUSY_LOGIN", "BUSY_RESTORE"]:
			b.show_busy(tr(k))
			assert_ne(tr(k), k, "%s %s" % [loc, k])
			assert_lte(b.text_label.get_minimum_size().y, b.text_label.size.y, "%s: %s" % [loc, k])
		b.show_retry()
		assert_ne(b.text_label.text, "BUSY_SLOW")
		assert_lte(b.text_label.get_minimum_size().y, b.text_label.size.y, "%s: slow" % loc)
	TranslationServer.set_locale(prev)


func test_spinner_dots_turn() -> void:
	var s := BusySpinner.new(BusySpinner.SMALL)
	s.auto_process = false
	add_child_autofree(s)
	assert_eq(s.size, Vector2(BusySpinner.SMALL, BusySpinner.SMALL))
	assert_eq(s.lit_dot(), 0)
	s.advance(BusySpinner.DOT_STEP * 3 + 0.01)
	assert_eq(s.lit_dot(), 3)
	s.advance(BusySpinner.DOT_STEP * 5)
	assert_eq(s.lit_dot(), 0, "8개를 돌아 처음으로")
