class_name ActionBar
extends Control
## 하단 버튼 줄 (구현사항 09 §6): 코인, 슬롯, 조합, 강화, 이모트, 활성 구역 전환.

signal slot_pressed
signal recipe_pressed
signal upgrade_pressed
signal emote_pressed
signal zone_pressed

var coin_label: Label
var slot_button: Button
var recipe_button: Button
var upgrade_button: Button
var emote_button: Button
var zone_button: Button
var zone_coins_label: Label
var slot_state := HudModel.SLOT_READY


func _init() -> void:
	position = Vector2(0, 1575)
	size = Vector2(1080, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.icon_rect(self, Vector2(20, 30), Vector2(56, 56), "coin")
	coin_label = UiKit.label(self, Vector2(80, 10), Vector2(150, 100), 44)
	slot_button = UiKit.button(self, Vector2(235, 10), Vector2(270, 100), "", 34, "slot", &"PrimaryButton")
	recipe_button = UiKit.button(self, Vector2(515, 10), Vector2(190, 100), tr("RECIPE"), 34, "combine")
	upgrade_button = UiKit.button(self, Vector2(715, 10), Vector2(190, 100), tr("UPGRADE"), 34, "upgrade")
	emote_button = UiKit.button(self, Vector2(915, 10), Vector2(145, 100), "😀", 44)
	zone_button = UiKit.button(self, Vector2(20, 122), Vector2(240, 60), "", 30)
	zone_coins_label = UiKit.label(self, Vector2(280, 122), Vector2(600, 60), 30)
	slot_button.pressed.connect(func() -> void: slot_pressed.emit())
	recipe_button.pressed.connect(func() -> void: recipe_pressed.emit())
	upgrade_button.pressed.connect(func() -> void: upgrade_pressed.emit())
	emote_button.pressed.connect(func() -> void: emote_pressed.emit())
	zone_button.pressed.connect(func() -> void: zone_pressed.emit())


func refresh(state: MatchState, defs: Defs, zone: int, zones: Array[int]) -> void:
	coin_label.text = str(state.players[zone].coins)
	var sb := HudModel.slot_button(state, defs, zone)
	slot_state = sb["state"]
	match slot_state:
		HudModel.SLOT_PENDING:
			slot_button.text = tr("SLOT_PENDING")
			slot_button.disabled = false
		HudModel.SLOT_FULL:
			slot_button.text = tr("SLOT_FULL")
			slot_button.disabled = true
		_:
			slot_button.text = tr("SLOT").format({"cost": sb["cost"]})
			slot_button.disabled = slot_state == HudModel.SLOT_NO_COINS
	zone_button.visible = zones.size() > 1
	zone_coins_label.visible = zones.size() > 1
	if zones.size() > 1:
		zone_button.text = tr("ZONE").format({"n": zone + 1})
		var parts: Array[String] = []
		for z in zones:
			parts.append("%s %d" % [tr("ZONE").format({"n": z + 1}), state.players[z].coins])
		zone_coins_label.text = " · ".join(parts)
