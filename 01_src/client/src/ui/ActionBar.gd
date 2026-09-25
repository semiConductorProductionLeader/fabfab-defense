class_name ActionBar
extends Control
## 하단 버튼 줄 (구현사항 09 §6, 59 §3): 코인 칩, 슬롯, 조합, 강화, 이모트, 활성 구역 전환 + 구역별 코인 칩.

## 59 §2: 이 줄에서 처음 쓰는 아이콘
const NEW_ICONS: Array[String] = ["emote", "zone"]
## 지금 구역 코인 칩 색 (59 §3)
const ZONE_ACTIVE := Color(0.1147, 0.5412, 0.4706)  # UiTheme.PRIMARY.darkened(0.25)
const ZONE_CHIPS := 2

signal slot_pressed
signal recipe_pressed
signal upgrade_pressed
signal emote_pressed
signal zone_pressed

var coin_chip: Panel
var coin_label: Label
var slot_button: Button
var recipe_button: Button
var upgrade_button: Button
var emote_button: Button
var zone_button: Button
## 구역별 코인 칩과 그 글자 (59 §3)
var zone_chips: Array[Panel] = []
var zone_labels: Array[Label] = []
var slot_state := HudModel.SLOT_READY


func _init() -> void:
	position = Vector2(0, 1575)
	size = Vector2(1080, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_chip = UiKit.panel(self, Vector2(14, 10), Vector2(206, 100), UiTheme.SLOT)
	var cy := _cy(100)
	UiKit.icon_rect(coin_chip, Vector2(12, floorf(cy - 24)), Vector2(48, 48), "coin")
	coin_label = UiKit.label(coin_chip, Vector2(68, floorf(cy - 40)), Vector2(128, 80), 44)
	slot_button = UiKit.button(self, Vector2(235, 10), Vector2(270, 100), "", 34, "slot", &"PrimaryButton")
	recipe_button = UiKit.button(self, Vector2(515, 10), Vector2(190, 100), tr("RECIPE"), 34, "combine")
	upgrade_button = UiKit.button(self, Vector2(715, 10), Vector2(190, 100), tr("UPGRADE"), 34, "upgrade")
	emote_button = UiKit.icon_button(self, Vector2(915, 10), Vector2(145, 100), "emote")
	zone_button = UiKit.button(self, Vector2(20, 122), Vector2(240, 60), "", 30, "zone")
	for k in ZONE_CHIPS:
		var chip := UiKit.panel(self, Vector2(280 + k * 290, 122), Vector2(280, 60), UiTheme.SLOT)
		var zy := _cy(60)
		UiKit.icon_rect(chip, Vector2(12, floorf(zy - 16)), Vector2(32, 32), "coin")
		zone_labels.append(UiKit.label(chip, Vector2(52, floorf(zy - 25)), Vector2(218, 50), 28))
		chip.visible = false
		zone_chips.append(chip)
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
	var many := zones.size() > 1
	zone_button.visible = many
	if many:
		zone_button.text = tr("ZONE").format({"n": zone + 1})
	for k in zone_chips.size():
		var show := many and k < zones.size()
		zone_chips[k].visible = show
		if show:
			var z := zones[k]
			zone_labels[k].text = "%s  %d" % [tr("ZONE").format({"n": z + 1}), state.players[z].coins]
			UiKit.set_panel_color(zone_chips[k], ZONE_ACTIVE if z == zone else UiTheme.SLOT)


## 칩 안 가운데 높이 — 버튼 내용 칸 가운데와 같은 식 (57 §3)
static func _cy(h: float) -> float:
	return (8 + h - 21) / 2.0
