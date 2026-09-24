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
	add_child_autofree(app)
	app.boot(PackedStringArray())
	return app.show_lobby()


func _saved() -> Profile:
	return LocalMetaStore.new(PATH).load_profile(app.ctx.meta)


func _lobby_now() -> LobbyScreen:
	return app.current as LobbyScreen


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
	assert_string_contains(d.level_label.text, "2/15")
	assert_string_contains(l.currency_labels[0].text, str(p.gold), "재화 줄 갱신")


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
	p.parts = 100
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
	assert_eq(p.parts, 95)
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
	assert_eq(_lobby_now().tab_buttons[LobbyScreen.TAB_BATTLE].text, "Battle", "다시 그림")


func test_settings_sound_toggle_saved() -> void:
	var l := _lobby()
	l.settings_button.pressed.emit()
	l.settings.sound_button.pressed.emit()
	assert_false(_saved().settings["sound"])
	l.settings.vibration_button.pressed.emit()
	assert_false(_saved().settings["vibration"])
