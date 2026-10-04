extends GutTest
## 구현사항 15 §4·§5·§7: 로비 탭·오버레이 연기 테스트

const PATH := "user://test_lobby_profile.json"
const E := 1788220800

var app: App
var _now := E + 3600


func before_each() -> void:
	_now = E + 3600
	TranslationServer.set_locale("ko")


func after_each() -> void:
	await wait_process_frames(2)
	for f in [PATH, PATH + ".tmp", PATH + ".corrupt"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


func after_all() -> void:
	TranslationServer.set_locale("en")


func _lobby() -> LobbyScreen:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	c.setup(LocalMetaStore.new(PATH), func() -> int: return _now, rng)
	app = App.new()
	app.ctx = c
	app.auto_boot = false
	app.auto_process = false
	# 기존 흐름은 타이틀부터 (스플래시는 41 테스트가 따로 본다)
	app.splash_enabled = false
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app.show_lobby()


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


func _lobby_now() -> LobbyScreen:
	return app.current as LobbyScreen


func _color(p: Panel) -> Color:
	var sb := p.get_theme_stylebox("panel")
	return sb.modulate_color if sb is StyleBoxTexture else sb.bg_color


## 199 §2: 재화 알약 — 어두운 금속판, 아이콘 96이 알약 왼쪽·위아래로 튀어나옴, 글자 오른쪽 정렬 (61 §3·191 §2를 바꿈)
func test_currency_chips() -> void:
	var l := _lobby()
	assert_eq(l.currency_chips.size(), LobbyModel.CURRENCIES.size())
	for i in l.currency_chips.size():
		var chip := l.currency_chips[i]
		var sb := chip.get_theme_stylebox("panel")
		assert_true(sb is StyleBoxFlat, "코드로 그린 알약 %d" % i)
		assert_lt((sb as StyleBoxFlat).bg_color.get_luminance(), 0.3, "어두운 바탕 %d" % i)
		assert_eq(chip.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(chip.size, Vector2(LobbyScreen.GROUP_W[i] - LobbyScreen.PILL_X, LobbyScreen.PILL_H))
		var ic := l.currency_icons[i]
		assert_eq(ic.get_parent(), chip)
		assert_not_null(ic.texture, "재화 아이콘 %d" % i)
		assert_eq(ic.size, Vector2(96, 96), "199 §2-1: 아이콘 96 (32의 3배)")
		assert_lt(ic.position.x, 0.0, "왼쪽으로 튀어나옴")
		assert_lt(ic.position.y, 0.0, "위로 튀어나옴")
		assert_gt(ic.get_rect().end.y, chip.size.y, "아래로 튀어나옴")
		var lb := l.currency_labels[i]
		assert_eq(lb.get_parent(), chip)
		assert_true(Rect2(Vector2.ZERO, chip.size).encloses(lb.get_rect()), "글자 알약 안 %d" % i)
		assert_true(lb.position.x >= ic.get_rect().end.x, "글자는 아이콘 오른쪽")
		assert_eq(lb.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "오른쪽 정렬")
		assert_eq(lb.theme_type_variation, &"ButtonLabel", "흰 글자 + 굵은 외곽선 (159 §4)")


## 199 §2: 위 줄 뒤 가로 띠가 없다 — 알약·톱니가 따로 떠 있다
func test_top_bar_has_no_band() -> void:
	var l := _lobby()
	for n in l.top_bar.get_children():
		assert_false(n is Panel and (n as Panel).size.x >= 1000.0, "띠 없음: %s" % n)
	for n in l.get_children():
		if n is Panel and n != l.tab_card and n != l._tab_bar_panel:
			assert_false((n as Panel).position.y < 140.0 and (n as Panel).size.x >= 1000.0, "로비 위 띠 없음: %s" % n)


## 61 §3·199 §2-1: 묶음·설정 버튼이 겹치지 않고 1080×140 안, 설정은 톱니 아이콘 버튼
func test_top_bar_layout_and_settings_icon() -> void:
	var l := _lobby()
	var rects: Array[Rect2] = []
	for i in l.currency_chips.size():
		var c := l.currency_chips[i]
		var ic := l.currency_icons[i]
		var r := c.get_rect().merge(Rect2(c.position + ic.position, ic.size))
		var kind: String = LobbyModel.CURRENCIES[i]
		if l.plus_badges.has(kind):
			var pb: Control = l.plus_badges[kind]
			r = r.merge(Rect2(c.position + pb.position, pb.size))  # "+"까지 (최종 리뷰 m5)
		rects.append(r)
	rects.append(l.settings_button.get_rect())
	for a in rects.size():
		assert_true(Rect2(0, 0, 1080, 140).encloses(rects[a]), "%d %s" % [a, rects[a]])
		for b in range(a + 1, rects.size()):
			assert_false(rects[a].intersects(rects[b]), "%d-%d" % [a, b])
	var s := l.settings_button as UiButton
	assert_not_null(s)
	assert_eq(s.get_parent(), l.top_bar)
	assert_eq(s.icon_tex, UiKit.icon("gear"))
	assert_eq(s.icon_layout, UiButton.ICON_ONLY)
	assert_eq(s.text, "")
	assert_eq(s.tooltip_text, tr("SETTINGS_SHORT"))


## 61 §3: 아이콘이 있으면 숫자만
func test_currency_labels_amount_only() -> void:
	var l := _lobby()
	var cur := LobbyModel.currency(l.ctx.profile, l.ctx.wafer_count())
	for i in cur.size():
		if cur[i]["kind"] == "wafers":
			assert_eq(l.currency_labels[i].text, WaferOverlay.count_text(l.ctx), "웨이퍼는 n/최대")
		else:
			assert_eq(l.currency_labels[i].text, LobbyModel.short_amount(cur[i]["amount"]), "191 §2-1")


func _group_rect(l: LobbyScreen, i: int) -> Rect2:
	var c := l.currency_chips[i]
	return Rect2(c.position.x - LobbyScreen.PILL_X, LobbyScreen.GROUP_Y, LobbyScreen.GROUP_W[i], LobbyScreen.GROUP_H)


## 191 §2-2·199 §2-3: 다이아 묶음을 누르면 상점 탭 다이아 칸, 알약 오른쪽 아래 젤리 "+"
func test_diamond_chip_opens_shop_diamonds() -> void:
	var l := _lobby()
	var i := LobbyModel.CURRENCIES.find("diamonds")
	var chip := l.currency_chips[i]
	var b: Button = l.diamond_chip_button
	assert_not_null(b)
	assert_eq(b.get_rect(), _group_rect(l, i), "묶음 전체")
	var plus: Control = l.diamond_plus
	assert_not_null(plus)
	assert_eq(plus, l.plus_badges["diamonds"])
	assert_eq(plus.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var pr := Rect2(plus.global_position - l.top_bar.global_position, plus.size)
	assert_gt(pr.get_center().x, chip.get_rect().get_center().x, "+ 는 오른쪽")
	assert_gt(pr.get_center().y, chip.get_rect().get_center().y, "+ 는 아래쪽")
	assert_lte(pr.end.x, chip.get_rect().end.x + LobbyScreen.GROUP_GAP, "묶음 틈 안")
	var next := l.currency_chips[i + 1]
	assert_false(pr.intersects(Rect2(next.position + l.currency_icons[i + 1].position, l.currency_icons[i + 1].size)), "다음 아이콘과 겹치지 않음")
	# "+"는 글자가 아니라 막대 두 개, 동그라미 한가운데 (글꼴 높이로 치우치지 않게)
	assert_eq(l.diamond_plus_bars.size(), 2)
	for bar: Control in l.diamond_plus_bars:
		assert_true(plus.is_ancestor_of(bar))
		var c: Vector2 = bar.global_position - plus.global_position + bar.size / 2.0
		assert_almost_eq(c, plus.size / 2.0, Vector2(0.01, 0.01), "막대가 원 가운데")
	await wait_process_frames(2)
	b.pressed.emit()
	await wait_process_frames(2)
	assert_eq(l.tab, LobbyScreen.TAB_SHOP)
	var ribbon: Control = l.shop_tab.section_ribbons["SHOP_DIAMONDS"]
	var y: float = ribbon.position.y - l.shop_tab.scroll.scroll_vertical
	assert_gte(y, 0.0, "다이아 리본이 보인다")
	assert_lte(y + ribbon.size.y, l.shop_tab.scroll.size.y)
	assert_gt(l.shop_tab.scroll.scroll_vertical, 0, "아래로 옮겼다")


## 199 §2-3·§2-4: "+"는 다이아·웨이퍼만, 웨이퍼 묶음 → 웨이퍼 창
func test_wafer_plus_opens_wafer_overlay() -> void:
	var l := _lobby()
	assert_eq(l.plus_badges.keys().size(), 2)
	assert_true(l.plus_badges.has("diamonds"))
	assert_true(l.plus_badges.has("wafers"))
	assert_eq(l.wafer_plus, l.plus_badges["wafers"])
	var i := LobbyModel.CURRENCIES.find("wafers")
	assert_eq(l.wafer_chip_button.get_rect(), _group_rect(l, i))
	var chip := l.currency_chips[i]
	var pr := Rect2(l.wafer_plus.global_position - l.top_bar.global_position, l.wafer_plus.size)
	assert_gt(pr.get_center().x, chip.get_rect().get_center().x)
	assert_false(pr.intersects(l.settings_button.get_rect()), "톱니와 겹치지 않음")
	# "+" 있는 알약은 글자 오른쪽 여백이 넓다 (199 §2-1)
	var lb := l.currency_labels[i]
	assert_lte(lb.position.x + lb.size.x, chip.size.x - LobbyScreen.PLUS_PAD + 0.01)
	l.wafer_chip_button.pressed.emit()
	assert_true(l.wafer_overlay.visible)


## 199 §2-4: 누르는 동안 알약이 0.94배, 떼면 1
func test_currency_press_squish() -> void:
	var l := _lobby()
	var i := LobbyModel.CURRENCIES.find("diamonds")
	var chip := l.currency_chips[i]
	l.diamond_chip_button.button_down.emit()
	assert_almost_eq(chip.scale.x, LobbyScreen.PRESS_SCALE, 0.001)
	assert_eq(chip.pivot_offset, chip.size / 2.0, "가운데 기준")
	l.diamond_chip_button.button_up.emit()
	assert_almost_eq(chip.scale.x, 1.0, 0.001)


## 61 §3: 9,999,999가 세 언어 모두 칸 안
func test_currency_labels_fit_big_amount() -> void:
	var l := _lobby()
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for i in LobbyModel.CURRENCIES.size():
			var lb := l.currency_labels[i]
			l._set_currency(i, "x", 9999999)  # 105 §2: 큰 수는 줄여서 맞춘다
			assert_lte(lb.get_minimum_size().x, lb.size.x, "%s: %d" % [loc, i])
	TranslationServer.set_locale(prev)


## 61 §3: 아이콘이 없으면 이름도 (에셋 누락), 칸 안
func test_currency_label_without_icon_keeps_name() -> void:
	var l := _lobby()
	l.currency_icons[1].texture = null
	l.refresh()
	var cur := LobbyModel.currency(l.ctx.profile, l.ctx.wafer_count())
	var lb := l.currency_labels[1]
	assert_string_contains(lb.text, tr("CUR_" + String(cur[1]["kind"]).to_upper()))
	assert_string_contains(lb.text, str(cur[1]["amount"]))
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for i in LobbyModel.CURRENCIES.size():
			l.currency_icons[i].texture = null
		l.refresh()
		for i in LobbyModel.CURRENCIES.size():
			var t := l.currency_labels[i]
			t.text = "%s\n%d" % [tr("CUR_" + String(LobbyModel.CURRENCIES[i]).to_upper()), 9999999]
			assert_lte(t.get_minimum_size().x, t.size.x, "%s: %s" % [loc, t.text])
			assert_true(Rect2(Vector2.ZERO, l.currency_chips[i].size).encloses(t.get_rect()), "%s: %s 칩 %s fs %d min %s" % [loc, t.get_rect(), l.currency_chips[i].size, t.get_theme_font_size("font_size"), t.get_minimum_size()])
	TranslationServer.set_locale(prev)


## 157 §2-2: 탭은 글자 없이 아이콘만 (61 §4를 바꿈). 이름은 tooltip_text
func test_tab_buttons_icon_only() -> void:
	var l := _lobby()
	assert_eq(l.tab_icons.size(), LobbyScreen.TAB_KEYS.size())
	for i in l.tab_buttons.size():
		var b := l.tab_buttons[i] as UiButton
		assert_not_null(b)
		assert_eq(b.text, "", "글자 없음 %d" % i)
		assert_null(b.icon_tex, "UiButton 아이콘은 쓰지 않음 %d" % i)
		assert_eq(b.tooltip_text, tr(LobbyScreen.TAB_KEYS[i]))
		assert_eq(b.accessibility_name, tr(LobbyScreen.TAB_KEYS[i]), "화면 읽기 이름 %d" % i)
		var ic := l.tab_icons[i]
		assert_eq(ic.get_parent(), b, "아이콘은 버튼 자식 %d" % i)
		assert_eq(ic.texture, UiKit.icon(LobbyScreen.TAB_ICONS[i]))
		assert_eq(ic.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(ic.mouse_filter, Control.MOUSE_FILTER_IGNORE)


## 157 §2-3: 고른 탭 160 (버튼 위로 나옴), 나머지 128 (버튼 안), 가로 가운데·정수 자리
func test_tab_icon_sizes() -> void:
	var l := _lobby()
	for i in l.tab_icons.size():
		var ic := l.tab_icons[i]
		var b := l.tab_buttons[i]
		var r := Rect2(ic.position, ic.size)
		var want := LobbyScreen.TAB_ICON_SELECTED_PX if i == LobbyScreen.TAB_BATTLE else LobbyScreen.TAB_ICON_PX
		assert_eq(ic.size, Vector2(want, want), "크기 %d" % i)
		assert_eq(int(want) % UiButton.ICON_UNIT, 0, "32 정수배")
		assert_eq(r.get_center().x, b.size.x / 2.0, "가로 가운데 %d" % i)
		assert_eq(ic.position, ic.position.floor(), "정수 자리 %d" % i)
		if i == LobbyScreen.TAB_BATTLE:
			assert_eq(ic.position.y, -float(LobbyScreen.TAB_ICON_LIFT), "버튼 위로 나옴")
			assert_lt(r.end.y, b.size.y, "아랫변은 버튼 안")
		else:
			assert_true(Rect2(Vector2.ZERO, b.size).encloses(r), "버튼 안 %d" % i)
	assert_eq(LobbyScreen.TAB_ICON_PX, 128)
	assert_eq(LobbyScreen.TAB_ICON_SELECTED_PX, 160)
	assert_lt(LobbyScreen.TAB_ICON_SELECTED_PX, int(l.tab_buttons[0].size.x) - 64, "옆 탭과 떨어짐")


## 157 §2-3 (최종 리뷰 M1): 누르는 동안 안 고른 탭 아이콘이 PRESS_SHIFT 내려가고, 떼면 돌아온다
func test_tab_icon_sinks_while_held() -> void:
	var l := _lobby()
	var b := l.tab_buttons[LobbyScreen.TAB_SHOP]
	var y0 := l.tab_icons[LobbyScreen.TAB_SHOP].position.y
	b.button_down.emit()
	assert_eq(l.tab_icons[LobbyScreen.TAB_SHOP].position.y, y0 + UiTheme.PRESS_SHIFT)
	b.button_up.emit()
	assert_eq(l.tab_icons[LobbyScreen.TAB_SHOP].position.y, y0)
	var sel_y := l.tab_icons[LobbyScreen.TAB_BATTLE].position.y
	l.tab_buttons[LobbyScreen.TAB_BATTLE].button_down.emit()
	assert_eq(l.tab_icons[LobbyScreen.TAB_BATTLE].position.y, sel_y, "고른 탭은 그대로 (튀어나온 자리)")
	l.tab_buttons[LobbyScreen.TAB_BATTLE].button_up.emit()


## 157 §2-4: 고른 탭이 바뀌면 아이콘이 따라가고 새 탭만 튕긴다
func test_tab_icon_follows_selection() -> void:
	var l := _lobby()
	await wait_process_frames(1)
	l.tab_buttons[LobbyScreen.TAB_UNITS].pressed.emit()
	assert_eq(l.tab_icons[LobbyScreen.TAB_UNITS].size.x, float(LobbyScreen.TAB_ICON_SELECTED_PX))
	assert_eq(l.tab_icons[LobbyScreen.TAB_BATTLE].size.x, float(LobbyScreen.TAB_ICON_PX))
	assert_lt(l.tab_icons[LobbyScreen.TAB_UNITS].scale.x, 1.0, "새로 고른 탭은 튕김으로 시작")
	assert_eq(l.tab_icons[LobbyScreen.TAB_BATTLE].scale, Vector2.ONE, "고름이 풀린 탭은 크기 1")
	await wait_seconds(LobbyScreen.TAB_BOUNCE_TIME + 0.25)
	assert_eq(l.tab_icons[LobbyScreen.TAB_UNITS].scale, Vector2.ONE, "튕김이 끝나면 1")
	# 실제 토글처럼: 켜진 탭을 다시 누르면 먼저 꺼지고 pressed가 온다
	l.tab_buttons[LobbyScreen.TAB_UNITS].set_pressed_no_signal(false)
	l.tab_buttons[LobbyScreen.TAB_UNITS].pressed.emit()
	assert_eq(l.tab_icons[LobbyScreen.TAB_UNITS].scale, Vector2.ONE, "같은 탭 다시 → 튕기지 않음")
	assert_true(l.tab_buttons[LobbyScreen.TAB_UNITS].button_pressed, "같은 탭을 다시 눌러도 고른 채")


## 61 §5·65 §2: 모드 버튼 아이콘 — 혼자 버튼만 아이콘 위
func test_mode_buttons_have_icons() -> void:
	var b := _lobby().battle_tab
	var names := ["mode_solo", "mode_random", "mode_friend"]
	var btns := [b.solo_button, b.random_button, b.friend_button]
	for k in 3:
		var u := btns[k] as UiButton
		assert_not_null(u)
		assert_eq(u.icon_tex, UiKit.icon(names[k]))
	assert_eq((b.solo_button as UiButton).icon_layout, UiButton.ICON_TOP)
	assert_eq((b.random_button as UiButton).icon_layout, UiButton.ICON_LEFT)
	assert_eq((b.friend_button as UiButton).icon_layout, UiButton.ICON_LEFT)
	# 105 §4: 여백 있는 혼자 아이콘을 3배(96)로, 아이콘·글자가 버튼 안
	var solo := b.solo_button as UiButton
	var p := solo.layout_parts()
	assert_eq(p["icon"].size, Vector2(96, 96))
	var inner := Rect2(Vector2.ZERO, solo.size)
	assert_true(inner.encloses(p["icon"]), "아이콘이 버튼 안 %s" % p["icon"])
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		solo.text = tr("MODE_SOLO")
		p = solo.layout_parts()
		var f := solo.get_theme_font(&"font")
		assert_lte(p["text_pos"].y + f.get_descent(p["font_size"]), solo.size.y, "%s 글자가 버튼 안" % loc)
		assert_gte(p["text_pos"].y - f.get_ascent(p["font_size"]), p["icon"].end.y, "%s 글자가 아이콘 아래" % loc)
	TranslationServer.set_locale("ko")


func test_tab_switching() -> void:
	var l := _lobby()
	assert_eq(l.tab, LobbyScreen.TAB_BATTLE)
	assert_true(l.tabs[LobbyScreen.TAB_BATTLE].visible)
	l.tab_buttons[LobbyScreen.TAB_UNITS].pressed.emit()
	assert_eq(l.tab, LobbyScreen.TAB_UNITS)
	assert_true(l.units_tab.visible)
	assert_false(l.battle_tab.visible)
	assert_true(l.tab_buttons[LobbyScreen.TAB_UNITS].button_pressed)
	assert_false(l.tab_buttons[LobbyScreen.TAB_BATTLE].button_pressed)
	l.tab_buttons[LobbyScreen.TAB_SHOP].pressed.emit()
	assert_true(l.tabs[LobbyScreen.TAB_SHOP].visible)
	assert_false(l.units_tab.visible)


func test_unit_detail_upgrade() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.gold = 10000
	p.cards["silicon"] = 10
	app.ctx.save()
	l.select_tab(LobbyScreen.TAB_UNITS)
	assert_true(l.units_tab.unit_buttons.has("silicon"))
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	var d := l.unit_detail
	assert_true(d.visible)
	assert_false(d.upgrade_button.disabled)
	var c := UnitUpgrade.cost(app.ctx.meta, app.ctx.defs.unit_by_id["silicon"], 1)
	d.upgrade_button.pressed.emit()
	assert_eq(p.unit_level("silicon"), 2)
	assert_eq(p.gold, 10000 - c["gold"])
	assert_eq(p.card_count("silicon"), 10 - c["cards"])
	assert_eq(_saved().unit_level("silicon"), 2, "저장됨")
	assert_string_contains(d.level_label.text, "2/20")
	assert_eq(l.currency_labels[0].text, LobbyModel.short_amount(p.gold), "재화 줄 갱신 (191 §2-1)")


## 193 §2: 유닛 상세 비용은 알약 두 개 — 골드·카드(전설은 코어), 모자라면 빨강, 최대 레벨이면 숨김
func test_unit_detail_cost_pills() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.gold = 10000
	p.cards["silicon"] = 1
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	var d := l.unit_detail
	var c := UnitUpgrade.cost(app.ctx.meta, app.ctx.defs.unit_by_id["silicon"], 1)
	var gold: CostPill = d.cost_pills[0]
	var card: CostPill = d.cost_pills[1]
	assert_true(gold.visible and card.visible)
	assert_eq(gold.icon_rect.texture, UiKit.icon("cur_gold"))
	assert_eq(gold.label.text, "%s / %s" % [LobbyModel.short_amount(c["gold"]), LobbyModel.short_amount(10000)])
	assert_false(gold.short)
	assert_eq(card.icon_rect.texture, UiKit.icon("card"))
	assert_eq(card.short, c["cards"] > 1, "카드 모자람")
	for pill: CostPill in d.cost_pills:
		assert_true(Rect2(Vector2.ZERO, d.panel.size).encloses(Rect2(pill.position, pill.size)), "창 안")
	var legend := ""
	for u in app.ctx.defs.units:
		if u.grade == SimConst.Grade.LEGENDARY:
			legend = u.id
			break
	d.show_unit(legend)
	assert_eq((d.cost_pills[1] as CostPill).icon_rect.texture, UiKit.icon("card"), "293 §5: 전설도 카드")
	# 전설 카드가 모자라면 강화(카드 부족)와 코어로 채우기가 나란히, 둘 다 창 안·안 겹침
	assert_true(d.fill_button.visible)
	assert_eq(d.upgrade_button.text, tr("NOT_ENOUGH_CARDS"))
	assert_false(d.upgrade_button.get_rect().intersects(d.fill_button.get_rect()))
	assert_true(Rect2(Vector2.ZERO, d.panel.size).encloses(d.fill_button.get_rect()))
	p.cores = 0
	app.ctx.save()
	d.show_unit(legend)
	assert_true(d.fill_button.disabled)
	assert_eq(d.fill_button.text, tr("FILL_NEED_CORES_ONE").format({"n": 1}), "모자라면 필요한 코어 수")
	p.cores = 10
	app.ctx.save()
	d.show_unit(legend)
	assert_false(d.fill_button.disabled)
	assert_eq(d.fill_button.text, tr("UPGRADE_FILL_ONE").format({"n": 1}))
	var lv0 := p.unit_level(legend)
	# 답을 기다리는 중이면 두 버튼 모두 막히고 눌러도 아무것도 안 한다 (리뷰: 두 번 누름)
	d.busy = true
	d.refresh()
	assert_true(d.fill_button.disabled and d.upgrade_button.disabled)
	d.fill_button.pressed.emit()
	assert_eq(p.unit_level(legend), lv0, "기다리는 중 누름은 무시")
	d.busy = false
	d.refresh()
	d.fill_button.pressed.emit()
	assert_false(d.busy, "답이 오면 풀림")
	assert_eq([p.unit_level(legend), p.cores], [lv0 + 1, 9], "코어 1개로 채워 Lv2")
	# 본 값과 지금 값이 다르면 PRICE_CHANGED → 알림, 아무것도 안 바뀜
	var got := []
	app.ctx.upgrade_unit(legend, func(ok: bool, res: Dictionary) -> void: got.append([ok, res.get("code")]), true, 999)
	assert_eq(got, [[false, "PRICE_CHANGED"]])
	assert_eq([p.unit_level(legend), p.cores], [lv0 + 1, 9])
	var notes := []
	d.notice.connect(func(t: String) -> void: notes.append(t))
	d._on_done(false, {"code": "PRICE_CHANGED"})
	assert_eq(notes, [tr("PRICE_CHANGED")])
	p.cards[legend] = 99
	app.ctx.save()
	d.show_unit(legend)
	assert_false(d.fill_button.visible, "카드가 넉넉하면 채우기 없음")
	p.unit_levels["silicon"] = app.ctx.meta.unit_levels()["max_level"]
	d.show_unit("silicon")
	assert_false(gold.visible or card.visible, "최대 레벨이면 숨김")


## 193 §3 최종 리뷰 I-1: 낮은 레벨에서도 채움이 둥근 막대 밖으로 나가지 않게 (최소 폭 = 막대 높이)
func test_facility_level_fill_min_width() -> void:
	var l := _lobby()
	var d := l.facility_detail
	app.ctx.profile.facility_levels["cleanroom_filter"] = 1
	d.show_facility("cleanroom_filter")
	assert_true(d.level_fill.visible)
	assert_gte(d.level_fill.size.x, d.level_bar.size.y, "1/50도 둥근 끝만큼은 찬다")


## 193 §3: 설비 상세 — 그림 받침, 레벨 막대, 알약(부품 = 유물 그림, 골드)
func test_facility_detail_bar_and_pills() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.gold = 10000
	p.facility_shards["cleanroom_filter"] = 3
	var d := l.facility_detail
	d.show_facility("cleanroom_filter")
	assert_true(Rect2(d.icon_panel.position, d.icon_panel.size).encloses(Rect2(d.icon.position, d.icon.size)), "그림이 받침 안")
	assert_eq(d.level_fill.size.x, 0.0, "0레벨이면 막대 빔")
	var parts: CostPill = d.cost_pills[0]
	var gold: CostPill = d.cost_pills[1]
	assert_eq(parts.icon_rect.texture.resource_path, LobbyModel.relic_icon("cleanroom_filter"))
	assert_true(parts.short, "부품 3개로 모자람")
	assert_eq(gold.icon_rect.texture, UiKit.icon("cur_gold"))
	assert_false(gold.short)
	assert_true(Rect2(d.level_bar.position, d.level_bar.size).encloses(Rect2(d.level_label.position, d.level_label.size)), "글자가 막대 위 %s %s" % [d.level_label.position, d.level_label.size])
	p.facility_levels["cleanroom_filter"] = 25
	d.refresh()
	assert_almost_eq(d.level_fill.size.x / d.level_bar.size.x, 0.5, 0.02, "25/50")
	p.facility_levels["cleanroom_filter"] = 50
	d.refresh()
	assert_almost_eq(d.level_fill.size.x, d.level_bar.size.x, 0.5, "최대면 가득")
	assert_false(parts.visible or gold.visible, "최대 레벨이면 숨김")


## 111 §3 · 117 §3: 피해 줄은 지금 값 + 초록 "+d" (강화하면 갱신), 최대 레벨이면 +d 없음
func test_unit_detail_shows_next_level_damage() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.gold = 10000
	p.cards["silicon"] = 10
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	var d := l.unit_detail
	var st := LobbyModel.unit_stats(p, app.ctx.meta, app.ctx.defs, "silicon")
	var row: Dictionary = d.stat_rows[0]
	assert_eq(row["value"].text, str(st["damage"]))
	assert_true(row["plus"].visible)
	assert_eq(row["plus"].text, "+%d" % (st["next_damage"] - st["damage"]))
	assert_eq(row["plus"].get_theme_color("font_color"), UiTheme.GOOD_INK)
	d.upgrade_button.pressed.emit()
	assert_eq(row["value"].text, str(st["next_damage"]), "강화 뒤 갱신")
	p.unit_levels["silicon"] = 20
	d.refresh()
	assert_false(row["plus"].visible, "최대 레벨")


## 117 §3: 스탯 줄 3개 — 아이콘·이름·값, 줄 아래 구분선
func test_unit_detail_stat_rows() -> void:
	var l := _lobby()
	l.unit_detail.show_unit("cpu")
	var d := l.unit_detail
	var want := LobbyModel.stat_rows(app.ctx.profile, app.ctx.meta, app.ctx.defs, "cpu")
	assert_eq(d.stat_rows.size(), 3)
	for i in 3:
		var r: Dictionary = d.stat_rows[i]
		assert_eq(r["icon"].texture, UiKit.icon(want[i]["icon"]), str(i))
		assert_eq(r["name"].text, want[i]["name"])
		assert_eq(r["value"].text, want[i]["value"])
		assert_true(r["line"] is ColorRect and r["line"].size.y == 2.0, "구분선 %d" % i)


## 117 §4: 스킬 줄 — 효과 아이콘·종류 스킨·이름·발동·설명, 커먼은 "스킬 없음"
func test_unit_detail_skill_rows() -> void:
	var l := _lobby()
	var d := l.unit_detail
	d.show_unit("gaming_pc")
	var want := LobbyModel.skill_rows(app.ctx.profile, app.ctx.defs, "gaming_pc")
	assert_false(d.no_skill_label.visible)
	assert_eq(want.size(), 5, "143: 전설 기본 3 + 해금 2")
	for i in 5:
		var r: Dictionary = d.skill_rows[i]
		assert_true(r["root"].visible, str(i))
		assert_eq(r["root"].modulate.a, 0.5 if want[i]["locked"] else 1.0, "잠긴 줄은 흐리게 %d" % i)
		assert_eq(r["icon"].texture, UiKit.icon(want[i]["icon"]))
		assert_eq(UiTheme.kit_name(r["box"].get_theme_stylebox("panel")), want[i]["kit"])
		assert_eq(r["name"].text, app.ctx.vd.name_of("skills", want[i]["id"]))
		assert_eq(r["trigger"].text, want[i]["trigger"])
		assert_eq(r["desc"].text, want[i]["desc"])
		assert_true(r["line"] is ColorRect and r["line"].size.y == 2.0)
	assert_eq(d.skill_rows[3]["trigger"].text, "Lv8 해금")
	d.show_unit("psu")
	assert_true(d.skill_rows[2]["root"].visible)
	assert_false(d.skill_rows[3]["root"].visible, "스킬 3개 (기본 2 + 해금 1)")
	d.show_unit("silicon")
	assert_false(d.no_skill_label.visible, "커먼도 해금 스킬 한 줄")
	assert_true(d.skill_rows[0]["root"].visible)
	assert_false(d.skill_rows[1]["root"].visible)


## 143 §4: 스킬 해금 보너스 칸은 "{name} 해금"
func test_unit_detail_bonus_skill_unlock_text() -> void:
	var l := _lobby()
	l.unit_detail.show_unit("silicon")
	assert_eq(l.unit_detail.bonus_labels[1].text, "순도 정제 해금")
	assert_eq(l.unit_detail.bonus_labels[3].text, "스킬 위력 +20%")
	l.unit_detail.show_unit("gaming_pc")
	assert_eq(l.unit_detail.bonus_labels[3].text, "멜트다운 해금")


func test_unit_detail_shows_reason_when_short() -> void:
	var l := _lobby()
	app.ctx.profile.gold = 0
	app.ctx.profile.cards["silicon"] = 10
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	assert_true(l.unit_detail.upgrade_button.disabled)
	assert_eq(l.unit_detail.upgrade_button.text, tr("NOT_ENOUGH_GOLD"))


func test_facility_acquire() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.facility_shards["cleanroom_filter"] = 100
	p.gold = 10000
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.sub_buttons[1].pressed.emit()
	assert_true(l.units_tab.facility_list.visible)
	assert_false(l.units_tab.unit_list.visible)
	l.units_tab.facility_buttons["cleanroom_filter"].pressed.emit()
	var d := l.facility_detail
	assert_true(d.visible)
	assert_eq(d.action_button.text, tr("ACQUIRE"))
	d.action_button.pressed.emit()
	assert_eq(p.facility_level("cleanroom_filter"), 1)
	assert_eq(p.shard_count("cleanroom_filter"), 95)
	assert_eq(p.gold, 9800)
	assert_eq(_saved().facility_level("cleanroom_filter"), 1)
	assert_eq(d.action_button.text, tr("LEVEL_UP"))
	assert_string_contains(d.level_label.text, "1/50")


func test_settings_language_saved_and_applied() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	assert_true(l.settings.visible)
	l.settings.locale_buttons["en"].pressed.emit()
	assert_eq(app.ctx.profile.settings["locale"], "en")
	assert_eq(_saved().settings["locale"], "en")
	assert_eq(TranslationServer.get_locale(), "en")
	assert_eq(_lobby_now().tab_buttons[LobbyScreen.TAB_BATTLE].tooltip_text, "Battle", "다시 그림")


func test_settings_volume_saved_on_release() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	var r := l.settings.sfx_row
	assert_eq(r.slider.value, 80, "기본 80")
	r.slider.value_changed.emit(30)
	assert_eq(app.ctx.profile.settings["sfx_volume"], 30, "끄는 중에는 값만")
	assert_eq(_saved().settings["sfx_volume"], 80, "끄는 틱마다 저장하지 않는다")
	assert_eq(r.percent_label.text, "30%")
	r.slider.drag_ended.emit(30)
	assert_eq(_saved().settings["sfx_volume"], 30, "손을 떼면 저장")
	assert_eq(_saved().settings["bgm_volume"], 80, "배경음은 그대로")
	l.settings.bgm_row.mute_button.pressed.emit()
	assert_eq(_saved().settings["bgm_volume"], 0, "배경음 아이콘 → 끔, 바로 저장")
	l.settings.vibration_button.pressed.emit()
	assert_false(_saved().settings["vibration"])


func test_settings_rows_do_not_overlap() -> void:
	var l := _lobby()
	var s := l.settings
	var rows: Array[Rect2] = []
	for c: Control in [s.locale_buttons["ja"], s.sfx_row, s.bgm_row, s.vibration_button, s.slot_skip_button, s.patch_notes_button]:
		rows.append(Rect2(c.position, c.size))
	for i in rows.size() - 1:
		assert_lt(rows[i].end.y, rows[i + 1].position.y, "줄 %d 아래가 다음 줄 위" % i)
	assert_lt(s.bgm_row.position.x + s.bgm_row.size.x, s.panel.size.x, "창 안")


func test_settings_shake_toggle_saved() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	assert_true(l.settings.shake_button.text.ends_with(tr("ON")), "기본 켬")
	l.settings.shake_button.pressed.emit()
	assert_false(_saved().settings["shake"])
	assert_true(l.settings.shake_button.text.ends_with(tr("OFF")))


func test_settings_slot_skip_toggle_saved() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	assert_false(app.ctx.profile.settings["slot_skip"], "299 §3: 기본 끔")
	assert_true(l.settings.slot_skip_button.text.ends_with(tr("OFF")))
	l.settings.slot_skip_button.pressed.emit()
	assert_true(_saved().settings["slot_skip"])
	assert_true(l.settings.slot_skip_button.text.ends_with(tr("ON")))
	l.settings.slot_skip_button.pressed.emit()
	assert_false(_saved().settings["slot_skip"], "다시 누르면 끔")


# ---- 작업 5: 상점 ----

func _shop() -> ShopTab:
	var l := _lobby()
	l.select_tab(LobbyScreen.TAB_SHOP)
	return l.shop_tab


func test_fake_services_hold_until_resolve() -> void:
	var ads := FakeAds.new()
	var got := []
	ads.finished.connect(func(k: String, ok: bool) -> void: got.append([k, ok]))
	ads.hold = true
	ads.show_rewarded("gold")
	assert_eq(got.size(), 0)
	ads.resolve(true)
	assert_eq(got, [["gold", true]])
	var iap := FakeIap.new()
	var bought := []
	iap.purchased.connect(func(id: String, ok: bool, _r: String, _c: String) -> void: bought.append([id, ok]))
	iap.hold = true
	iap.purchase("diamonds_s")
	assert_eq(bought.size(), 0)
	iap.resolve(false)
	assert_eq(bought, [["diamonds_s", false]])


func test_open_box_shows_result_and_charges() -> void:
	var s := _shop()
	var l := _lobby_now()
	app.ctx.profile.diamonds = 100
	s.refresh()
	assert_false(s.box_open_buttons["normal"].disabled)
	assert_true(s.box_open_buttons["rare"].disabled, "다이아 부족")
	assert_eq(s.box_open_buttons["rare"].text, "180", "모자라도 가격 그대로, 흐리게 (83 §1)")
	s.box_open_buttons["normal"].pressed.emit()
	assert_eq(app.ctx.profile.diamonds, 40)
	assert_eq(_saved().diamonds, 40)
	assert_true(l.box_result.visible)
	assert_eq(l.box_result.rows.size(), 4, "골드 확정 1 + 뽑기 3회")
	assert_true(l.box_result.box_art.visible, "상자 단계부터 (165 §1)")
	assert_eq(l.box_result.box_art.texture.resource_path, ShopLayout.ART_DIR + "box_normal.png")
	assert_true(s.box_open_buttons["normal"].disabled, "남은 다이아 40 < 60")


## 191 §3-3: 상자 열기 버튼 다이아는 글자가 길어도 64 그대로 (글자를 먼저 줄인다)
func test_box_buttons_keep_diamond_size() -> void:
	var s := _shop()
	app.ctx.profile.diamonds = 99999
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		s.refresh()
		for id: String in s.box_ten_buttons:
			for b: UiButton in [s.box_open_buttons[id], s.box_ten_buttons[id]]:
				var p := b.layout_parts()
				var r: Rect2 = p["icon"]
				assert_eq(r.size, Vector2(64, 64), "%s %s %s" % [loc, id, b.text])
				assert_true(Rect2(Vector2.ZERO, b.size).encloses(r), "%s %s 아이콘 버튼 안" % [loc, id])
				assert_gte(float(p.get("text_scale_x", 1.0)), 1.0, "%s %s 글자 눌리지 않음" % [loc, b.text])
	TranslationServer.set_locale(prev)


## 구현사항 23: 10개 열기
func test_shop_open_ten() -> void:
	var s := _shop()
	var l := _lobby_now()
	app.ctx.profile.diamonds = 599
	s.refresh()
	assert_true(s.box_ten_buttons["normal"].disabled, "다이아 부족")
	assert_eq(s.box_ten_buttons["normal"].text, tr("OPEN_TEN").format({"n": 600}), "모자라도 가격 그대로")
	app.ctx.profile.diamonds = 650
	s.refresh()
	assert_false(s.box_ten_buttons["normal"].disabled)
	assert_eq(s.box_ten_buttons["normal"].text, tr("OPEN_TEN").format({"n": 600}))
	s.box_ten_buttons["normal"].pressed.emit()
	assert_eq(app.ctx.profile.diamonds, 50)
	assert_eq(_saved().diamonds, 50)
	assert_true(l.box_result.visible)
	assert_true(s.box_ten_buttons["normal"].disabled, "연 뒤 50개 남음 → 10개 열기 비활성")
	var n: int = l.box_result.rows.size()
	assert_gt(n, 0)
	assert_lt(n, 30, "같은 항목은 합친다")
	assert_true(l.box_result.box_art.visible, "10개 열기도 상자 단계부터")
	assert_true(l.box_result.list.get_parent() is ScrollContainer, "줄이 많으면 스크롤")


func test_probability_notes_ten_open() -> void:
	var s := _shop()
	var l := _lobby_now()
	s.box_odds_buttons["normal"].pressed.emit()
	assert_string_contains(l.probability.rolls_label.text, tr("ODDS_TEN_NOTE"))


## 149 리뷰 I-2: 유물 조각이 든 상자만 유물마다 확률을 적는다 (173부터 상자에는 없다)
func test_probability_relic_note() -> void:
	var s := _shop()
	var l := _lobby_now()
	s.box_odds_buttons["rare"].pressed.emit()
	var note := LobbyModel.relic_each_text(app.ctx.meta)
	assert_eq(note, "설비 부품은 설비 7종 중 하나 (각 14.29%)", "151: 7종, 반올림")
	assert_false(l.probability.rolls_label.text.contains(note), "173: 상자에서 설비 부품이 안 나온다")
	s.box_odds_buttons["normal"].pressed.emit()
	assert_false(l.probability.rolls_label.text.contains(note), "유물 조각이 없는 상자")


func test_probability_rows_rendered() -> void:
	var s := _shop()
	var l := _lobby_now()
	s.box_odds_buttons["legendary"].pressed.emit()
	var rows := BoxOpener.probability_rows(app.ctx.meta, "legendary")
	assert_true(l.probability.visible)
	assert_eq(l.probability.rows.size(), rows.size())
	assert_eq(l.probability.value_labels[0].text, tr("GUARANTEED"), "확정 항목")
	assert_eq(l.probability.value_labels[4].text, rows[4]["percent_text"], "확정 4줄 다음이 뽑기 표 (293 §4)")
	assert_eq(l.probability.name_labels[4].text, LobbyModel.item_text(rows[4]["item"], app.ctx.vd))
	# 표 모양: 확률은 오른쪽 알약, 줄마다 그림
	assert_gt(l.probability.value_labels[1].get_parent().position.x, l.probability.name_labels[1].position.x + l.probability.name_labels[1].size.x - 1, "확률은 이름 오른쪽")
	for r: Control in l.probability.rows:
		assert_true(r.get_global_rect().end.x <= l.probability.panel.get_global_rect().end.x, "창 안")


func test_ad_free_box_flow() -> void:
	var s := _shop()
	var l := _lobby_now()
	var ads := app.ctx.ads as FakeAds
	ads.fail_next = true
	s.ad_buttons["free_box"].pressed.emit()
	assert_false(l.box_result.visible, "광고 실패 → 보상 없음")
	assert_false(s.ad_buttons["free_box"].disabled, "잠금 해제")
	assert_eq(LobbyModel.ad_left(app.ctx.profile, app.ctx.meta, "free_box", app.ctx.day()), 1)
	assert_eq(l.toast.text_label.text, tr("AD_NOT_FINISHED"))
	ads.hold = true
	s.ad_buttons["free_box"].pressed.emit()
	assert_true(s.ad_buttons["free_box"].disabled, "광고 보는 중 잠금")
	ads.resolve(true)
	assert_true(l.box_result.visible)
	assert_eq(l.box_result.rows.size(), 4)
	assert_eq(l.box_result.box_art.texture.resource_path, ShopLayout.ART_DIR + "box_%s.png" % app.ctx.meta.raw["ads"]["free_box_id"], "무료 상자 그림 (165 §4)")
	assert_true(s.ad_buttons["free_box"].disabled, "오늘 남은 0")
	assert_eq(s.ad_buttons["free_box"].text, tr("AD_DONE_TODAY"))
	assert_eq(_saved().ads["counts"]["free_box"], 1)


func test_ad_gold_toast() -> void:
	var s := _shop()
	var l := _lobby_now()
	app.ctx.profile.gold = 0
	s.ad_buttons["gold"].pressed.emit()
	assert_eq(app.ctx.profile.gold, 200)
	assert_eq(l.toast.text_label.text, tr("REWARD_GOLD").format({"n": 200}))
	assert_false(s.ad_buttons["gold"].disabled, "3회 중 2회 남음")


func test_ad_free_owner_skips_ad() -> void:
	var s := _shop()
	var calls := [0]
	app.ctx.ads.finished.connect(func(_k: String, _ok: bool) -> void: calls[0] += 1)
	app.ctx.profile.ad_free = true
	app.ctx.profile.gold = 0
	s.refresh()
	assert_eq(s.ad_buttons["gold"].text, tr("CLAIM"), "광고 제거면 '받기'")
	assert_null((s.ad_buttons["gold"] as UiButton).icon_tex, "광고 아이콘 없음")
	(app.ctx.ads as FakeAds).fail_next = true
	s.ad_buttons["gold"].pressed.emit()
	assert_eq(calls[0], 0, "광고를 부르지 않음")
	assert_eq(app.ctx.profile.gold, 200)


## 215 §3-3: 실패 코드별 알림 (스스로 닫으면 알림 없음)
func test_purchase_toasts_by_code() -> void:
	var s := _shop()
	var l := _lobby_now()
	var iap := app.ctx.iap as FakeIap
	for k in [["PENDING", "PURCHASE_PENDING"], ["UNAVAILABLE", "PURCHASE_UNAVAILABLE"], ["FAILED", "PURCHASE_FAILED"],
			["ALREADY_OWNED", "PURCHASE_PENDING_GRANT"]]:
		iap.fail_code = k[0]
		iap.fail_next = true
		s.product_buttons["diamonds_s"].pressed.emit()
		assert_eq(l.toast.text_label.text, tr(k[1]), k[0])
	l.toast.text_label.text = ""
	iap.fail_code = "CANCELLED"
	iap.fail_next = true
	s.product_buttons["diamonds_s"].pressed.emit()
	assert_eq(l.toast.text_label.text, "", "취소는 알리지 않는다")
	assert_eq(LobbyScreen.purchase_message(false, "VERIFY_UNAVAILABLE"), "PURCHASE_LATER")
	assert_eq(LobbyScreen.purchase_message(false, "RECEIPT_USED"), "PURCHASE_USED")
	assert_eq(LobbyScreen.purchase_message(false, "RECEIPT_INVALID"), "PURCHASE_FAILED")
	assert_eq(LobbyScreen.purchase_message(true, ""), "PURCHASE_DONE")


class RestorableIap extends FakeIap:
	func can_restore() -> bool:
		return true


## 215 §3-5: 스토어 결제일 때만 설정에 구매 복원 (패치노트와 한 줄을 반씩)
func test_settings_restore_button() -> void:
	var l := _lobby()
	assert_null(l.settings.restore_button, "가짜 결제는 복원 없음")
	assert_eq(l.settings.patch_notes_button.size.x, 840.0)
	var iap := RestorableIap.new()
	app.ctx._set_iap(iap)
	l = app.show_lobby()
	var r := l.settings.restore_button
	assert_not_null(r)
	assert_eq(r.text, tr("RESTORE_PURCHASES"))
	assert_false(r.get_rect().intersects(l.settings.patch_notes_button.get_rect()), "패치노트와 겹치지 않음")
	assert_eq(r.position.y, l.settings.patch_notes_button.position.y, "한 줄")
	r.pressed.emit()
	assert_eq(iap.restores, 1)
	# 224 §8: 복원 중 로딩 → 거래가 없으면 8초, 3초 동안 새 거래가 없으면 끝, 토스트
	assert_true(l.busy.is_showing())
	l.step(4.0)
	assert_true(l.busy.is_showing(), "거래가 없으면 8초까지는 기다린다")
	l.step(4.1)
	assert_false(l.busy.is_showing())
	assert_eq(l.toast.text_label.text, tr("RESTORE_DONE"))


## 223 §4-2: 설정의 약관 줄 — 이용약관·개인정보처리방침·환불 정책, 한 줄, 라이선스와 안 겹침, 누르면 언어 절 주소
func test_settings_legal_links() -> void:
	var l := _lobby()
	var s := l.settings
	var opened: Array[String] = []
	s.open_url = func(url: String) -> void: opened.append(url)
	var keys := ["TERMS", "PRIVACY_POLICY", "REFUND_POLICY"]
	var y: float = s.legal_buttons["TERMS"].position.y
	for k: String in keys:
		var b: Button = s.legal_buttons[k]
		assert_eq(b.text, tr(k))
		assert_eq(b.position.y, y, "한 줄")
		assert_false(b.get_rect().intersects(s.license_button.get_rect()), "라이선스와 겹치지 않음")
		assert_false(b.get_rect().intersects(s.patch_notes_button.get_rect()), "패치노트와 겹치지 않음")
		assert_true(Rect2(Vector2.ZERO, s.panel.size).encloses(b.get_rect()), "창 안")
		b.pressed.emit()
	assert_true(Rect2(Vector2.ZERO, s.panel.size).encloses(s.license_button.get_rect()), "라이선스 창 안")
	var loc := TranslationServer.get_locale().substr(0, 2)
	assert_eq(opened, [SettingsOverlay.SITE_URL + "terms/#" + loc, SettingsOverlay.SITE_URL + "privacy/#" + loc,
			SettingsOverlay.SITE_URL + "refund/#" + loc])
	assert_true(Rect2(0, 0, 1080, 1920).encloses(Rect2(s.panel.position, s.panel.size)), "화면 안")


func test_settings_legal_url_locales() -> void:
	var base := SettingsOverlay.SITE_URL
	assert_eq(SettingsOverlay.legal_url("TERMS", "ko"), base + "terms/#ko")
	assert_eq(SettingsOverlay.legal_url("PRIVACY_POLICY", "ja_JP"), base + "privacy/#ja")
	assert_eq(SettingsOverlay.legal_url("REFUND_POLICY", "en_US"), base + "refund/#en")
	assert_eq(SettingsOverlay.legal_url("TERMS", "fr"), base + "terms/#en", "모르는 언어는 영어")
	assert_true(base.begins_with("https://"))


## 223 §4-1: 상점 맨 아래 청약철회 안내 (결제 상품 뒤, 스크롤 안)
func test_shop_purchase_notice() -> void:
	var s := _shop()
	var n := s.purchase_notice
	assert_not_null(n)
	assert_eq(n.text, tr("PURCHASE_NOTICE"))
	for id: String in ["ad_free", "pass_premium", "diamonds_xxl"]:
		var c: Control = s.cards[id]
		assert_gte(n.position.y, c.position.y + c.size.y, "%s 카드 아래" % id)
	assert_lte(n.position.y + n.size.y, s.content.custom_minimum_size.y, "스크롤 안")
	assert_lte(n.get_minimum_size().y, n.size.y + 1.0, "두 줄 안")


## 223 §4-1: 세 언어 모두 안내가 칸 안 (상점·패스 혜택 창)
func test_purchase_notice_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var s := _shop()
		assert_lte(s.purchase_notice.get_minimum_size().y, s.purchase_notice.size.y + 1.0, loc)
		var l := _lobby_now()
		var pn := l.pass_benefits.purchase_notice
		assert_eq(pn.text, tr("PURCHASE_NOTICE"))
		assert_lte(pn.get_minimum_size().y, pn.size.y + 1.0, loc + " 혜택 창")
		assert_true(Rect2(Vector2.ZERO, l.pass_benefits.panel.size).encloses(Rect2(pn.position, pn.size)), loc)
		assert_false(pn.get_rect().intersects(l.pass_benefits.buy_button.get_rect()), loc + " 구매 버튼과 안 겹침")
	TranslationServer.set_locale(prev)


## 215 §2-3·§2-4: 광고 건너뛰기 카드 = 이름 + 세 가지 혜택
func test_ad_free_card_text() -> void:
	var s := _shop()
	assert_eq(tr("PRODUCT_AD_FREE"), "광고 건너뛰기")
	assert_eq(s.product_desc["ad_free"].text, "광고 없이 광고 보상, 다이아 300개, 웨이퍼 최대 +10")


func test_purchase_success_and_fail() -> void:
	var s := _shop()
	var l := _lobby_now()
	var iap := app.ctx.iap as FakeIap
	app.ctx.profile.diamonds = 0
	iap.fail_next = true
	s.product_buttons["diamonds_s"].pressed.emit()
	assert_eq(app.ctx.profile.diamonds, 0)
	assert_eq(l.toast.text_label.text, tr("PURCHASE_FAILED"))
	s.product_buttons["diamonds_s"].pressed.emit()
	assert_eq(app.ctx.profile.diamonds, 120)
	assert_eq(_saved().diamonds, 120)
	assert_eq(l.toast.text_label.text, tr("PURCHASE_DONE"))
	s.product_buttons["starter_pack"].pressed.emit()
	assert_true(s.product_buttons["starter_pack"].disabled)
	assert_eq(s.product_buttons["starter_pack"].text, tr("OWNED"))


## 175 리뷰 I-1: 받은 것이 있는 결제는 결과 창으로 보여 준다 — 스타터 팩 부품은 어느 설비인지 이름이 나온다
func test_purchase_shows_granted_items() -> void:
	var s := _shop()
	var l := _lobby_now()
	s.product_buttons["starter_pack"].pressed.emit()
	assert_true(l.box_result.visible)
	var fid := ""
	for k in app.ctx.profile.facility_shards:
		if int(app.ctx.profile.facility_shards[k]) > 0:
			fid = k
	assert_ne(fid, "")
	var name := tr("FAC_" + fid.to_upper())
	assert_true(l.box_result.rows.any(func(r: Label) -> bool: return r.text.replace("\n", " ").contains(name)), "설비 이름: " + name)
	assert_eq(l.box_result.title_label.text, tr("PURCHASE_DONE"))
	l.box_result.skip()
	l.box_result.close()
	s.product_buttons["ad_free"].pressed.emit()
	assert_false(l.box_result.visible, "받은 것이 없으면 알림만")


## 205 §5: 다이아 묶음은 결과 창 없이 바로 — 알약 튐, "+N" 떠오름, 숫자가 올라간다
func test_diamond_purchase_is_instant() -> void:
	var s := _shop()
	var l := _lobby_now()
	var p := app.ctx.profile
	var before := p.diamonds
	var di := LobbyModel.CURRENCIES.find("diamonds")
	var chip: Panel = l.currency_chips[di]
	s.product_buttons["diamonds_s"].pressed.emit()
	assert_eq(p.diamonds, before + 120)
	assert_false(l.box_result.visible, "결과 창 없음")
	assert_eq(l.toast.text_label.text, tr("PURCHASE_DONE"))
	var g: Label = l.diamond_gain_label
	assert_true(g.visible)
	assert_eq(g.text, "+120")
	l.step(LobbyScreen.GAIN_POP / 2.0)
	assert_gt(chip.scale.x, 1.05, "알약이 튄다")
	var y0 := g.position.y
	var shown := int(l.currency_labels[di].text.replace(",", ""))
	assert_lt(shown, before + 120, "숫자가 올라가는 중")
	assert_gte(shown, before)
	l.step(0.3)
	assert_lt(g.position.y, y0, "떠오른다")
	l.step(LobbyScreen.GAIN_TIME)
	assert_false(g.visible, "사라짐")
	assert_eq(chip.scale, Vector2.ONE)
	assert_eq(l.currency_labels[di].text, LobbyModel.short_amount(before + 120))


func test_purchase_locks_while_pending() -> void:
	var s := _shop()
	var iap := app.ctx.iap as FakeIap
	var calls := [0]
	iap.purchased.connect(func(_id: String, _ok: bool, _r: String, _c: String) -> void: calls[0] += 1)
	app.ctx.profile.diamonds = 0
	iap.hold = true
	s.product_buttons["diamonds_s"].pressed.emit()
	for id: String in s.product_buttons:
		assert_true(s.product_buttons[id].disabled, "대기 중 잠금: " + id)
	s.product_buttons["diamonds_m"].pressed.emit()
	s.product_buttons["diamonds_s"].pressed.emit()
	iap.resolve(true)
	assert_eq(calls[0], 1, "결제 요청은 한 번")
	assert_eq(app.ctx.profile.diamonds, 120)
	assert_false(s.product_buttons["diamonds_m"].disabled, "잠금 해제")


# ---- 작업 6: 패스 (9x 화면은 구현사항 183) ----

func _pass_tab(xp: int, premium := false, claimed_free: Array = []) -> PassTab:
	var l := _lobby()
	app.ctx.profile.pass_state = {"season": 0, "xp": xp, "premium": premium, "claimed_free": claimed_free, "claimed_premium": []}
	l.select_tab(LobbyScreen.TAB_PASS)
	return l.pass_tab


## 탭 안 모든 Label 글자
func _labels(n: Node, out: Array = []) -> Array:
	if n is Label:
		out.append((n as Label).text)
	for c in n.get_children():
		_labels(c, out)
	return out


func test_pass_claim_free_tier() -> void:
	var t := _pass_tab(250)
	var p := app.ctx.profile
	assert_false(t.free_buttons[0].disabled)
	assert_false(t.free_buttons[1].disabled)
	assert_true(t.free_buttons[2].disabled)
	assert_eq(t.free_buttons[2].text, tr("LOCKED"))
	assert_eq(t.premium_buttons[0].text, tr("PREMIUM_LOCKED"))
	var gold := p.gold
	t.free_buttons[0].pressed.emit()
	assert_eq(p.gold, gold + 200)
	assert_eq(_saved().pass_state["claimed_free"], [1])
	assert_true(t.free_buttons[0].disabled)
	assert_eq(t.free_buttons[0].text, tr("CLAIMED"))
	assert_eq(_lobby_now().toast.text_label.text, tr("ITEM_GOLD").format({"n": 200}))


## 183 §3-1·§3-2: "N단계" 문구 없음, 경험치는 막대 (다음 단계까지) + 오른쪽 끝 다음 단계 동그라미
func test_pass_xp_bar_no_tier_text() -> void:
	var t := _pass_tab(250)
	for s: String in _labels(t):
		assert_false(s.contains("단계"), "단계 문구 없음: " + s)
	assert_almost_eq(t.xp_clip.size.x / PassTab.XP_BAR.x, 0.5, 0.03, "50/100 → 반")
	assert_eq(t.xp_text.text, "50/100")
	assert_eq(t.xp_node_label.text, "3", "막대가 차면 3단계")
	assert_eq(t.xp_node.texture.resource_path, PassTab.NODE_OFF)


func test_pass_xp_bar_max() -> void:
	var t := _pass_tab(99999)
	assert_eq(t.xp_clip.size.x, PassTab.XP_BAR.x, "최대면 가득")
	assert_eq(t.xp_text.text, tr("UPGRADE_MAX"))
	assert_eq(t.xp_node_label.text, "30")
	assert_eq(t.xp_node.texture.resource_path, PassTab.NODE_ON)


## 219 §4: 30단계 뒤 막대는 다음 보너스 상자까지 (보너스도 최대면 MAX)
func test_pass_xp_bar_bonus_after_tier30() -> void:
	var t := _pass_tab(3320)
	assert_eq(t.xp_text.text, tr("PASS_BONUS_BAR").format({"a": 320, "b": 500}))
	assert_almost_eq(t.xp_clip.size.x / PassTab.XP_BAR.x, 0.64, 0.03, "320/500")
	assert_eq(t.xp_node_label.text, "30")
	assert_eq(t.xp_node.texture.resource_path, PassTab.NODE_ON)


## 219 §4: 보너스 상자 판 — 최종 판 아래 (간격·높이), 받은 수/최대, 모두 받기 뒤 갱신
func test_pass_bonus_panel() -> void:
	var t := _pass_tab(4000)
	await wait_process_frames(3)
	var bp := t.bonus_panel
	assert_almost_eq(bp.position.y, t.final_panel.position.y + PassTab.FINAL_H + PassTab.BONUS_GAP, 0.5, "최종 판 아래")
	assert_eq(bp.size.y, float(PassTab.BONUS_H))
	assert_lte(bp.position.y + bp.size.y, t.list.custom_minimum_size.y, "목록 안")
	assert_eq(t.bonus_title.text, tr("PASS_BONUS_TITLE"))
	assert_eq(t.bonus_desc.text, tr("PASS_BONUS_DESC").format({"n": 500}))
	assert_eq(t.bonus_count.text, "0/30")
	assert_eq(t.claim_all_label.text, "32", "무료 30 + 보너스 2")
	t.claim_all_button.pressed.emit()
	assert_eq(t.bonus_count.text, "2/30")
	assert_false(t.claim_all_button.visible, "다 받으면 숨김")


## 219 §2: 단계 칸을 다 받았고 보너스만 남아도 모두 받기가 보인다
func test_pass_claim_all_bonus_only() -> void:
	var t := _pass_tab(3500, false, range(1, 31))
	assert_true(t.claim_all_button.visible)
	assert_eq(t.claim_all_label.text, "1")


## 183 §1·§3-4: 스크롤은 목록 창 테두리 안, 창은 크림 카드 틀 안 (긴 화면에서도). 머리와 창 사이는 띄운다
func test_pass_scroll_inside_window() -> void:
	var l := _lobby()
	l.select_tab(LobbyScreen.TAB_PASS)
	var t := l.pass_tab
	for h in [1920.0, 2340.0]:
		l.fit_height(h)
		await wait_process_frames(2)
		var card := l.tab_card.get_global_rect()
		var cm: StyleBox = l.tab_card.get_theme_stylebox("panel")
		var card_in := card.grow_individual(-cm.get_margin(SIDE_LEFT), -cm.get_margin(SIDE_TOP), -cm.get_margin(SIDE_RIGHT), -cm.get_margin(SIDE_BOTTOM))
		var win := t.window.get_global_rect()
		assert_true(card_in.encloses(win), "창 ⊂ 카드 안쪽 (%s ⊄ %s, h %d)" % [win, card_in, h])
		var win_in := win.grow(-PassTab.WINDOW_BORDER)
		var sc := t.scroll.get_global_rect()
		assert_true(win_in.encloses(sc), "스크롤 ⊂ 창 테두리 안 (%s ⊄ %s, h %d)" % [sc, win_in, h])
		assert_true(t.scroll.clip_contents, "스크롤이 자른다")
		assert_gt(win.position.y, t.premium_button.get_global_rect().end.y, "칸 머리 아래")
		assert_gt(win.end.y, card_in.end.y - 60.0, "긴 화면에서 창이 늘어남")


## 183 §3-6: 받을 칸 = 초록 버튼 + 빛, 프리미엄 미보유 = 자물쇠, 받음 = 체크
func test_pass_cell_states() -> void:
	var t := _pass_tab(250)
	var f0 := t.cell(1, false)
	var f2 := t.cell(3, false)
	var p0 := t.cell(1, true)
	assert_true(f0["glow"].visible, "받을 칸 빛")
	assert_eq(t.free_buttons[0].theme_type_variation, &"PrimaryButton", "받기는 초록")
	assert_false(f2["glow"].visible)
	assert_false(f2["lock"].visible, "미도달 무료 칸은 자물쇠 없음")
	assert_true(p0["lock"].visible, "프리미엄 미보유 → 자물쇠")
	assert_true(t.cell(3, true)["lock"].visible, "도달 전 프리미엄 칸도 미보유면 자물쇠")
	assert_false(p0["glow"].visible)
	assert_false(f0["check"].visible)
	t.free_buttons[0].pressed.emit()
	assert_true(f0["check"].visible, "받으면 체크")
	assert_false(f0["glow"].visible)
	assert_lt(f0["panel"].modulate.r, f2["panel"].modulate.r, "받은 칸이 가장 어둡다")
	assert_ne(t.free_buttons[0].theme_type_variation, &"PrimaryButton")


func test_pass_premium_owned_badge() -> void:
	var t := _pass_tab(250)
	assert_true(t.premium_button.visible)
	assert_false(t.premium_badge.visible)
	_buy_premium(t)
	assert_true(app.ctx.profile.pass_state["premium"])
	assert_false(t.premium_button.visible, "보유 → 구매 버튼 숨김")
	assert_true(t.premium_badge.visible, "보유 배지")
	assert_true(t.premium_button.disabled)
	assert_eq(t.premium_button.text, tr("PREMIUM_OWNED"))
	assert_false(t.cell(1, true)["lock"].visible, "자물쇠 풀림")
	assert_true(t.cell(1, true)["glow"].visible, "프리미엄 1단계 받을 수 있음")


## 183 §3-5: 가운데 줄 채움 끝 = 도달 동그라미 + 다음 단계까지 비율, 도달 동그라미는 켜짐
func test_pass_track_fill() -> void:
	var t := _pass_tab(250)
	assert_almost_eq(t.track_fill.position.y + t.track_fill.size.y, t.row_center_y(2) + PassTab.ROW_H * 0.5, 1.0)
	assert_eq(t.nodes[1].texture.resource_path, PassTab.NODE_ON)
	assert_eq(t.nodes[2].texture.resource_path, PassTab.NODE_OFF)
	var z := _pass_tab(0)
	assert_lte(z.track_fill.size.y, 1.0, "0단계 0 경험치 → 빈 줄")
	var h := _pass_tab(50)
	assert_almost_eq(h.track_fill.position.y + h.track_fill.size.y, PassTab.LIST_PAD + 0.5 * (h.row_center_y(1) - PassTab.LIST_PAD), 1.0, "0단계 절반 → 첫 동그라미까지 절반")
	var m := _pass_tab(100000)
	assert_almost_eq(m.track_fill.position.y + m.track_fill.size.y, m.row_center_y(m.nodes.size()), 1.0, "최대 → 끝까지")
	assert_eq(m.nodes[m.nodes.size() - 1].texture.resource_path, PassTab.NODE_ON)


## 183 §3-7: 탭을 열면 받을 단계 줄로, 받은 뒤 새로 그려도 그대로, 다른 탭에서 오면 다시
func test_pass_opens_at_claimable_tier() -> void:
	var l := _lobby()
	app.ctx.profile.pass_state = {"season": 0, "xp": 1250, "premium": false, "claimed_free": [1, 2, 3, 4, 5, 6, 7], "claimed_premium": []}
	l.select_tab(LobbyScreen.TAB_PASS)
	await wait_process_frames(3)
	var t := l.pass_tab
	assert_eq(t.scroll.scroll_vertical, t.focus_scroll(8), "8단계 줄로")
	assert_gt(t.scroll.scroll_vertical, 0)
	t.free_buttons[7].pressed.emit()
	await wait_process_frames(3)
	assert_eq(t.scroll.scroll_vertical, t.focus_scroll(8), "받은 뒤에는 그대로")
	l.select_tab(LobbyScreen.TAB_BATTLE)
	l.select_tab(LobbyScreen.TAB_PASS)
	await wait_process_frames(3)
	assert_eq(t.scroll.scroll_vertical, t.focus_scroll(9), "다시 열면 다음 받을 단계")


func test_pass_claim_box_shows_result() -> void:
	var t := _pass_tab(500)
	t.free_buttons[4].pressed.emit()
	assert_true(_lobby_now().box_result.visible, "5단계 = 일반 상자")
	assert_true(_lobby_now().box_result.box_art.visible, "패스 상자도 상자 단계부터 (165 §4)")


func test_premium_buy_confirm_under_7_days() -> void:
	_now = E + 24 * 86400
	var t := _pass_tab(250)
	var l := _lobby_now()
	var calls := [0]
	app.ctx.iap.purchased.connect(func(_id: String, _ok: bool, _r: String, _c: String) -> void: calls[0] += 1)
	assert_string_contains(t.time_label.text, tr("TIME_DH").format({"d": 6, "h": 0}))
	_buy_premium(t)
	assert_true(l.confirm.visible, "확인 먼저")
	assert_eq(calls[0], 0)
	assert_string_contains(l.confirm.message_label.text, "6")
	l.confirm.ok_button.pressed.emit()
	assert_eq(calls[0], 1)
	assert_true(app.ctx.profile.pass_state["premium"])
	assert_true(_saved().pass_state["premium"])
	assert_true(t.premium_button.disabled)
	assert_eq(t.premium_button.text, tr("PREMIUM_OWNED"))
	assert_false(t.premium_buttons[0].disabled, "프리미엄 받기 가능")


func test_premium_buy_confirm_cancel() -> void:
	_now = E + 24 * 86400
	var t := _pass_tab(0)
	_buy_premium(t)
	_lobby_now().confirm.cancel_button.pressed.emit()
	assert_false(app.ctx.profile.pass_state["premium"])
	assert_false(t.premium_button.disabled)


func test_premium_buy_no_confirm_early() -> void:
	var t := _pass_tab(0)
	_buy_premium(t)
	assert_false(_lobby_now().confirm.visible)
	assert_true(app.ctx.profile.pass_state["premium"])


# ---- 최종 리뷰 I1·I2: 결제·광고 결과는 화면이 바뀌어도 남는다 ----

func test_purchase_survives_leaving_lobby() -> void:
	var s := _shop()
	app.ctx.profile.diamonds = 0
	(app.ctx.iap as FakeIap).hold = true
	s.product_buttons["diamonds_s"].pressed.emit()
	app.start_match("solo")
	await wait_process_frames(2)
	(app.ctx.iap as FakeIap).resolve(true)
	assert_eq(app.ctx.profile.diamonds, 120)
	assert_eq(_saved().diamonds, 120)


func test_purchase_pending_survives_rebuild() -> void:
	var s := _shop()
	var iap := app.ctx.iap as FakeIap
	var calls := [0]
	iap.purchased.connect(func(_id: String, _ok: bool, _r: String, _c: String) -> void: calls[0] += 1)
	iap.hold = true
	s.product_buttons["starter_pack"].pressed.emit()
	_lobby_now().settings.locale_buttons["en"].pressed.emit()
	await wait_process_frames(2)
	var l := _lobby_now()
	l.select_tab(LobbyScreen.TAB_SHOP)
	assert_true(l.shop_tab.product_buttons["starter_pack"].disabled, "새 로비도 잠김")
	l.shop_tab.product_buttons["starter_pack"].pressed.emit()
	iap.resolve(true)
	iap.resolve(true)
	assert_eq(calls[0], 1, "결제 한 번")
	assert_true(app.ctx.profile.starter_pack_bought)
	assert_eq(l.toast.text_label.text, tr("PURCHASE_DONE"), "새 로비가 결과를 보여 준다")


func test_shop_ad_survives_leaving_lobby() -> void:
	var s := _shop()
	app.ctx.profile.gold = 0
	var ads := app.ctx.ads as FakeAds
	ads.hold = true
	s.ad_buttons["gold"].pressed.emit()
	app.start_match("solo")
	await wait_process_frames(2)
	ads.resolve(true)
	assert_eq(app.ctx.profile.gold, 200)
	assert_eq(_saved().gold, 200)


func test_ad_result_of_other_kind_ignored() -> void:
	var s := _shop()
	app.ctx.profile.gold = 0
	var ads := app.ctx.ads as FakeAds
	ads.hold = true
	s.ad_buttons["gold"].pressed.emit()
	ads.finished.emit("double_reward", true)
	assert_eq(app.ctx.profile.gold, 0)
	assert_eq(app.ctx.ad_pending, "gold", "아직 기다림")
	assert_true(s.ad_buttons["gold"].disabled)
	ads.resolve(true)
	assert_eq(app.ctx.profile.gold, 200)


func test_settings_licenses() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	l.settings.license_button.pressed.emit()
	assert_true(l.licenses.visible)
	var t: String = l.licenses.text_label.text
	assert_string_contains(t, "Andrea Calabró")
	assert_string_contains(t, "CC BY 4.0")
	assert_string_contains(t, "https://creativecommons.org/licenses/by/4.0/")
	assert_string_contains(t, Engine.get_license_text().substr(0, 60))
	app.back()
	assert_false(l.licenses.visible, "라이선스부터 닫힘")
	assert_true(l.settings.visible)

# ---- 5단계: 뒤로 가기·방 코드 입력 (구현사항 17 §5·§6) ----

func test_back_closes_top_overlay() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	l.select_tab(LobbyScreen.TAB_SHOP)
	l.shop_tab.box_odds_buttons["normal"].pressed.emit()
	app.back()
	assert_false(l.probability.visible, "맨 위 닫힘")
	assert_true(l.settings.visible, "아래는 그대로")
	app.back()
	assert_false(l.settings.visible)
	assert_false(l.confirm.visible)


func test_back_in_lobby_asks_quit() -> void:
	var l := _lobby()
	var quit := [0]
	app.quit_fn = func() -> void: quit[0] += 1
	app.back()
	assert_true(l.confirm.visible)
	assert_eq(l.confirm.message_label.text, tr("QUIT_CONFIRM"))
	app.back()
	assert_false(l.confirm.visible, "뒤로 가기로 확인 닫기")
	assert_eq(quit[0], 0)
	app.back()
	l.confirm.ok_button.pressed.emit()
	assert_eq(quit[0], 1)


func test_room_code_uppercased_while_typing() -> void:
	var l := _lobby()
	l.battle_tab.friend_button.pressed.emit()
	l.friend_room.join_mode_button.pressed.emit()
	var e := l.friend_room.code_edit
	e.text = "ab1o2c"
	e.text_changed.emit(e.text)
	assert_eq(e.text, "AB2C", "대문자, 코드 글자 밖(1·O) 제거")


# ---- 5단계: 긴 화면 (구현사항 17 §5a) ----

func test_lobby_fits_tall_screen() -> void:
	var l := _lobby()
	l.fit_height(2424)
	assert_eq(l.size.y, 2424.0)
	assert_eq(l.tab_buttons[0].position.y, 2424.0 - 190.0, "탭 줄은 맨 아래")
	assert_eq(l.tabs[LobbyScreen.TAB_BATTLE].size.y, 2424.0 - 340.0, "내용이 늘어난다")
	assert_eq(l.tab_card.size.y, 2424.0 - 340.0, "카드도 늘어난다 (탭 내용과 같이)")
	l.settings_button.pressed.emit()
	assert_eq(l.settings.size.y, 2424.0, "어둡게 덮기도 전체")
	assert_eq(l.settings.panel.position.y, 345.0 - (SettingsOverlay.NICK_ROW + SettingsOverlay.SLOT_SKIP_ROW) / 2 + 252.0, "패널은 세로 가운데 (223: 약관 줄로 55 올림, 272: 내 이름 줄, 299: 슬롯 건너뛰기 줄)")


## 83 §3: 모든 상점 버튼은 자기 카드 안, 같은 카드의 버튼끼리 겹치지 않고, 글자는 버튼 안 (세 언어)
func test_shop_buttons_fit_cards_in_all_languages() -> void:
	var prev := TranslationServer.get_locale()
	var l := _lobby()
	var seen := {}
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for bought in [false, true]:
			# 산 스타터 팩은 특별 상품 칸으로 내려간다 (리뷰 I-1)
			app.ctx.profile.starter_pack_bought = bought
			var s := ShopTab.new()
			l.add_child(s)
			s.setup(app.ctx, l)
			app.ctx.profile.diamonds = 0 if bought else 5000
			s.refresh()
			seen[s.ad_buttons["gold"].text] = true
			var all: Array[Button] = []
			for d: Dictionary in [s.box_open_buttons, s.box_ten_buttons, s.box_odds_buttons, s.ad_buttons, s.product_buttons, s.daily_buttons]:
				for k in d:
					all.append(d[k])
			assert_eq(all.size(), 3 * 3 + 2 + app.ctx.meta.raw["products"].size() + 6)
			for btn: Button in all:
				var card := btn.get_parent() as Control
				assert_true(s.cards.values().has(card), "%s %s 버튼은 카드 안" % [loc, btn.text])
				assert_true(Rect2(Vector2.ZERO, card.size).encloses(Rect2(btn.position, btn.size)), "%s '%s' 카드 밖" % [loc, btn.text])
				var p: Dictionary = (btn as UiButton).layout_parts()
				var fs: int = p["font_size"]
				var tw := btn.get_theme_font("font").get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var sb := btn.get_theme_stylebox("normal")
				assert_gte(fs, UiButton.MIN_FONT, "%s %s 글자 크기" % [loc, btn.text])
				# 아이콘 없는 버튼은 기본 글자 (왼쪽 여백부터)
				var left: float = p["text_pos"].x if (btn as UiButton).icon_tex != null else sb.content_margin_left
				assert_lte(left + tw, btn.size.x - sb.content_margin_right + 0.5, "%s '%s' 글자가 버튼 안" % [loc, btn.text])
				for o: Button in all:
					if o != btn and o.get_parent() == card:
						assert_false(Rect2(btn.position, btn.size).intersects(Rect2(o.position, o.size)), "%s '%s'·'%s' 겹침" % [loc, btn.text, o.text])
			# 리뷰 I-1: 카드 안 글자(이름·설명)가 줄바꿈돼도 아래 버튼을 덮지 않는다
			for card: Control in s.cards.values():
				for lb in card.get_children():
					if not lb is Label:
						continue
					var bottom: float = lb.position.y + maxf(lb.size.y, lb.get_minimum_size().y)
					for btn in card.get_children():
						if btn is Button and btn.position.y > lb.position.y \
								and btn.position.x < lb.position.x + lb.size.x and lb.position.x < btn.position.x + btn.size.x:
							assert_lte(bottom, btn.position.y + 0.5, "%s '%s' 글자가 '%s' 버튼 밑으로" % [loc, lb.text, btn.text])
			s.queue_free()
	app.ctx.profile.starter_pack_bought = false
	assert_eq(seen.size(), 3, "세 언어를 정말 본다")
	TranslationServer.set_locale(prev)


## 83 §3: 카드끼리 겹치지 않고 탭 카드(x 20~1060) 안, 스크롤 내용이 마지막 카드를 덮는다
func test_shop_cards_layout() -> void:
	var s := _shop()
	var rects: Array[Rect2] = []
	for c: Control in s.cards.values():
		if rects.has(Rect2(c.position, c.size)):
			continue
		rects.append(Rect2(c.position, c.size))
	for r in rects:
		assert_gte(r.position.x, 20.0)
		assert_lte(r.end.x, 1060.0)
		assert_lte(r.end.y, s.content.custom_minimum_size.y - 20.0, "스크롤 끝까지")
		for o in rects:
			if o != r:
				assert_false(r.intersects(o), "카드 겹침 %s %s" % [r, o])
	for key in ["SHOP_DAILY", "SHOP_FREE", "SHOP_BOXES", "SHOP_DIAMONDS", "SHOP_SPECIAL"]:
		assert_true(s.section_ribbons.has(key), key)
	var order: Array = s.section_ribbons.keys().map(func(k: String) -> float: return s.section_ribbons[k].position.y)
	var sorted := order.duplicate()
	sorted.sort()
	assert_eq(order, sorted, "일일 → 무료 → 상자 → 다이아 → 특별 순서")
	assert_eq(s.section_ribbons.keys()[0], "SHOP_DAILY")


func _daily_offers() -> Array:
	var c := app.ctx
	return DailyShop.offers(c.meta, c.defs, DailyShop.day_index(c.now(), c.utc_offset_sec))


## 85 §5: 일일 상점 — 배너 다음 카드 6개, 그림·이름·수량·값 버튼, 타이머
func test_shop_daily_cards() -> void:
	var s := _shop()
	app.ctx.profile.gold = 300
	app.ctx.profile.diamonds = 100
	s.refresh()
	var offers := _daily_offers()
	assert_gt(s.section_ribbons["SHOP_DAILY"].position.y, s.featured_card.position.y + s.featured_card.size.y, "배너 다음")
	assert_lt(s.section_ribbons["SHOP_DAILY"].position.y, s.section_ribbons["SHOP_FREE"].position.y, "무료 보상 앞")
	for i in 6:
		var o: Dictionary = offers[i]
		assert_true(s.cards.has("daily_%d" % i))
		assert_eq(s.cards["daily_%d" % i].size, Vector2(320, 440))
		assert_not_null(s.card_art["daily_%d" % i].texture, "그림 %d" % i)
		assert_eq(s.daily_counts[i].text, tr("DAILY_COUNT").format({"n": o["count"]}))
		if o["kind"] == "cards":
			assert_eq(s.daily_names[i].text, app.ctx.vd.name_of("units", o["unit_id"]))
			assert_eq(s.card_art["daily_%d" % i].texture, app.ctx.vd.unit_texture(o["unit_id"]))
		else:
			assert_eq(s.daily_names[i].text, tr("CUR_CORES"))
	assert_eq(s.daily_buttons[0].text, tr("DAILY_FREE"))
	assert_null((s.daily_buttons[0] as UiButton).icon_tex, "무료는 아이콘 없음")
	assert_eq(s.daily_buttons[1].text, "250")
	assert_not_null((s.daily_buttons[1] as UiButton).icon_tex, "골드 아이콘")
	assert_false(s.daily_buttons[1].disabled)
	assert_true(s.daily_buttons[2].disabled, "골드 300 < 400 → 흐리게")
	assert_eq(s.daily_buttons[2].text, "400", "모자라도 값 그대로")
	assert_eq(s.daily_buttons[5].text, "100")
	assert_false(s.daily_buttons[5].disabled)
	var left := DailyShop.seconds_left(app.ctx.now(), app.ctx.utc_offset_sec)
	assert_eq(s.daily_timer.text, tr("DAILY_REFRESH_IN").format({"t": "%02d:%02d:%02d" % [left / 3600, left / 60 % 60, left % 60]}))


## 85 §5: 누르면 지급·결과 오버레이, 산 칸은 구매함, 날이 바뀌면 새 품목
func test_shop_daily_buy_and_new_day() -> void:
	var s := _shop()
	var l := _lobby_now()
	var o: Dictionary = _daily_offers()[0]
	var before := app.ctx.profile.card_count(o["unit_id"])
	s.daily_buttons[0].pressed.emit()
	assert_eq(app.ctx.profile.card_count(o["unit_id"]), before + o["count"])
	assert_eq(_saved().card_count(o["unit_id"]), before + o["count"])
	assert_true(l.box_result.visible)
	assert_true(s.daily_buttons[0].disabled)
	assert_eq(s.daily_buttons[0].text, tr("OWNED"))
	var old_timer: String = s.daily_timer.text
	_now += 86400 + 7
	s.tick()
	var o2: Dictionary = _daily_offers()[0]
	assert_ne(o2["unit_id"], o["unit_id"], "날이 바뀌면 다른 품목 (확인 표상 다름)")
	assert_eq(s.daily_names[0].text, app.ctx.vd.name_of("units", o2["unit_id"]))
	assert_eq(s.card_art["daily_0"].texture, app.ctx.vd.unit_texture(o2["unit_id"]))
	assert_false(s.daily_buttons[0].disabled, "새 날엔 다시 무료")
	assert_eq(s.daily_buttons[0].text, tr("DAILY_FREE"))
	assert_ne(s.daily_timer.text, old_timer)


## 221 §4 (바뀜 2): 새로 고침 버튼 — 파랑 "↻ 무료" 한 번 → 보라 "광고 보기" ×2 → 내일, 다이아는 그대로,
## 남은 횟수 글자, 골드 칸 새 품목·다시 살 수 있음
func test_shop_daily_refresh_button() -> void:
	var s := _shop()
	var c := app.ctx
	c.profile.gold = 5000
	c.profile.diamonds = 0
	s.refresh()
	var b := s.daily_refresh_button as UiButton
	var calls := [0]
	c.ads.finished.connect(func(_k: String, _ok: bool) -> void: calls[0] += 1)
	assert_eq(b.text, tr("DAILY_FREE"))
	assert_eq(b.icon_tex, UiKit.icon("retry"))
	assert_eq(b.theme_type_variation, &"", "무료 차례는 파랑")
	assert_false(b.disabled, "다이아 0이어도 누를 수 있다")
	assert_eq(s.daily_refresh_label.text, tr("DAILY_REFRESH_LEFT").format({"n": 3, "max": 3}))
	s.daily_buttons[1].pressed.emit()
	assert_eq(s.daily_buttons[1].text, tr("OWNED"))
	var day := DailyShop.day_index(c.now(), c.utc_offset_sec)
	var r1: Array = DailyShop.offers(c.meta, c.defs, day, 1)
	b.pressed.emit()
	assert_eq(calls[0], 0, "무료 차례는 광고 없음")
	assert_eq(c.profile.daily["refresh"], 1)
	assert_eq(_saved().daily["refresh"], 1, "저장")
	for i in 5:
		assert_eq(s.daily_names[i].text, c.vd.name_of("units", r1[i]["unit_id"]), "새 품목 %d" % i)
	assert_false(s.daily_buttons[1].disabled, "산 골드 칸을 다시 살 수 있다")
	assert_eq(s.daily_buttons[1].text, "250")
	assert_eq(b.text, tr("AD_WATCH_SHORT"))
	assert_eq(b.icon_tex, UiKit.icon("ad"))
	assert_eq(b.theme_type_variation, &"PurpleButton", "광고 차례는 다른 광고 버튼과 같은 보라")
	assert_eq(s.daily_refresh_label.text, tr("DAILY_REFRESH_LEFT").format({"n": 2, "max": 3}))
	# 새로 고친 뒤 산 품목이 화면에 보인 품목
	var before := c.profile.card_count(r1[1]["unit_id"])
	s.daily_buttons[1].pressed.emit()
	assert_eq(c.profile.card_count(r1[1]["unit_id"]), before + int(r1[1]["count"]))
	b.pressed.emit()
	b.pressed.emit()
	assert_eq([c.profile.daily["refresh"], c.profile.diamonds, calls[0]], [3, 0, 2], "광고 2번, 다이아를 쓰지 않는다")
	assert_true(b.disabled, "하루 최대")
	assert_eq(b.text, tr("DAILY_REFRESH_DONE"))
	assert_null(b.icon_tex)
	assert_eq(s.daily_refresh_label.text, tr("DAILY_REFRESH_LEFT").format({"n": 0, "max": 3}))
	# 날이 바뀌면 다시 무료부터
	_now += 86400 + 7
	s.tick()
	assert_false(b.disabled)
	assert_eq(b.text, tr("DAILY_FREE"))


## 광고 차례: 끝까지 안 보면 그대로 + 안내. 광고 보는 중엔 잠기고 도는 그림, 다른 광고 버튼도 잠김
func test_shop_daily_refresh_ad_flow() -> void:
	var s := _shop()
	var l := _lobby_now()
	var c := app.ctx
	var ads := c.ads as FakeAds
	var b := s.daily_refresh_button as UiButton
	# 무료 차례는 다른 광고를 기다리는 중에도 누를 수 있다
	ads.hold = true
	s.ad_buttons["gold"].pressed.emit()
	assert_false(b.disabled, "무료 차례는 광고와 상관없음")
	b.pressed.emit()
	assert_eq(DailyShop.refresh_count(c.profile, c.day()), 1)
	assert_true(b.disabled, "이제 광고 차례 — 골드 광고 보는 중이라 잠김")
	ads.resolve(true)
	assert_false(b.disabled)
	ads.hold = false
	ads.fail_next = true
	b.pressed.emit()
	assert_eq(DailyShop.refresh_count(c.profile, c.day()), 1, "안 봤으면 안 바뀜")
	assert_eq(l.toast.text_label.text, tr("AD_NOT_FINISHED"))
	assert_false(b.disabled)
	assert_false(s.daily_refresh_spinner.visible)
	ads.hold = true
	b.pressed.emit()
	assert_true(b.disabled, "광고 보는 중 잠금")
	assert_true(s.daily_refresh_spinner.visible, "도는 그림")
	assert_eq(b.text, "")
	assert_true(s.ad_buttons["gold"].disabled, "다른 광고도 기다림")
	b.pressed.emit()
	ads.resolve(true)
	assert_eq(DailyShop.refresh_count(c.profile, c.day()), 2, "한 번만")
	assert_false(s.daily_refresh_spinner.visible)
	assert_false(b.disabled)
	assert_false(s.ad_buttons["gold"].disabled)


## 광고 건너뛰기: 첫 번째 "무료", 그 뒤 새로 고침 아이콘·"새로 고침" — 모두 광고 없이 바로, 하루 횟수는 같다
func test_shop_daily_refresh_ad_free() -> void:
	var s := _shop()
	var c := app.ctx
	var calls := [0]
	c.ads.finished.connect(func(_k: String, _ok: bool) -> void: calls[0] += 1)
	c.profile.ad_free = true
	s.refresh()
	var b := s.daily_refresh_button as UiButton
	assert_eq(b.text, tr("DAILY_FREE"))
	b.pressed.emit()
	assert_eq(b.text, tr("DAILY_REFRESH"))
	assert_eq(b.icon_tex, UiKit.icon("retry"))
	(c.ads as FakeAds).fail_next = true
	b.pressed.emit()
	b.pressed.emit()
	assert_eq(calls[0], 0, "광고를 부르지 않음")
	assert_eq(c.profile.daily["refresh"], 3)
	assert_true(b.disabled, "같은 하루 횟수")
	assert_eq(b.text, tr("DAILY_REFRESH_DONE"))


## 221 §4: 리본 아래 줄 — 타이머·남은 횟수·버튼이 겹치지 않고 글자가 칸 안 (세 언어)
func test_shop_daily_refresh_row_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var s := _shop()
		s.refresh()
		var rects := []
		for lb: Label in [s.daily_timer, s.daily_refresh_label]:
			var fs := lb.get_theme_font_size("font_size")
			var tw := lb.get_theme_font("font").get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			assert_lte(tw, lb.size.x + 0.5, "%s '%s' 글자가 칸 안" % [loc, lb.text])
			rects.append(Rect2(lb.position, lb.size))
		var b := s.daily_refresh_button as UiButton
		assert_gte(b.layout_parts()["font_size"], UiButton.MIN_FONT, loc)
		rects.append(Rect2(b.position, b.size))
		for i in rects.size():
			for j in range(i + 1, rects.size()):
				assert_false(rects[i].intersects(rects[j]), "%s 겹침 %d·%d" % [loc, i, j])
		assert_lt(b.position.y + b.size.y, s.cards["daily_0"].position.y, loc + " 카드 위")
	TranslationServer.set_locale(prev)


## 리뷰 I-1: 화면이 날 바뀜을 아직 못 봤을 때 누르면 값을 치르지 않고, 새 품목으로 다시 채운다
func test_shop_daily_stale_day_refused_and_refilled() -> void:
	var s := _shop()
	app.ctx.profile.gold = 5000
	s.refresh()
	var shown: String = s.daily_names[4].text
	_now += 86400
	s.daily_buttons[4].pressed.emit()
	assert_eq(app.ctx.profile.gold, 5000, "값을 치르지 않음")
	assert_false(_lobby_now().box_result.visible)
	var o2: Dictionary = _daily_offers()[4]
	assert_eq(s.daily_names[4].text, app.ctx.vd.name_of("units", o2["unit_id"]), "새 품목으로")
	assert_ne(s.daily_names[4].text, shown)


## 83 §3-1: 추천 배너 — 새 프로필이면 스타터 팩, 산 뒤 새 로비에는 없고 특별 상품 칸 끝에 "구매함"
func test_shop_featured_banner() -> void:
	var s := _shop()
	assert_not_null(s.featured_card)
	assert_eq(s.product_buttons["starter_pack"].get_parent(), s.featured_card)
	assert_eq(s.cards["starter_pack"], s.featured_card)
	assert_not_null(s.card_art["starter_pack"].texture)
	var icons := s.featured_card.get_children().filter(func(n: Node) -> bool: return n is TextureRect and n != s.card_art["starter_pack"])
	assert_eq(icons.size(), app.ctx.meta.product("starter_pack")["grants"].size())
	for ic: TextureRect in icons:
		assert_not_null(ic.texture, "리뷰 I-1: 받는 것마다 아이콘 (유물 조각은 그 유물 그림)")
	# 205 §4 (175 §2를 바꿈): 확률 글자 줄 대신 상자와 같은 "확률" 버튼 → 확률 창
	assert_false("featured_note" in s, "확률 글자 줄 없음")
	assert_false(_texts(s.featured_card).has(LobbyModel.relic_each_text(app.ctx.meta)))
	var ob: Button = s.featured_odds_button
	assert_not_null(ob)
	assert_eq(ob.get_parent(), s.featured_card)
	assert_eq(ob.text, tr("ODDS"))
	var box_ob: Button = s.box_odds_buttons["normal"]
	assert_eq(ob.size, box_ob.size, "상자 확률 버튼과 같은 크기")
	assert_eq(ob.theme_type_variation, box_ob.theme_type_variation, "같은 모양")
	var card_r := Rect2(Vector2.ZERO, s.featured_card.size)
	var ob_r := Rect2(ob.position, ob.size)
	assert_true(card_r.encloses(ob_r), "배너 안")
	var pb: Button = s.product_buttons["starter_pack"]
	assert_false(ob_r.intersects(Rect2(pb.position, pb.size)), "가격 버튼과 안 겹침")
	for n: Node in s.featured_card.get_children():
		if n is Label:
			var lb := n as Label
			assert_false(ob_r.intersects(Rect2(lb.position, lb.size)), "글자 칸과 안 겹침: " + lb.text)
	var l0 := _lobby_now()
	ob.pressed.emit()
	assert_true(l0.probability.visible)
	assert_string_contains(l0.probability.title_label.text, tr("PRODUCT_STARTER_PACK"))
	assert_string_contains(l0.probability.title_label.text, tr("ODDS"))
	var nf: int = app.ctx.meta.raw["facilities"].size()
	assert_eq(l0.probability.rows.size(), 2 + nf, "확정 둘 + 설비마다")
	var pct := BoxOpener.percent_text((10000 + nf / 2) / nf)
	assert_eq(l0.probability.value_labels.filter(func(v: Label) -> bool: return v.text == pct).size(), nf)
	assert_string_contains(l0.probability.rolls_label.text, LobbyModel.relic_each_text(app.ctx.meta))
	l0.probability.close()
	assert_eq(s.featured_card.position.y, s.content.get_children().map(func(c: Control) -> float: return c.position.y).min(), "맨 위")
	app.ctx.profile.starter_pack_bought = true
	var l := _lobby_now()
	var s2 := ShopTab.new()
	l.add_child(s2)
	s2.setup(app.ctx, l)
	s2.refresh()
	assert_null(s2.featured_card)
	assert_true(s2.product_buttons["starter_pack"].disabled)
	assert_eq(s2.product_buttons["starter_pack"].text, tr("OWNED"))
	assert_gt(s2.cards["starter_pack"].position.y, s2.section_ribbons["SHOP_SPECIAL"].position.y)
	for id in ["ad_free", "pass_premium"]:
		assert_lt(s2.cards[id].position.y + s2.cards[id].position.x * 0.001, s2.cards["starter_pack"].position.y + s2.cards["starter_pack"].position.x * 0.001, "스타터 팩이 맨 뒤")


## 83 §3-3: 상자 카드 — 그림, 열기 버튼은 다이아 아이콘 + 가격
func test_shop_box_cards() -> void:
	var s := _shop()
	app.ctx.profile.diamonds = 1000
	s.refresh()
	for b in app.ctx.meta.raw["boxes"]:
		var id: String = b["id"]
		assert_not_null(s.card_art[id].texture, id)
		var open: UiButton = s.box_open_buttons[id]
		assert_eq(open.text, str(b["price_diamonds"]))
		assert_not_null(open.icon_tex, "다이아 아이콘")
		assert_not_null((s.box_ten_buttons[id] as UiButton).icon_tex)
	assert_eq(s.box_ten_buttons["normal"].text, tr("OPEN_TEN").format({"n": 600}))


## 83 §3-2: 광고 카드 — 남은 횟수 표, 0이면 숨김
func test_shop_ad_badges() -> void:
	var s := _shop()
	assert_true(s.ad_badges["gold"].visible)
	assert_eq(s.ad_badge_labels["gold"].text, tr("AD_LEFT").format({"n": 3}))
	assert_eq(s.ad_buttons["gold"].text, tr("AD_WATCH_SHORT"))
	assert_not_null(s.card_art["free_box"].texture)
	assert_not_null(s.card_art["gold"].texture)
	app.ctx.profile.ads = {"day": app.ctx.day(), "counts": {"gold": 3}}
	s.refresh()
	assert_false(s.ad_badges["gold"].visible)
	assert_eq(s.ad_buttons["gold"].text, tr("AD_DONE_TODAY"))


## 83 §3-4: 다이아 카드 — 수량, 최고 가치 표는 가장 이득인 카드에
func test_shop_diamond_cards() -> void:
	var s := _shop()
	assert_not_null(s.best_badge)
	assert_eq(s.best_badge.get_parent(), s.cards[ShopLayout.best_value(app.ctx.meta)])
	for id in ShopLayout.diamond_products(app.ctx.meta):
		assert_not_null(s.card_art[id].texture, id)
		assert_eq(s.product_desc[id].text, str(ShopLayout.diamond_amount(app.ctx.meta, id)))
		assert_eq(s.product_buttons[id].text, LobbyModel.price_text(app.ctx, id))
	# 215 §3-4: 스토어 가격을 모르면 게임 언어로 (한국어 원화, 일본어 엔, 그 밖 달러)
	assert_eq(s.product_buttons["diamonds_xxl"].text, "₩59,000")
	for k in [["ja", "¥7,800"], ["en", "$49.99"]]:
		TranslationServer.set_locale(k[0])
		s.refresh()
		assert_eq(s.product_buttons["diamonds_xxl"].text, k[1], k[0])
	TranslationServer.set_locale("ko")


## 87 §4: 다이아 카드 두 줄 — 최고 가치 표(둘째 줄 카드)가 윗줄 카드와 겹치지 않는다
func test_shop_diamond_two_rows_badge_clear() -> void:
	var s := _shop()
	var ids := ShopLayout.diamond_products(app.ctx.meta)
	assert_eq(ids.size(), 5)
	assert_gt(s.cards[ids[3]].position.y, s.cards[ids[0]].position.y, "둘째 줄")
	var badge := Rect2(s.best_badge.get_global_rect())
	for id: String in s.cards:
		if s.cards[id] != s.best_badge.get_parent():
			assert_false(badge.intersects(s.cards[id].get_global_rect()), "최고 가치 표가 %s 카드와 겹침" % id)
	var last: Control = s.cards[ids[4]]
	assert_lt(last.position.y + last.size.y, s.section_ribbons["SHOP_SPECIAL"].position.y, "다음 섹션 위")


## 65 §2: 협동 먼저 — 시작(랜덤 매칭) 초록, 친구 주황, 혼자 파랑
func test_battle_tab_button_kinds() -> void:
	var lobby := _lobby()
	var b := lobby.battle_tab
	assert_eq(b.random_button.theme_type_variation, &"PrimaryButton")
	assert_eq(b.friend_button.theme_type_variation, &"OrangeButton")
	assert_eq(b.solo_button.theme_type_variation, &"")
	assert_eq(b.random_button.text, tr("COOP_START"))
	assert_ne(tr("COOP_START"), "COOP_START", "문자열 있음")
	# 105 §3: "같이 하기!" → "협동 시작!", "친구 초대" → "친구와 함께"
	assert_eq(b.random_button.text, "협동 시작!")
	assert_eq(b.friend_button.text, "친구와 함께")
	for loc in ["en", "ja"]:
		TranslationServer.set_locale(loc)
		assert_eq([tr("COOP_START"), tr("MODE_FRIEND")], {"en": ["Start Co-op!", "With a Friend"], "ja": ["協力スタート!", "フレンドと一緒に"]}[loc])
		assert_string_contains(tr("GUIDE_LOBBY_START"), tr("COOP_START"))
	TranslationServer.set_locale("ko")
	assert_string_contains(tr("GUIDE_LOBBY_START"), tr("COOP_START"))
	assert_eq(lobby.theme, UiTheme.shared())


## 시작 버튼: 크게 숨 쉬고(가운데 기준), 빛줄기가 버튼을 가로질러 지나간다
func test_title_start_button_pulses_and_shines() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.set_process(false)
	assert_eq(t.tap_pill.pivot_offset, t.tap_pill.size / 2.0, "가운데 기준으로 커진다")
	t.advance(TitleScreen.PULSE_SEC / 4.0)
	assert_gt(t.tap_pill.scale.x, 1.02, "숨 들이쉼")
	t.advance(TitleScreen.PULSE_SEC / 2.0)
	assert_lt(t.tap_pill.scale.x, 1.0, "숨 내쉼")
	# 리뷰 9d M1: 스킨 모서리가 둥글고 아래 그림자가 있으니, 빛줄기는 안쪽으로 줄인 칸에서만 보인다
	var clip := t.shine.get_parent() as Control
	assert_eq(clip.get_parent(), t.tap_pill)
	assert_true(clip.clip_contents, "빛줄기는 버튼 밖으로 안 나간다")
	assert_gte(clip.position.x, TitleScreen.SHINE_INSET, "둥근 모서리 안")
	assert_gte(clip.position.y, TitleScreen.SHINE_INSET)
	assert_lte(clip.position.x + clip.size.x, t.tap_pill.size.x - TitleScreen.SHINE_INSET)
	assert_lte(clip.position.y + clip.size.y, t.tap_pill.size.y - 14.0 - TitleScreen.SHINE_INSET, "아래 그림자 위")
	assert_eq(t.tap_chips.size(), 2, "양옆 칩")
	for c in t.tap_chips:
		assert_eq(c.get_parent(), t.tap_pill)
	var box := Rect2(t._tap.position, t._tap.size)
	assert_false(box.intersects(Rect2(t.tap_chips[0].position, t.tap_chips[0].size)), "글자와 칩이 안 겹친다")
	assert_false(box.intersects(Rect2(t.tap_chips[1].position, t.tap_chips[1].size)))


## 빛줄기: 천천히 지나가고, 다 지나가면 끝에 남지 않고 쉰다 (사용자 피드백)
func test_title_shine_sweeps_slowly_and_leaves() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.set_process(false)
	assert_gte(TitleScreen.SHINE_SEC, 1.2, "천천히")
	var x0 := t.shine.position.x
	t.advance(TitleScreen.SHINE_SEC / 3.0)
	assert_true(t.shine.visible)
	assert_gt(t.shine.position.x, x0, "오른쪽으로 지나간다")
	t.advance(TitleScreen.SHINE_SEC * 2.0 / 3.0 + 0.05)
	assert_false(t.shine.visible, "쉬는 동안 버튼 끝에 남지 않는다")
	t.advance(TitleScreen.SHINE_REST)
	assert_true(t.shine.visible, "다음 줄기")
	# 지나가는 마지막 순간에는 기운 줄기 전체가 버튼 오른쪽 밖
	var t2: TitleScreen = autofree(TitleScreen.new())
	add_child(t2)
	t2.set_process(false)
	t2.advance(TitleScreen.SHINE_SEC - 0.001)
	var xf := t2.shine.get_transform()
	var left := INF
	for c in [Vector2.ZERO, Vector2(t2.shine.size.x, 0), Vector2(0, t2.shine.size.y), t2.shine.size]:
		left = minf(left, (xf * c).x)
	assert_gt(left, (t2.shine.get_parent() as Control).size.x - 5.0, "끝에서는 버튼 밖")


## 긴 일본어도 칩 사이 칸에 들어간다
func test_title_start_text_fits_all_locales() -> void:
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t: TitleScreen = autofree(TitleScreen.new())
		add_child(t)
		var fs := t._tap.get_theme_font_size("font_size")
		var w := t._tap.get_theme_font(&"font").get_string_size(t._tap.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		assert_lte(w, t._tap.size.x, loc)
		assert_gte(fs, UiTheme.fs(40), loc + " 너무 작아지지 않음")
	TranslationServer.set_locale("ko")


# ---- 7e 공장 배경 (구현사항 43 §3) ----

func test_title_factory_background() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	assert_eq(t._bg.texture.resource_path, UiTheme.TITLE_SKY, "47 §4: 하늘 층")
	assert_eq(t.tap_pill.size, Vector2(640, 150), "큰 시작 버튼")
	assert_eq(t.tap_pill.position, Vector2(220, 1920 - TitleScreen.TAP_BOTTOM), "언덕 위 가운데")
	assert_eq(t._tap.get_parent(), t.tap_pill, "글자는 버튼 안")
	assert_eq(UiTheme.kit_name(t.tap_pill.get_theme_stylebox("panel")), "btn_orange", "주황 버튼 스킨")
	assert_eq(t._tap.get_theme_color("font_color"), Color.WHITE)
	assert_gte(t._tap.get_theme_constant("outline_size"), 12, "굵은 테두리 글자")
	assert_false("art" in t, "옛 타이틀 그림 없음")


func test_title_tap_pill_stays_near_bottom_on_tall_screen() -> void:
	# 최종 리뷰 I-1: 배경은 화면을 덮게 늘어나므로 패널은 아래끝 기준 (43 §3-1)
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.fit_height(2424)
	assert_eq(t._content.position.y + t.tap_pill.position.y, 2424.0 - TitleScreen.TAP_BOTTOM)
	t.fit_height(1920)
	assert_eq(t._content.position.y + t.tap_pill.position.y, 1920.0 - TitleScreen.TAP_BOTTOM)


func test_lobby_background_and_tab_card() -> void:
	var l := _lobby()
	assert_eq(l._bg.texture.resource_path, UiTheme.LOBBY_BG)
	assert_true(l.tab_card.get_index() < l.tabs[0].get_index(), "카드는 탭 아래")
	# 최종 리뷰 M-6: 카드가 탭 내용 영역 전체를 덮는다 (스크롤 목록이 틈으로 비치지 않게)
	assert_eq(l.tab_card.position.y, l.tabs[0].position.y)
	assert_eq(l.tab_card.position.y + l.tab_card.size.y, l.tabs[0].position.y + l.tabs[0].size.y)
	assert_eq(UiTheme.kit_name(l.tab_card.get_theme_stylebox("panel")), "panel_cream")
	assert_false(l.tab_card.visible, "전투 탭은 카드 없음")
	l.select_tab(LobbyScreen.TAB_SHOP)
	assert_true(l.tab_card.visible)
	l.select_tab(LobbyScreen.TAB_BATTLE)
	assert_false(l.tab_card.visible)


func test_battle_tab_layout() -> void:
	_check_battle_layout(_lobby().battle_tab, 1580.0)


## 65 §2: 긴 화면 — 아래 묶음은 탭 아래에 붙고 그림은 가운데로
func test_battle_tab_tall_screen() -> void:
	var l := _lobby()
	l.fit_height(2400)
	var b := l.battle_tab
	var h := 2400.0 - 340.0
	assert_eq(b.size.y, h)
	assert_eq(b.friend_button.position.y + b.friend_button.size.y, h - 20)
	_check_battle_layout(b, h)
	l.fit_height(1920)
	_check_battle_layout(b, 1580.0)


func _check_battle_layout(b: BattleTab, h: float) -> void:
	assert_eq(b.hero.texture.resource_path, "res://assets/sprites/bg/battle_hero/base.png", "71 §3: 파란 로봇을 뺀 바탕")
	assert_eq(b.hero.size, Vector2(768, 640))
	assert_eq(b.hero.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	var top := BattleTab.HERO_TOP
	assert_eq(b.hero.position, Vector2(156, top + floorf((h - BattleTab.BOTTOM_GROUP - top - 640) / 2)))
	assert_false("info_card" in b, "옛 정보 카드 없음")
	assert_false("info_bubble" in b, "카운터 한도·배속 말풍선 없음")
	var hero := Rect2(b.hero.position, b.hero.size)
	var start := Rect2(b.random_button.position, b.random_button.size)
	var friend := Rect2(b.friend_button.position, b.friend_button.size)
	var solo := Rect2(b.solo_button.position, b.solo_button.size)
	assert_gte(hero.position.y, top, "그림은 위 여백 아래")
	assert_lte(hero.end.y, start.position.y, "그림 아래 시작")
	assert_lte(start.end.y, friend.position.y, "시작 아래 친구")
	assert_eq(friend.position.y, solo.position.y, "친구·혼자 한 줄")
	assert_lte(friend.end.x, solo.position.x)
	var area := start.get_area()
	assert_gt(area, friend.get_area(), "시작 버튼이 가장 큼")
	assert_gt(friend.get_area(), solo.get_area())
	for r: Rect2 in [hero, start, friend, solo]:
		assert_true(Rect2(0, 0, 1080, h).encloses(r), str(r))


## 65 §4: 세 언어에서 버튼 글자가 칸 안
func test_battle_tab_text_fits() -> void:
	var prev := TranslationServer.get_locale()
	var starts := {}
	# 앱 부팅이 언어를 프로필·기기 언어로 되돌리므로, 로비를 만든 뒤 언어를 바꾸고 전투 탭을 새로 짓는다
	var l := _lobby()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var b := BattleTab.new()
		b.setup(app.ctx)
		l.add_child(b)
		starts[b.random_button.text] = true
		for btn: UiButton in [b.random_button, b.friend_button, b.solo_button]:
			var p := btn.layout_parts()
			var fs: int = p["font_size"]
			var tw := btn.get_theme_font("font").get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var sb := btn.get_theme_stylebox("normal")
			assert_gte(fs, 30, "%s %s 글자 크기" % [loc, btn.text])
			assert_gte(p["text_pos"].x, sb.content_margin_left - 0.01, "%s %s" % [loc, btn.text])
			assert_lte(p["text_pos"].x + tw, btn.size.x - sb.content_margin_right + 0.01, "%s %s" % [loc, btn.text])
	assert_eq(starts.size(), 3, "세 언어를 정말 본다 (리뷰 I-1)")
	TranslationServer.set_locale(prev)


# ---- 7f 배경 움직임 (구현사항 45 §3) ----

func test_title_ambient_layer_above_background() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	assert_not_null(t.ambient)
	assert_lt(t.ambient.get_index(), t._content.get_index(), "글자 아래")
	assert_eq(t.ambient_back.clouds.size(), 3, "47 §4: 귀여운 구름은 뒤층")
	assert_not_null(t.ambient.drone)


func test_title_advance_moves_layer_and_bobs_title() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	# 137 §3: 엠블럼과 글자가 한 묶음(logo)으로 흔들린다
	var y0 := TitleScreen.LOGO_Y
	assert_eq(t.logo.position.y, y0)
	t.advance(0.75)  # 3초 주기의 1/4: sin(π/2) = 1 → +8
	assert_almost_eq(t.ambient.time, 0.75, 0.001)
	assert_almost_eq(t.logo.position.y, y0 + 8.0, 0.01)
	t.advance(1.5)  # 3/4 주기
	assert_almost_eq(t.logo.position.y, y0 - 8.0, 0.01)


func test_title_fit_height_fits_layer() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.fit_height(2424)
	assert_eq(t.ambient.size, Vector2(1080, 2424))
	assert_almost_eq(t.ambient.pixel_scale, 2424.0 / 640.0, 0.001)


func test_lobby_ambient_layer() -> void:
	var l := _lobby()
	assert_not_null(l.ambient)
	assert_eq(l.ambient.get_index(), l._bg.get_index() + 1, "배경 바로 위")
	assert_eq(l.ambient.puffs.size(), 4)
	assert_null(l.ambient.drone)
	l.step(0.5)
	assert_almost_eq(l.ambient.time, 0.5, 0.001, "step이 층을 진행")
	l.fit_height(2424)
	assert_eq(l.ambient.size, Vector2(1080, 2424))


# ---- 7g 타이틀 층 분리 (구현사항 47 §4) ----

func test_title_layer_order() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	assert_not_null(t.town)
	assert_eq(t.town.texture.resource_path, UiTheme.TITLE_TOWN)
	var order := [t._bg, t.ambient_back, t.town, t.ambient, t._content]
	for i in order.size() - 1:
		assert_eq(order[i + 1].get_index(), order[i].get_index() + 1, "하늘 → 뒤층 → 마을 → 앞층 → 글자 (%d)" % i)
	assert_eq(t.ambient_back.sways.size(), 7, "그림 구름 7조각")
	assert_eq(t.ambient.blinks.size(), 3)
	assert_eq(t.ambient.clouds.size(), 0)
	for r: TextureRect in [t._bg, t.town]:
		assert_eq(r.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED)
		assert_eq(r.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(r.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_title_layers_fit_tall_screen() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.fit_height(2424)
	for c: Control in [t._bg, t.town, t.ambient_back, t.ambient]:
		assert_eq(c.size, Vector2(1080, 2424))
	assert_almost_eq(t.ambient_back.origin.x, (1080.0 - 360.0 * 2424.0 / 640.0) / 2.0, 0.01)


func test_title_advance_moves_both_layers() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.advance(1.0)
	assert_almost_eq(t.ambient_back.time, 1.0, 0.001)
	assert_almost_eq(t.ambient.time, 1.0, 0.001)


func test_title_falls_back_to_single_picture() -> void:
	# 47 §4: 하늘이나 마을이 없으면 7e처럼 한 장, 그림 구름·깜빡임 없음
	var t: TitleScreen = autofree(TitleScreen.new("res://no/sky.png", UiTheme.TITLE_TOWN))
	add_child(t)
	assert_eq(t._bg.texture.resource_path, UiTheme.TITLE_BG)
	assert_null(t.town)
	assert_eq(t.ambient_back.sways.size(), 0)
	assert_eq(t.ambient_back.clouds.size(), 3)
	assert_eq(t.ambient.blinks.size(), 0)
	t.advance(1.0)
	t.fit_height(2424)
	var t2: TitleScreen = autofree(TitleScreen.new(UiTheme.TITLE_SKY, "res://no/town.png"))
	add_child(t2)
	assert_eq(t2._bg.texture.resource_path, UiTheme.TITLE_BG)
	assert_null(t2.town)


func test_title_belts_in_front_layer() -> void:
	# 49 §3: 컨베이어는 앞층 (마을 위), 한 장 그림으로 돌아가도 그대로
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	assert_eq(t.ambient.belt_boxes.size(), 6)
	var f: TitleScreen = autofree(TitleScreen.new("res://no/sky.png"))
	add_child(f)
	assert_eq(f.ambient.belt_boxes.size(), 6)


## 63 §2·리뷰 I-1: 크림 카드 위에 놓이는 상점·유닛·패스 탭 글자도 크림 테마 (INK, 외곽선 없음)
func test_card_tabs_use_cream_theme() -> void:
	var l := _lobby()
	for t: Control in [l.shop_tab, l.pass_tab]:
		assert_eq(t.theme, UiTheme.on_cream())
	assert_eq(l.units_tab.theme, UiTheme.shared(), "유닛 탭은 어두운 PCB 판 위 (163 §3)")
	assert_null(l.battle_tab.theme, "전투 탭은 카드 없음")


## 리뷰 I-2: 유닛 상세 보너스 줄 — 달성은 초록 글자, 미달성은 흐린 글자 (크림 위에서 구분)
func test_unit_detail_bonus_colors() -> void:
	var l := _lobby()
	var ms: Array = app.ctx.meta.unit_levels()["milestones"]
	app.ctx.profile.unit_levels["silicon"] = int(ms[0][0])
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	var d := l.unit_detail
	var bl := UnitUpgrade.bonus_lines(app.ctx.meta, app.ctx.defs.unit_by_id["silicon"], app.ctx.profile.unit_level("silicon"))
	var seen := {}
	for i in d.bonus_labels.size():
		var want := UiTheme.GOOD_INK if bl[i]["reached"] else UiTheme.DIM_INK
		assert_eq(d.bonus_labels[i].get_theme_color("font_color"), want, str(i))
		assert_eq(d.bonus_labels[i].modulate, Color.WHITE)
		seen[bl[i]["reached"]] = true
	assert_eq(seen.size(), 2, "달성·미달성 둘 다 있음")


## 69 §2: 로비 팝업 모두 리본·X 자리 (패널 가로 안, 화면 안, 내용과 안 겹침)
func test_lobby_overlays_ribbon_and_close() -> void:
	var l := _lobby()
	var all := OverlayCheck.all(l)
	assert_gte(all.size(), 11)
	for o in all:
		for p in OverlayCheck.problems(o):
			fail_test(p)


## 69 §2: 이름이 제목인 팝업은 set_title로 리본이 보인다
func test_unit_detail_title_in_ribbon() -> void:
	var l := _lobby()
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.unit_buttons["silicon"].pressed.emit()
	assert_true(l.unit_detail.ribbon.visible)
	assert_eq(l.unit_detail.title_label.text, app.ctx.vd.name_of("units", "silicon"))
	l.facility_detail.show_facility(app.ctx.meta.raw["facilities"][0]["id"])
	assert_true(l.facility_detail.ribbon.visible)
	l.probability.show_box("legendary")
	assert_true(l.probability.ribbon.visible)
	assert_lte(l.probability.title_label.get_minimum_size().x, l.probability.title_label.size.x)


## 69 §4: 크림 탭 안 버튼 속 이름은 흰 글자 + 외곽선, 등급 머리글은 외곽선
func test_units_tab_button_labels_white() -> void:
	var l := _lobby()
	var lab: Label = l.units_tab.level_labels["silicon"]
	assert_eq(lab.theme, UiTheme.shared())
	assert_eq(lab.get_theme_color("font_color"), UiTheme.TEXT)
	# 159 §4: 버튼 속 라벨은 버튼 글자처럼 굵은 외곽선 (ButtonLabel)
	assert_eq(lab.get_theme_constant("outline_size"), UiTheme.BTN_OUTLINE_SIZE)
	for id in l.units_tab.facility_labels:
		assert_eq(l.units_tab.facility_labels[id].theme, UiTheme.shared())
		assert_eq(l.units_tab.facility_labels[id].theme_type_variation, &"ButtonLabel")
	# 205 §2-2: 이름도 흰 ButtonLabel
	var nm: Label = l.units_tab.name_labels["silicon"]
	assert_eq(nm.theme, UiTheme.shared())
	assert_eq(nm.theme_type_variation, &"ButtonLabel")
	assert_eq(lab.theme_type_variation, &"ButtonLabel")


## 69 §4: 유닛 상세 등급 글자 외곽선
func test_unit_detail_grade_outline() -> void:
	var l := _lobby()
	l.unit_detail.show_unit("silicon")
	var g := l.unit_detail.grade_label
	assert_eq(g.get_theme_constant("outline_size"), UiTheme.OUTLINE_SIZE)
	assert_eq(g.get_theme_color("font_color"), ViewPalette.grade_color(app.ctx.defs.unit_by_id["silicon"].grade))


## 195 §3: 매칭 창 — 찾는 중 마스코트(랜덤 매칭 그림)가 위아래로 흔들리고, 그림·시간·오류·버튼이 겹치지 않는다
func test_matching_mascot_bobs_and_layout() -> void:
	var l := _lobby()
	var m := l.matchmaking
	m.begin()
	assert_eq(m.search_icon.texture, UiKit.icon("mode_random"))
	var y0 := m.search_icon.position.y
	m.advance(MatchmakingOverlay.BOB_PERIOD / 4.0)
	assert_almost_eq(m.search_icon.position.y, y0 - MatchmakingOverlay.BOB_AMP, 0.5, "4분의 1 주기에 가장 위")
	m.advance(MatchmakingOverlay.BOB_PERIOD / 2.0)
	assert_almost_eq(m.search_icon.position.y, y0 + MatchmakingOverlay.BOB_AMP, 0.5, "4분의 3 주기에 가장 아래")
	var icon_bottom := MatchmakingOverlay.ICON_Y + MatchmakingOverlay.ICON_SIZE + MatchmakingOverlay.BOB_AMP
	assert_lte(icon_bottom, m.elapsed_label.position.y, "그림이 시간 위")
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		UiTheme.apply_locale_font(loc)  # 일본어 글꼴은 글자 높이가 크다 (195 최종 리뷰)
		assert_lte(m.elapsed_label.get_minimum_size().y, m.elapsed_label.size.y, "%s 시간 글자 높이" % loc)
	UiTheme.apply_locale_font(prev)
	assert_lte(m.elapsed_label.position.y + m.elapsed_label.size.y, m.error_label.position.y, "시간이 오류 위")
	assert_lte(m.error_label.position.y + m.error_label.size.y, m.cancel_button.position.y, "오류가 버튼 위")
	assert_gte(MatchmakingOverlay.ICON_Y - MatchmakingOverlay.BOB_AMP, 90.0, "그림이 제목 리본 아래")
	m.close()


## 69 §4: 친구 방·매칭 오류 글자 = DANGER_INK
func test_error_labels_danger_ink() -> void:
	var l := _lobby()
	assert_eq(l.friend_room.error_label.get_theme_color("font_color"), UiTheme.DANGER_INK)
	assert_eq(l.matchmaking.error_label.get_theme_color("font_color"), UiTheme.DANGER_INK)


## 71 §3: 전투 탭이 보일 때만 무대가 움직인다
func test_hero_motion_runs_on_battle_tab_only() -> void:
	var l := _lobby()
	var m := l.battle_tab.hero_motion
	assert_not_null(m)
	l.step(0.5)
	assert_almost_eq(m.time, 0.5, 0.001)
	l.select_tab(LobbyScreen.TAB_SHOP)
	l.step(0.5)
	assert_almost_eq(m.time, 0.5, 0.001, "다른 탭에서는 멈춤")
	l.select_tab(LobbyScreen.TAB_BATTLE)
	l.select_tab(LobbyScreen.TAB_BATTLE)
	assert_eq(l.battle_tab.hero.get_child_count(), 1, "탭을 오가도 조각이 쌓이지 않음")


## 105 §4: 혼자 하기 아이콘이 잘려 보이지 않게 네 변에 투명 여백
func test_solo_icon_has_margin() -> void:
	var img := (load("res://assets/sprites/ui/mode_solo.png") as Texture2D).get_image()
	var used := img.get_used_rect()
	assert_true(used.position.x >= 1 and used.position.y >= 1, "왼쪽·위 여백 %s" % used)
	assert_true(used.end.x <= img.get_width() - 1 and used.end.y <= img.get_height() - 1, "오른쪽·아래 여백 %s" % used)


## 107 §2, 161 §3: 유닛 상세 그림 뒤 = 등급 색 칩 카드 틀
func test_unit_detail_icon_on_grade_panel() -> void:
	var l := _lobby()
	for id in ["silicon", "transistor", "gaming_pc"]:
		l.unit_detail.show_unit(id)
		var g: int = app.ctx.defs.unit_by_id[id].grade
		assert_eq(UiTheme.kit_name(l.unit_detail.icon_panel.get_theme_stylebox("panel")), "card_" + UiTheme.GRADE_KITS[g].trim_prefix("btn_"), id)


func _texts(n: Node) -> Array[String]:
	var out: Array[String] = []
	for c in n.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	return out


## 107 §3 (205 §2가 바꿈): 칩 카드 — 등급 바탕, 이름, 레벨 표 Lv, 카드 막대(가진/필요), 강화 가능 초록, 최대 "최대"
func test_unit_cards_level_style() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	var ul := app.ctx.meta.unit_levels()
	var t := l.units_tab
	l.select_tab(LobbyScreen.TAB_UNITS)
	for u: UnitDef in app.ctx.defs.units:
		var b: Button = t.unit_buttons[u.id]
		assert_eq(UiTheme.kit_name(b.get_theme_stylebox("normal")), "card_" + UiTheme.GRADE_KITS[u.grade].trim_prefix("btn_"), u.id)
		assert_eq(t.name_labels[u.id].text, app.ctx.vd.name_of("units", u.id), "205 §2: 카드에 이름 " + u.id)
		assert_eq(t.level_labels[u.id].text, "Lv 1")
		assert_eq(t.level_labels[u.id].get_parent(), t.level_badges[u.id], "레벨은 레벨 표 안")
		assert_eq(_color(t.level_badges[u.id]), UnitsTab.BADGE_BG, "강화 못 하면 남색 표")
	var need: int = ul["upgrade_cards"][0]
	assert_eq(t.card_texts["silicon"].get_theme_color("font_color"), UiTheme.TEXT, "막대 글자는 흰 글자 + 외곽선")
	assert_eq(t.card_texts["silicon"].get_theme_constant("outline_size"), UiTheme.OUTLINE_SIZE)
	assert_eq(t.card_texts["silicon"].text, "0/%d" % need)
	assert_eq(t.card_bars["silicon"].size.x, 0.0)
	assert_eq(UiTheme.kit_name(t.card_fills["silicon"].get_theme_stylebox("panel")), "bar_blue")
	assert_eq(t.card_icons["silicon"].texture.resource_path, UnitsTab.CARD_ICON, "아직이면 카드 그림")
	p.gold = 100000
	p.cards["silicon"] = need
	t.refresh()
	assert_eq(t.card_texts["silicon"].text, "%d/%d" % [need, need])
	assert_eq(t.card_bars["silicon"].size.x, UnitsTab.BAR.x, "가득")
	assert_eq(UiTheme.kit_name(t.card_fills["silicon"].get_theme_stylebox("panel")), "bar_green", "강화 가능 초록")
	assert_eq(t.card_icons["silicon"].texture.resource_path, UnitsTab.UPGRADE_ICON, "강화 가능이면 위 화살표")
	assert_eq(_color(t.level_badges["silicon"]), UnitsTab.BADGE_UP_BG, "205 §2-3: 강화 가능이면 레벨 표 초록")
	p.cards["silicon"] = need * 2
	t.refresh()
	assert_eq(t.card_bars["silicon"].size.x, UnitsTab.BAR.x, "넘쳐도 가득까지")
	p.unit_levels["germanium"] = ul["max_level"]
	t.refresh()
	assert_eq(t.level_labels["germanium"].text, "Lv %d" % ul["max_level"])
	assert_eq(t.card_texts["germanium"].text, tr("UPGRADE_MAX"))
	assert_eq(t.card_bars["germanium"].size.x, UnitsTab.BAR.x)
	p.cards["silicon"] = need / 2
	t.refresh()
	# 아이콘이 덮는 왼쪽 FILL_START를 뺀 나머지에 비율을 매긴다 (109 §2, 최종 리뷰 I-1)
	assert_eq(t.card_bars["silicon"].size.x, UnitsTab.FILL_START + floorf((UnitsTab.BAR.x - UnitsTab.FILL_START) * (need / 2) / float(need)), "보이는 폭 = 비율")
	var tung_need: int = ul["upgrade_cards"][p.unit_level("tungsten") - 1]
	p.cards["tungsten"] = 1
	t.refresh()
	assert_gt(t.card_bars["tungsten"].size.x, UnitsTab.FILL_START, "1/%d도 아이콘 밖에 보인다" % tung_need)
	assert_eq(t.card_fills["silicon"].size, UnitsTab.BAR, "채움 그림은 홈 크기 그대로 (잘라 보임)")
	assert_true(t.card_bars["silicon"].clip_contents)
	for u: UnitDef in app.ctx.defs.units:
		assert_eq(UiTheme.kit_name(t.card_tracks[u.id].get_theme_stylebox("panel")), "bar_track")
		var ic: TextureRect = t.card_icons[u.id]
		var tx: Label = t.card_texts[u.id]
		assert_gte(tx.get_global_rect().position.x, ic.get_global_rect().end.x - 2, "막대 글자가 아이콘과 겹치지 않음 " + u.id)
		assert_lte(_tw(tx), tx.size.x, "막대 글자 폭 " + u.id)
	t.unit_buttons["silicon"].pressed.emit()
	assert_eq(l.unit_detail.title_label.text, app.ctx.vd.name_of("units", "silicon"), "누르면 이름")


## 205 §2-2: 세 언어 카드 이름(유닛 30·설비 7)이 칸 안 — 한 줄은 26px 이상, 두 줄은 22px 이상, 다른 칸과 겹치지 않음
func test_unit_card_names_fit_all_locales() -> void:
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var l := _lobby()
		var t := l.units_tab
		l.select_tab(LobbyScreen.TAB_UNITS)
		var cards := {}
		for u: UnitDef in app.ctx.defs.units:
			cards[u.id] = [t.name_labels[u.id], t.unit_icons[u.id], t.card_tracks[u.id], t.card_icons[u.id], t.level_badges[u.id]]
			assert_eq(t.name_labels[u.id].text, app.ctx.vd.name_of("units", u.id))
		for id in t.facility_buttons:
			cards["fac:" + id] = [t.facility_names[id], t.facility_icons[id], _relic_track(t, id), t.facility_bar_icons[id], t.facility_badges[id]]
			assert_eq(t.facility_names[id].text, tr("FAC_" + String(id).to_upper()))
		for key in cards:
			var nl: Label = cards[key][0]
			var r := Rect2(nl.position, nl.size)
			assert_eq(r, Rect2(UnitsTab.NAME_POS, UnitsTab.NAME_SIZE), "%s %s 이름 칸" % [loc, key])
			var fsz := nl.get_theme_font_size("font_size")
			if nl.autowrap_mode == TextServer.AUTOWRAP_OFF:
				assert_gte(fsz, UnitsTab.NAME_ONE_MIN, "%s %s 한 줄 글자 크기" % [loc, key])
				assert_lte(_tw(nl), UnitsTab.NAME_SIZE.x, "%s %s 한 줄 폭" % [loc, key])
			else:
				assert_gte(fsz, UiButton.MIN_FONT, "%s %s 두 줄 글자 크기" % [loc, key])
				var font := nl.get_theme_font("font")
				var n := _wrapped_lines(nl).size()
				assert_lte(n, 2, "%s %s 두 줄까지" % [loc, key])
				assert_lte(n * font.get_height(fsz) + (n - 1) * nl.get_theme_constant("line_spacing"), UnitsTab.NAME_SIZE.y, "%s %s 두 줄 높이" % [loc, key])
				assert_eq(nl.max_lines_visible, 2)
				assert_false(nl.clip_text, "%s %s 두 줄은 잘리지 않게" % [loc, key])
				for line in _wrapped_lines(nl):
					assert_lte(nl.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x, UnitsTab.NAME_SIZE.x, "%s %s 줄 폭 %s" % [loc, key, line])
			for other: Control in cards[key].slice(1):
				assert_false(r.intersects(Rect2(other.position, other.size)), "%s %s 이름이 %s와 겹침" % [loc, key, other.name])
	TranslationServer.set_locale("ko")


func _relic_track(t: UnitsTab, id: String) -> Control:
	return (t._relic_bars[id] as Dictionary)["track"]


## 줄바꿈된 라벨의 줄 글자 (TextParagraph로 같은 폭에서 나눔)
func _wrapped_lines(l: Label) -> Array[String]:
	var para := TextParagraph.new()
	para.add_string(l.text, l.get_theme_font("font"), l.get_theme_font_size("font_size"))
	para.width = UnitsTab.NAME_SIZE.x
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var out: Array[String] = []
	for i in para.get_line_count():
		var rg := para.get_line_range(i)
		out.append(l.text.substr(rg.x, rg.y - rg.x).strip_edges())
	return out


## 205 §2-3: 강화할 수 있으면 막대 왼쪽 위 화살표가 위아래로 흔들린다, 아니면 제자리
func test_upgrade_arrow_bobs() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	var t := l.units_tab
	l.select_tab(LobbyScreen.TAB_UNITS)
	p.gold = 100000
	p.cards["silicon"] = app.ctx.meta.unit_levels()["upgrade_cards"][0]
	t.refresh()
	var ic: TextureRect = t.card_icons["silicon"]
	var still: TextureRect = t.card_icons["tungsten"]
	var ys := {}
	for k in 6:
		t.advance(0.2)
		ys[ic.position.y] = true
		assert_eq(still.position, UnitsTab.ICON_POS, "강화 못 하면 제자리")
	assert_gt(ys.size(), 2, "흔들림")
	for y: float in ys:
		assert_lte(absf(y - UnitsTab.ICON_POS.y), UnitsTab.BOB_PX + 0.01)
	# 시간은 로비 step이 준다 (auto_process를 끄면 실제 프레임으로 움직이지 않음, 리뷰 3)
	var y0 := ic.position.y
	l.step(0.3)
	assert_ne(ic.position.y, y0, "step이 흔든다")
	p.cards["silicon"] = 0
	t.refresh()
	t.advance(0.2)
	assert_eq(ic.position, UnitsTab.ICON_POS, "강화 못 하게 되면 제자리로")


## 205 §2-4: 등급 제목 = 등급 젤리 띠 + 등급 색 선, 첫 카드와 안 겹침
func test_grade_ribbons() -> void:
	var l := _lobby()
	var t := l.units_tab
	l.select_tab(LobbyScreen.TAB_UNITS)
	assert_eq(t.grade_ribbons.size(), app.ctx.defs.units_by_grade.size())
	for g in t.grade_ribbons.size():
		var rb: Panel = t.grade_ribbons[g]
		assert_eq(UiTheme.kit_name(rb.get_theme_stylebox("panel")), UiTheme.GRADE_KITS[g], "등급 %d 띠 스킨" % g)
		assert_eq(rb.size, UnitsTab.RIBBON)
		var lb: Label = rb.get_child(0)
		assert_eq(lb.text, tr("GRADE_%d" % g))
		assert_eq(lb.theme_type_variation, &"ButtonLabel")
		assert_eq(t.grade_lines[g].color, ViewPalette.grade_color(g))
		assert_gt(t.grade_lines[g].position.x, rb.position.x + rb.size.x, "선은 띠 오른쪽")
		var first: UnitDef = app.ctx.defs.units_by_grade[g][0]
		var b: Button = t.unit_buttons[first.id]
		assert_gte(b.position.y, rb.position.y + rb.size.y, "띠 아래에 카드")


## 글자 폭 (현재 글자 크기)
func _tw(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


## 107 §1 · 117: 1.3배 글자에도 유닛·설비 상세 글자가 칸 안, 구역이 겹치지 않음 (세 언어)
func test_details_fit_panel_all_locales() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.gold = 1234567
	for f in app.ctx.meta.raw["facilities"]:
		p.facility_shards[f["id"]] = 9999
	p.cores = 999
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		for id in ["gaming_pc", "server", "supercomp", "smartphone", "drone", "psu", "cooling_sys", "silicon", "germanium"]:
			l.unit_detail.show_unit(id)
			var d := l.unit_detail
			var one_line: Array[Label] = [d.level_label, d.no_skill_label]
			for pill: CostPill in d.cost_pills:
				one_line.append(pill.label)
			for r in d.stat_rows:
				one_line.append_array([r["name"], r["value"], r["plus"]])
			for r in d.skill_rows:
				if r["root"].visible:
					one_line.append_array([r["name"], r["trigger"]])
					var desc: Label = r["desc"]
					assert_lte(desc.get_minimum_size().y, desc.size.y, "%s %s 설명 높이" % [loc, id])
					assert_lte(desc.size.y, d.SKILL_DESC_H, "%s %s 설명 두 줄" % [loc, id])
			one_line.append_array(d.bonus_labels)
			for lb in one_line:
				assert_lte(_tw(lb), lb.size.x, "%s %s: %s" % [loc, id, lb.text])
				var gx := lb.get_global_rect().end.x - d.panel.get_global_rect().position.x
				assert_lte(gx, d.panel.size.x - 20, "%s %s 창 안: %s" % [loc, id, lb.text])
			var last: Control = d.skill_rows[d.skill_rows.size() - 1]["root"]
			assert_lte(last.position.y + last.size.y, d.level_label.position.y, "스킬이 보너스 머리 위")
			var cell: Control = d.bonus_cells[d.bonus_cells.size() - 1]
			assert_lte(cell.position.y + cell.size.y, d.cost_pills[0].position.y, "보너스가 비용 위")
		for fid in ["cleanroom_filter", "chiller", "probe_card", "ion_implanter", "etch_chamber", "wafer_cassette", "gold_wire"]:
			l.facility_detail.show_facility(fid)
			var f := l.facility_detail
			for lb: Label in [f.cost_pills[0].label, f.cost_pills[1].label, f.effect_label, f.level_label, f.next_label, f.title_label]:
				assert_lte(_tw(lb), lb.size.x, "%s %s: %s" % [loc, fid, lb.text])
	TranslationServer.set_locale(prev)


## 107 §1: 패스 탭 프리미엄 구매 버튼(왕관 아이콘 + 글자, 183 §3-3) 글자가 버튼 안에 (세 언어, 탭을 연 뒤) — 옆으로 누르지 않고
func test_pass_premium_button_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var l := _lobby()
		l.select_tab(LobbyScreen.TAB_PASS)
		await wait_process_frames(3)
		var b := l.pass_tab.premium_button as UiButton
		var lp := b.layout_parts()
		assert_false(lp.has("text_scale_x"), "%s: %s 옆으로 눌림" % [loc, b.text])
		assert_gte(int(lp["font_size"]), 26, "%s: %s 글자가 너무 작음" % [loc, b.text])
		assert_gte((lp["icon"] as Rect2).size.x, 32.0, "왕관 아이콘")
	TranslationServer.set_locale(prev)


# ---- 8z 제목·로고 (구현사항 137) ----

func test_game_title_in_three_languages() -> void:
	var prev := TranslationServer.get_locale()
	var want := {"ko": "팹팹 디펜스", "en": "FabFab Defense", "ja": "ファブファブ ディフェンス"}
	for loc: String in want:
		TranslationServer.set_locale(loc)
		assert_eq(tr("GAME_TITLE"), want[loc], loc)
	TranslationServer.set_locale(prev)


## 145 §3: 언어별 금속 도트 글자 로고 (엠블럼 아래, 최근접 3배, 라벨 숨김)
func test_title_wordmark_per_locale() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t: TitleScreen = autofree(TitleScreen.new())
		add_child(t)
		assert_not_null(t.word, loc)
		assert_eq(t.word.texture.resource_path, UiTheme.LOGO_WORD % loc)
		assert_eq(t.word.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(t.word.get_parent(), t.logo)
		assert_eq(t.word.size, t.word.texture.get_size() * TitleScreen.WORD_SCALE)
		assert_almost_eq(t.word.position.x + t.word.size.x / 2.0, 540.0, 1.0, loc + " 가운데")
		assert_lte(t.word.size.x, TitleScreen.TITLE_W, loc + " 폭 안")
		assert_gt(t.word.position.y, t.emblem.position.y + t.emblem.size.y / 2.0, loc + " 엠블럼 아래")
		assert_false(t.title_label.visible, loc + " 글꼴 제목은 숨김")
	TranslationServer.set_locale(prev)


func test_title_wordmark_unknown_locale_falls_back_to_en() -> void:
	assert_eq(UiTheme.logo_word_path("de_DE"), UiTheme.LOGO_WORD % "en")
	assert_eq(UiTheme.logo_word_path("ko_KR"), UiTheme.LOGO_WORD % "ko")


func test_title_without_wordmark_shows_label() -> void:
	var t: TitleScreen = autofree(TitleScreen.new(UiTheme.TITLE_SKY, UiTheme.TITLE_TOWN, UiTheme.LOGO_EMBLEM, "res://nope_%s.png"))
	add_child(t)
	assert_null(t.word)
	assert_true(t.title_label.visible)


func test_title_logo_emblem_above_text() -> void:
	var t: TitleScreen = autofree(TitleScreen.new(UiTheme.TITLE_SKY, UiTheme.TITLE_TOWN, UiTheme.LOGO_EMBLEM, "res://nope_%s.png"))
	add_child(t)
	assert_not_null(t.emblem)
	assert_eq(t.emblem.texture.resource_path, UiTheme.LOGO_EMBLEM)
	assert_eq(t.emblem.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(t.emblem.get_parent(), t.logo)
	assert_eq(t.title_label.get_parent(), t.logo)
	assert_almost_eq(t.emblem.position.x + t.emblem.size.x / 2.0, 540.0, 1.0, "가운데")
	assert_lte(t.emblem.position.y + t.emblem.size.y - 40.0, t.title_label.position.y, "엠블럼이 글자 위 (조금 겹쳐도 됨)")
	assert_gte(t.title_label.get_theme_font_size("font_size"), UiTheme.fs(100), "한국어·영어는 크게")


func test_title_text_fits_width_in_all_languages() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t: TitleScreen = autofree(TitleScreen.new())
		add_child(t)
		var fs := t.title_label.get_theme_font_size("font_size")
		var w := t.title_label.get_theme_font(&"font").get_string_size(t.title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		assert_lte(w, TitleScreen.TITLE_W, "%s 폭 안" % loc)
	TranslationServer.set_locale(prev)


## 138 최종 리뷰 I2: 트리에 들어간 뒤 라벨이 글자만큼 커져도 줄이는 기준은 TITLE_W
func test_title_refit_in_tree_uses_box_width() -> void:
	var t: TitleScreen = autofree(TitleScreen.new())
	add_child(t)
	t.title_label.text = "ファブファブ ディフェンス ファブ"
	t._fit_title()
	var fs := t.title_label.get_theme_font_size("font_size")
	var w := t.title_label.get_theme_font(&"font").get_string_size(t.title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	assert_true(w <= TitleScreen.TITLE_W or fs == UiTheme.fs(TitleScreen.TITLE_MIN_FONT), "폭 %d 글자 %d" % [w, fs])


func test_title_without_emblem_keeps_text() -> void:
	var t: TitleScreen = autofree(TitleScreen.new(UiTheme.TITLE_SKY, UiTheme.TITLE_TOWN, "res://no/emblem.png"))
	add_child(t)
	assert_null(t.emblem)
	assert_eq(t.title_label.text, tr("GAME_TITLE"))


func test_app_name_and_icon() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "FabFab Defense")
	assert_eq(ProjectSettings.get_setting("application/config/icon"), UiTheme.APP_ICON)
	var icon := (load(UiTheme.APP_ICON) as Texture2D).get_image()
	assert_eq(icon.get_width(), icon.get_height(), "정사각")
	var em := (load(UiTheme.LOGO_EMBLEM) as Texture2D).get_image()
	assert_eq(em.get_pixel(0, 0).a, 0.0, "엠블럼 배경 투명")


## 138 최종 리뷰 I1: 이름을 바꿔도 PC 저장 폴더(user://)는 예전 이름 그대로
func test_user_dir_kept_after_rename() -> void:
	assert_true(ProjectSettings.get_setting("application/config/use_custom_user_dir", false))
	assert_eq(ProjectSettings.get_setting("application/config/custom_user_dir_name", ""), "Godot/app_userdata/Realtime Defense", "예전 기본 경로와 같게 (PC)")


## 138 최종 리뷰 I3: 안드로이드 런처 아이콘은 크기별 원본을 직접 준다 (늘려서 뭉개지지 않게)
func test_android_launcher_icons() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var want := {"main_192x192": 192, "adaptive_foreground_432x432": 432, "adaptive_background_432x432": 432}
	for sec in ["preset.0.options", "preset.1.options"]:
		for key in want:
			var path: String = cfg.get_value(sec, "launcher_icons/" + key, "")
			assert_true(ResourceLoader.exists(path), "%s %s" % [sec, key])
			if ResourceLoader.exists(path):
				assert_eq((load(path) as Texture2D).get_width(), want[key], key)
	# 적응형 앞면: 불투명 픽셀이 보이는 원(지름 72/108) 밖으로 거의 나가지 않는다
	var fg := (load("res://assets/sprites/ui/app_icon_fg_432.png") as Texture2D).get_image()
	var out := 0
	var total := 0
	for y in 432:
		for x in 432:
			if fg.get_pixel(x, y).a > 0.0:
				total += 1
				if Vector2(x + 0.5, y + 0.5).distance_to(Vector2(216, 216)) > 144.0:
					out += 1
	assert_gt(total, 0)
	assert_lt(float(out) / max(total, 1), 0.01, "원 밖 %d/%d" % [out, total])


## 149 §6: 위 줄 웨이퍼 칸 — n/최대, 누르면 웨이퍼 창. 전투 탭 알약은 없다
func test_top_bar_wafer_chip() -> void:
	var l := _lobby()
	var i := LobbyModel.CURRENCIES.find("wafers")
	assert_eq(l.currency_labels[i].text, "30/30")
	Wafers.spend(app.ctx.profile, app.ctx.meta, app.ctx.now())
	app.ctx.save()
	assert_eq(l.currency_labels[i].text, "25/30")
	var b := l.wafer_chip_button
	assert_true(b.get_global_rect().encloses(l.currency_chips[i].get_global_rect()), "알약 전체가 누르는 곳 (199: 아이콘까지 묶음)")
	b.pressed.emit()
	assert_true(l.wafer_overlay.visible)
	assert_false("wafer_button" in l.battle_tab, "전투 탭 알약 없앰")


## 149 §7: 유물 탭 — 유닛 카드 틀 칸 3개, 그림·Lv·조각 막대
func test_relic_cells() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.facility_shards["gold_wire"] = 7
	p.gold = 500
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.show_sub(1)
	var t := l.units_tab
	assert_eq(t.facility_buttons.size(), 7)
	for id in t.facility_buttons:
		assert_eq(t.facility_buttons[id].size, UnitsTab.CELL)
		assert_not_null(t.facility_icons[id].texture, "유물 그림 %s" % id)
	assert_eq(t.facility_labels["gold_wire"].text, "Lv 0")
	assert_eq(t.facility_labels["gold_wire"].get_parent(), t.facility_badges["gold_wire"], "205 §2-5: 레벨 표")
	assert_eq(t.facility_names["gold_wire"].text, tr("FAC_GOLD_WIRE"), "205 §2-5: 설비 이름")
	assert_eq(_color(t.facility_badges["gold_wire"]), UnitsTab.BADGE_UP_BG, "부품·골드가 되면 초록 표")
	assert_eq(_color(t.facility_badges["cleanroom_filter"]), UnitsTab.BADGE_BG)
	assert_eq(t.facility_texts["gold_wire"].text, "7/5")
	assert_eq(t.facility_texts["cleanroom_filter"].text, "0/5")


## 149 §7: 유물 뽑기 ×1·×10 → 상자 결과 창, 값이 모자라면 비활성
func test_relic_draw_buttons() -> void:
	var l := _lobby()
	var p := app.ctx.profile
	p.diamonds = 80
	p.gold = 999999
	l.select_tab(LobbyScreen.TAB_UNITS)
	l.units_tab.show_sub(1)
	var t := l.units_tab
	assert_string_contains(t.draw_note.text, LobbyModel.relic_each_text(app.ctx.meta), "뽑기 확률 공개")
	assert_string_contains(t.draw_note.text, "3~6")
	assert_false(t.draw_buttons[0].disabled)
	assert_true(t.draw_buttons[1].disabled, "10회 = 다이아 500")
	assert_eq(t.draw_price_labels[0].text, "50")
	t.draw_buttons[0].pressed.emit()
	assert_eq(p.diamonds, 30)
	var total := 0
	for k in p.facility_shards:
		total += p.facility_shards[k]
	assert_between(total, 3, 6)
	assert_true(l.box_result.visible)
	assert_eq(l.box_result.title_label.text, tr("RELIC_RESULT"))
	assert_string_contains(l.box_result.rows[0].text.replace("\n", " "), tr("FAC_" + String(p.facility_shards.keys()[0]).to_upper()))
	assert_true(t.draw_buttons[0].disabled, "뽑은 뒤 값이 모자람")
	assert_eq(_saved().diamonds, 30)


# ---- 9y 패스 보상 (구현사항 185) ----

## 185 §4-4: 구매 버튼 → 혜택 창 → 창 구매 버튼이 결제
func _buy_premium(t: PassTab) -> void:
	t.premium_button.pressed.emit()
	assert_true(_lobby_now().pass_benefits.visible, "혜택 창 먼저")
	_lobby_now().pass_benefits.buy_button.pressed.emit()


## 창 안 Label 글자가 칸을 넘지 않는다
func _check_labels_fit(n: Node, where: String) -> void:
	if n is Label and n.visible and (n as Label).text != "":
		var l := n as Label
		var fs := l.get_theme_font_size("font_size")
		var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			assert_lte(w, l.size.x + 1.0, "%s: %s (%d)" % [where, l.text, fs])
		assert_gte(fs, 20, "%s: %s 글자가 너무 작음" % [where, l.text])
	for c in n.get_children():
		_check_labels_fit(c, where)


func test_pass_premium_opens_benefits_first() -> void:
	var t := _pass_tab(0)
	var l := _lobby_now()
	var calls := [0]
	app.ctx.iap.purchased.connect(func(_id: String, _ok: bool, _r: String, _c: String) -> void: calls[0] += 1)
	t.premium_button.pressed.emit()
	var b := l.pass_benefits
	assert_true(b.visible)
	assert_eq(calls[0], 0, "바로 결제하지 않는다")
	assert_false(app.ctx.profile.pass_state["premium"])
	assert_eq(b.value_label.text, tr("PASS_BEN_VALUE").format({"n": 4}))
	var texts := _labels(b)
	assert_has(texts, tr("PASS_BEN_SPEED"))
	assert_has(texts, tr("PASS_BEN_EMOTES").format({"n": 2}))
	assert_has(texts, tr("PASS_BEN_LEGEND").format({"n": 3}))
	assert_has(texts, tr("PASS_BEN_CORES").format({"c": 27, "n": 7}))
	assert_has(texts, tr("PASS_FINAL_TITLE"))
	assert_string_contains(b.buy_button.text, LobbyModel.price_text(app.ctx, "pass_premium"))
	assert_false(b.buy_button.disabled)
	b.buy_button.pressed.emit()
	assert_eq(calls[0], 1)
	assert_true(app.ctx.profile.pass_state["premium"])
	assert_false(b.visible, "프리미엄이 되면 창을 닫는다")


func test_pass_benefits_owned_and_pending() -> void:
	var t := _pass_tab(0, true)
	t.final_button.pressed.emit()
	var b := _lobby_now().pass_benefits
	assert_true(b.visible, "최종 보상 판을 누르면 혜택 창")
	assert_true(b.buy_button.disabled)
	assert_eq(b.buy_button.text, tr("PREMIUM_OWNED"))
	b.close()
	var t2 := _pass_tab(0)
	(app.ctx.iap as FakeIap).hold = true
	_buy_premium(t2)
	assert_true(_lobby_now().pass_benefits.buy_button.disabled, "결제 중에는 꺼짐")
	(app.ctx.iap as FakeIap).resolve(true)
	assert_true(app.ctx.profile.pass_state["premium"])


func test_pass_benefits_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var l := _lobby()
		l.select_tab(LobbyScreen.TAB_PASS)
		l.pass_tab.premium_button.pressed.emit()
		await wait_process_frames(2)
		_check_labels_fit(l.pass_benefits.panel, loc)
		_check_labels_fit(l.pass_tab.final_panel, loc + " 최종 판")
		_check_labels_fit(l.pass_tab.bonus_panel, loc + " 보너스 판")
		var bb := l.pass_benefits.buy_button as UiButton
		assert_false(bb.layout_parts().has("text_scale_x"), "%s: %s" % [loc, bb.text])
		assert_true(Rect2(Vector2.ZERO, l.pass_benefits.panel.size).encloses(Rect2(bb.position, bb.size)), loc)
	TranslationServer.set_locale(prev)


## 185 §4-1: 프리미엄 칸만 금 테두리·왕관, 전용 보상 이름은 금색
func test_pass_premium_cells_gold() -> void:
	var t := _pass_tab(250)
	for tier in [1, 15, 30]:
		var pc := t.cell(tier, true)
		var fc := t.cell(tier, false)
		assert_true(pc["frame"].visible, "프리미엄 %d 금 테두리" % tier)
		assert_true(pc["crown"].visible)
		assert_false(fc["frame"].visible, "무료 %d 테두리 없음" % tier)
		assert_false(fc["crown"].visible)
	var gold := Color("f8d425")
	assert_eq(t.cell(15, true)["name"].get_theme_color("font_color"), gold, "전용 이모트 이름 금색")
	assert_eq(t.cell(30, true)["name"].get_theme_color("font_color"), gold)
	assert_ne(t.cell(10, true)["name"].get_theme_color("font_color"), gold)
	assert_eq(t.cell(15, true)["icon"].texture.resource_path, "res://assets/sprites/ui/emote_cheer.png")
	assert_eq(t.cell(30, true)["icon"].texture.resource_path, "res://assets/sprites/ui/pass_final.png")
	# 칸이 어두워지면 금 테두리도 같이
	assert_eq(t.cell(20, true)["frame"].modulate, t.cell(20, true)["panel"].modulate)


## 185 §4-3: 목록 끝 최종 보상 판 — 30단계 줄 아래, 스크롤 끝에서 창 안에 다 보인다
func test_pass_final_panel_at_list_end() -> void:
	var t := _pass_tab(250)
	await wait_process_frames(3)
	var fp := t.final_panel
	assert_gt(fp.position.y, PassTab.LIST_PAD + 30 * PassTab.ROW_H - 1, "30단계 줄 아래")
	assert_lte(fp.position.y + fp.size.y, t.list.custom_minimum_size.y, "목록 안")
	assert_eq(t.final_items.size(), 4, "묶음 항목 넷")
	t.scroll.scroll_vertical = int(t.list.custom_minimum_size.y)
	await wait_process_frames(2)
	var sr := t.scroll.get_global_rect()
	var fr := fp.get_global_rect()
	assert_true(sr.encloses(fr), "스크롤 끝에서 판 전체가 보임 %s %s" % [sr, fr])


## 185 §4-2: 이모트 칸을 받으면 상자 결과 창에 이모트 카드, 프로필에 이모트
func test_pass_claim_emote_shows_card() -> void:
	var t := _pass_tab(1500, true)
	t.premium_buttons[14].pressed.emit()
	var l := _lobby_now()
	assert_true(app.ctx.profile.emotes.has("cheer"))
	assert_true(_saved().emotes.has("cheer"), "저장된다")
	assert_true(l.box_result.visible)
	assert_eq(l.box_result.shown, [{"kind": "emote", "id": "cheer"}])


## 리뷰 1: 보유자가 연 혜택 창은 프로필이 바뀌어도 닫히지 않는다 (없음 → 있음일 때만 닫음)
func test_pass_benefits_owner_stays_open() -> void:
	var t := _pass_tab(0, true)
	t.final_button.pressed.emit()
	var b := _lobby_now().pass_benefits
	app.ctx.profile_changed.emit()
	assert_true(b.visible)


## 리뷰 6: 최종 묶음 받기 — 이모트를 이미 가졌으면 다이아 150 + 중복 200이 한 카드로 합쳐 보인다
func test_pass_claim_final_bundle_merged() -> void:
	var t := _pass_tab(3000, true)
	app.ctx.profile.emotes = ["crown"]
	var d0 := app.ctx.profile.diamonds
	t.premium_buttons[29].pressed.emit()
	var l := _lobby_now()
	assert_true(l.box_result.visible)
	var dia := 0
	for it: Dictionary in l.box_result.shown:
		if it["kind"] == "diamonds":
			dia += 1
			assert_eq(it["amount"], 350)
		assert_ne(it["kind"], "emote", "가진 이모트는 다시 안 준다")
	assert_eq(dia, 1, "다이아 카드 하나")
	assert_eq(app.ctx.profile.diamonds, d0 + 350)



# ---- 189 §4-3: 패스 모두 받기 ----
func _base_list_h(t: PassTab) -> float:
	return PassTab.LIST_PAD * 2 + 30 * PassTab.ROW_H + PassTab.FINAL_GAP + PassTab.FINAL_H + PassTab.BONUS_GAP + PassTab.BONUS_H  # 219 §4 보너스 판


func test_pass_claim_all_hidden_when_nothing() -> void:
	var t := _pass_tab(0)
	assert_false(t.claim_all_button.visible, "받을 칸이 없으면 숨김")
	assert_eq(t.list.custom_minimum_size.y, _base_list_h(t))
	var t2 := _pass_tab(250)
	assert_true(t2.claim_all_button.visible)
	assert_eq(t2.claim_all_button.text, tr("MAIL_CLAIM_ALL"))
	assert_eq(t2.claim_all_label.text, "2", "무료 1·2")
	assert_eq(t2.list.custom_minimum_size.y, _base_list_h(t2) + PassTab.CLAIM_ALL_PAD, "끝이 버튼 위로 올라오게")
	var t3 := _pass_tab(250, true, [1])
	assert_eq(t3.claim_all_label.text, "3", "무료 2 + 프리미엄 1·2")
	t3._claim_all_waiting = true
	t3.refresh()
	assert_true(t3.claim_all_button.disabled, "기다리는 동안 막힘")
	t3._claim_all_waiting = false
	# 실패(받을 것 없음 DENIED)면 기다림이 풀리고 결과 창은 안 뜬다
	var t4 := _pass_tab(0)
	t4._claim_all()
	assert_false(t4._claim_all_waiting)
	assert_false(t4.claim_all_button.disabled)
	assert_false(_lobby_now().box_result.visible)


func test_pass_claim_all_merged_result() -> void:
	var t := _pass_tab(3000, true)
	var p := app.ctx.profile
	var g0 := p.gold
	t.claim_all_button.pressed.emit()
	var l := _lobby_now()
	assert_eq(p.pass_state["claimed_free"].size(), 30)
	assert_eq(p.pass_state["claimed_premium"].size(), 30)
	assert_eq(_saved().pass_state["claimed_premium"].size(), 30, "저장된다")
	assert_true(p.emotes.has("cheer") and p.emotes.has("crown"), "15단계·30단계 이모트")
	assert_gt(p.gold, g0)
	assert_true(l.box_result.visible, "결과 창 하나")
	assert_eq(l.box_result.title_label.text, tr("PASS_REWARDS"))
	var kinds := {}
	for it: Dictionary in l.box_result.shown:
		var k: String = "%s/%s/%s/%s" % [it["kind"], it.get("unit_id", ""), it.get("facility_id", ""), it.get("id", "")]
		assert_false(kinds.has(k), "같은 종류는 한 카드: " + k)
		kinds[k] = true
	assert_true(kinds.has("emote///cheer") and kinds.has("emote///crown"), "이모트 카드 둘")
	assert_true(kinds.has("gold///"))
	assert_false(t.claim_all_button.visible, "다 받으면 숨김")
	assert_eq(t.free_buttons[0].text, tr("CLAIMED"))


func test_pass_claim_all_inside_window_and_list_end_clear() -> void:
	var l := _lobby()
	app.ctx.profile.pass_state = {"season": 0, "xp": 3000, "premium": false, "claimed_free": [], "claimed_premium": []}
	l.select_tab(LobbyScreen.TAB_PASS)
	var t := l.pass_tab
	for h in [1920.0, 2340.0]:
		l.fit_height(h)
		await wait_process_frames(3)
		var b := t.claim_all_button.get_global_rect()
		var win := t.window.get_global_rect()
		assert_true(win.encloses(b), "버튼 ⊂ 목록 창 (%s ⊄ %s, h %d)" % [b, win, h])
		assert_almost_eq(win.end.y - b.end.y, PassTab.CLAIM_ALL_GAP, 1.0, "창 아래 끝에서 띄움")
		assert_almost_eq(b.get_center().x, win.get_center().x, 1.0, "가운데")
		assert_true(t.claim_all_badge.get_global_rect().intersects(b), "배지는 버튼 오른쪽 위")
		t.scroll.scroll_vertical = int(t.list.custom_minimum_size.y)
		await wait_process_frames(2)
		assert_lte(t.bonus_panel.get_global_rect().end.y, b.position.y, "스크롤 끝에서 보너스 판(목록 끝)이 버튼 위 (h %d)" % h)


func test_pass_claim_all_text_fits_all_locales() -> void:
	var prev := TranslationServer.get_locale()
	for loc in ["ko", "en", "ja"]:
		TranslationServer.set_locale(loc)
		var t := _pass_tab(250)
		var b := t.claim_all_button as UiButton
		assert_gte(b.layout_parts()["font_size"], UiButton.MIN_FONT, "%s: %s" % [loc, b.text])
		t.claim_all_button.pressed.emit()
		var r := _lobby_now().box_result
		assert_lte(r.title_label.get_minimum_size().x, r.title_label.size.x, "%s: %s" % [loc, r.title_label.text])
	TranslationServer.set_locale(prev)


## 224 §8: 서버 결제 확인 중 로딩 → 결과가 오면 닫힘, 10초 뒤 닫기 버튼
func test_purchase_verifying_shows_busy() -> void:
	var l := _lobby()
	app.ctx.purchase_verifying.emit("diamonds_s")
	assert_true(l.busy.is_showing())
	assert_true(l.busy.text_label.text.begins_with(tr("BUSY_PURCHASE").trim_suffix("…")))
	app.ctx.purchase_finished.emit("diamonds_s", false, [], "VERIFY_UNAVAILABLE")
	assert_false(l.busy.is_showing())
	app.ctx.purchase_verifying.emit("diamonds_s")
	l.step(BusyOverlay.SLOW_SEC + 0.1)
	assert_true(l.busy.close_button.visible)
	assert_false(l.busy.retry_button.visible)
	l.busy.close_button.pressed.emit()
	assert_false(l.busy.is_showing())


## 224 §8 바뀜 1: 구매 버튼 → 결제 창 여는 중 로딩, 결제 창 결과가 오면 확인 중으로 바뀌거나 닫힘
func test_purchase_shows_store_open_busy() -> void:
	var l := _lobby()
	var fake := app.ctx.iap as FakeIap
	fake.hold = true
	l._purchase("diamonds_s")
	assert_true(l.busy.is_showing())
	assert_true(l.busy.text_label.text.begins_with(tr("BUSY_STORE_OPEN").trim_suffix("…")))
	app.ctx.purchase_verifying.emit("diamonds_s")
	assert_true(l.busy.text_label.text.begins_with(tr("BUSY_PURCHASE").trim_suffix("…")))
	fake.resolve(false)
	assert_false(l.busy.is_showing(), "결제 창 취소 → 닫힘")
	fake.hold = false


## 살 수 없으면(이미 결제 중 등) 로딩을 바로 닫는다
func test_purchase_refused_hides_store_open_busy() -> void:
	var l := _lobby()
	app.ctx.purchase_pending = "diamonds_m"
	l._purchase("diamonds_s")
	assert_false(l.busy.is_showing())
	app.ctx.purchase_pending = ""


# ---- 228 §7: 모두 받기 받침 ----
func test_pass_claim_all_shade_follows_button() -> void:
	var t0 := _pass_tab(0)
	assert_false(t0.claim_all_shade.visible, "받을 칸 없으면 받침도 숨김")
	var l := _lobby()
	app.ctx.profile.pass_state = {"season": 0, "xp": 3000, "premium": false, "claimed_free": [], "claimed_premium": []}
	l.select_tab(LobbyScreen.TAB_PASS)
	var t := l.pass_tab
	await wait_process_frames(3)
	assert_true(t.claim_all_shade.visible)
	assert_eq(t.claim_all_shade.mouse_filter, Control.MOUSE_FILTER_IGNORE, "누름 통과")
	var s := t.claim_all_shade.get_global_rect()
	var b := t.claim_all_button.get_global_rect()
	var win := t.window.get_global_rect()
	assert_true(win.encloses(s), "받침 ⊂ 목록 창")
	assert_true(s.encloses(b), "버튼이 받침 안")
	assert_almost_eq(b.position.y - s.position.y, PassTab.SHADE_TOP, 1.0, "버튼 위로 SHADE_TOP")
	assert_lt(t.claim_all_shade.get_index(), t.claim_all_button.get_index(), "받침이 버튼 뒤")


# ---- 228 §6: 유닛 탭 한 줄 3칸 ----
func test_unit_cards_three_per_row_centered() -> void:
	var l := _lobby()
	l.select_tab(LobbyScreen.TAB_UNITS)
	var t := l.units_tab
	var units: Array = app.ctx.defs.units_by_grade[0]
	var b0: Button = t.unit_buttons[units[0].id]
	var b2: Button = t.unit_buttons[units[2].id]
	var b3: Button = t.unit_buttons[units[3].id]
	assert_eq(b0.position.y, b2.position.y, "앞 3개 한 줄")
	assert_gt(b3.position.y, b0.position.y, "넷째는 다음 줄")
	assert_eq(b3.position.x, b0.position.x)
	assert_almost_eq(b0.position.x, 1080.0 - (b2.position.x + b2.size.x), 0.5, "가운데 맞춤")


# ---- 264 §5: 진짜 광고 — 쓸 수 없는 빌드·불러오는 중·까닭별 안내·개인정보 설정 ----

func test_ad_unavailable_buttons() -> void:
	var s := _shop()
	var l := _lobby_now()
	(app.ctx.ads as FakeAds).unavailable = true
	s.refresh()
	for kind in ["free_box", "gold"]:
		var b := s.ad_buttons[kind] as UiButton
		assert_true(b.disabled, kind)
		assert_eq(b.text, tr("AD_UNAVAILABLE_SHORT"), kind)
		assert_null(b.icon_tex, "광고 아이콘 없음 " + kind)
	l.wafer_overlay.refresh()
	assert_true(l.wafer_overlay.ad_button.disabled)
	assert_eq(l.wafer_overlay.ad_button.text, tr("AD_UNAVAILABLE_SHORT"))
	app.ctx.profile.ad_free = true
	s.refresh()
	assert_false(s.ad_buttons["gold"].disabled, "광고 건너뛰기면 광고 없이 받는다")
	assert_eq(s.ad_buttons["gold"].text, tr("CLAIM"))


func test_ad_loading_busy_and_close_cancels() -> void:
	var s := _shop()
	var l := _lobby_now()
	var ads := app.ctx.ads as FakeAds
	ads.hold = true
	ads.emit_loading = true
	s.ad_buttons["gold"].pressed.emit()
	assert_true(l.busy.is_showing(), "불러오는 동안 기다림 창")
	assert_true(l.busy.text_label.text.begins_with(tr("BUSY_AD").trim_suffix("…")))
	l.step(BusyOverlay.SLOW_SEC + 0.1)
	assert_true(l.busy.close_button.visible, "10초 뒤 닫기")
	l.busy.close_button.pressed.emit()
	assert_false(l.busy.is_showing())
	assert_eq(ads.cancelled, 1, "닫기 = 불러오기 그만")
	assert_eq(app.ctx.ad_pending, "")
	assert_eq(l.toast.text_label.text, tr("AD_NOT_FINISHED"))
	assert_false(s.ad_buttons["gold"].disabled, "다시 누를 수 있다")


func test_ad_no_fill_toast() -> void:
	var s := _shop()
	var l := _lobby_now()
	var ads := app.ctx.ads as FakeAds
	ads.fail_next = true
	ads.fail_code = AdService.NO_FILL
	s.ad_buttons["gold"].pressed.emit()
	assert_eq(l.toast.text_label.text, tr("AD_LOAD_FAILED"))
	assert_false(l.busy.is_showing())


func test_settings_ad_privacy_button() -> void:
	var l := _lobby()
	assert_null(l.settings.ad_privacy_button, "요구하지 않는 지역은 없음")
	assert_eq(l.settings.license_button.size.x, 840.0)
	var ads := app.ctx.ads as FakeAds
	ads.privacy_required = true
	var o := SettingsOverlay.new()
	add_child_autofree(o)
	o.setup(app.ctx)
	assert_not_null(o.ad_privacy_button)
	assert_eq(o.ad_privacy_button.text, tr("AD_PRIVACY"))
	assert_false(o.ad_privacy_button.get_rect().intersects(o.license_button.get_rect()), "라이선스와 반씩")
	o.ad_privacy_button.pressed.emit()
	assert_eq(ads.privacy_shown, 1)


## 272 바뀜: 로비 전투 탭 위에 내 닉네임, 누르면 이름 바꾸기 창, 바꾸면 다시 그림
func test_battle_tab_shows_my_nickname() -> void:
	var l := _lobby()
	var b := l.battle_tab
	l.ctx.profile.nickname = {"a": 1, "n": 2, "num": 42}
	b.refresh_nickname()
	assert_eq(b.nick_tag.text(), Nickname.name_text(l.ctx.profile.nickname) + " #0042")
	assert_true(Rect2(0, 0, 1080, 400).encloses(Rect2(b.nick_button.position, b.nick_button.size)), "위쪽")
	assert_gte(b.nick_button.position.x, BattleTab.SIDE_POS.x + BattleTab.SIDE_SIZE.x, "왼쪽 아이콘 줄과 겹치지 않음")
	b.nick_button.pressed.emit()
	assert_true(l.nickname_overlay.visible, "누르면 바꾸기 창")
	l.ctx.profile.nickname = {"a": 3, "n": 4, "num": 42}
	l.nickname_overlay.saved.emit()
	assert_eq(b.nick_tag.text(), Nickname.name_text(l.ctx.profile.nickname) + " #0042")
