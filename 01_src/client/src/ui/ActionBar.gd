class_name ActionBar
extends Control
## 하단 버튼 줄 (구현사항 09 §6, 59 §3, 67 §2, 101 §1): 위 줄 = 코인 칩·칩 칩·활성 구역 전환·구역별 코인 칩,
## 아래 줄 = 크고 네모난 색 행동 버튼 넷 (슬롯 주황·조합 빨강·강화 초록·이모트 파랑).

## 59 §2: 이 줄에서 처음 쓰는 아이콘
const NEW_ICONS: Array[String] = ["emote", "zone"]
## 지금 구역 코인 칩 색 (59 §3)
const ZONE_ACTIVE := Color(0.1147, 0.5412, 0.4706)  # UiTheme.PRIMARY.darkened(0.25)
const ZONE_CHIPS := 2
## 위 줄 높이, 행동 버튼 크기·간격 (67 §2)
const ROW_H := 72.0
const BTN := Vector2(252, 184)
const BTN_Y := 88.0
const BTN_STEP := 264.0
## 행동 버튼 넷의 아이콘 크기 — 같게 (67 §2)
const BTN_ICON := 96

signal slot_pressed
signal recipe_pressed
signal upgrade_pressed
signal emote_pressed
signal zone_pressed

var coin_chip: Panel
var coin_label: Label
## 강화 칩 (101 §1)
var chip_chip: Panel
var chip_label: Label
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
	position = Vector2(0, 1565)
	size = Vector2(1080, 280)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cy := _cy(ROW_H)
	coin_chip = UiKit.panel(self, Vector2(18, 0), Vector2(200, ROW_H), UiTheme.SLOT)
	UiKit.icon_rect(coin_chip, Vector2(12, floorf(cy - 22)), Vector2(44, 44), "coin")
	coin_label = UiKit.label(coin_chip, Vector2(64, floorf(cy - 32)), Vector2(128, 64), 40)
	chip_chip = UiKit.panel(self, Vector2(230, 0), Vector2(180, ROW_H), UiTheme.SLOT)
	UiKit.icon_rect(chip_chip, Vector2(12, floorf(cy - 22)), Vector2(44, 44), "chip")
	chip_label = UiKit.label(chip_chip, Vector2(64, floorf(cy - 32)), Vector2(108, 64), 40)
	zone_button = UiKit.button(self, Vector2(422, 0), Vector2(170, ROW_H), "", 28, "zone")
	for k in ZONE_CHIPS:
		var chip := UiKit.panel(self, Vector2(604 + k * 228, 0), Vector2(220, ROW_H), UiTheme.SLOT)
		UiKit.icon_rect(chip, Vector2(10, floorf(cy - 16)), Vector2(32, 32), "coin")
		zone_labels.append(UiKit.label(chip, Vector2(46, floorf(cy - 25)), Vector2(168, 50), 24))
		chip.visible = false
		zone_chips.append(chip)
	# 행동 버튼: 색으로 구분 (67 §2)
	slot_button = UiKit.button(self, Vector2(18, BTN_Y), BTN, "", 30, "slot", &"OrangeButton", UiButton.ICON_TOP)
	recipe_button = UiKit.button(self, Vector2(18 + BTN_STEP, BTN_Y), BTN, tr("RECIPE"), 30, "combine", &"RedButton", UiButton.ICON_TOP)
	upgrade_button = UiKit.button(self, Vector2(18 + BTN_STEP * 2, BTN_Y), BTN, tr("UPGRADE"), 30, "upgrade", &"PrimaryButton", UiButton.ICON_TOP)
	# 191 §3-1: 다른 행동 버튼처럼 그림 위·이름 아래 (전: 그림만)
	emote_button = UiKit.button(self, Vector2(18 + BTN_STEP * 3, BTN_Y), BTN, tr("EMOTE"), 30, "emote", &"", UiButton.ICON_TOP)
	for b: UiButton in [slot_button, recipe_button, upgrade_button, emote_button]:
		b.icon_px = BTN_ICON
	slot_button.pressed.connect(func() -> void: slot_pressed.emit())
	recipe_button.pressed.connect(func() -> void: recipe_pressed.emit())
	upgrade_button.pressed.connect(func() -> void: upgrade_pressed.emit())
	emote_button.pressed.connect(func() -> void: emote_pressed.emit())
	zone_button.pressed.connect(func() -> void: zone_pressed.emit())


func refresh(state: MatchState, defs: Defs, zone: int, zones: Array[int]) -> void:
	coin_label.text = str(state.players[zone].coins)
	UiKit.fit(coin_label, 40)  # 네 자리 코인도 칩 안 (107 §1)
	chip_label.text = str(state.players[zone].chips)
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
			UiKit.fit(zone_labels[k], 24)  # 105 §2
			UiKit.set_panel_color(zone_chips[k], ZONE_ACTIVE if z == zone else UiTheme.SLOT)


## 칩 안 가운데 높이 — 버튼 내용 칸 가운데와 같은 식 (57 §3). 크림 스킨 아래 여백 19 (63 §3)
static func _cy(h: float) -> float:
	return (8 + h - 19) / 2.0
