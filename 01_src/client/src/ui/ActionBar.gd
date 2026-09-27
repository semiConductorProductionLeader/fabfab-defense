class_name ActionBar
extends Control
## 하단 버튼 줄 (구현사항 09 §6, 59 §3, 67 §2, 101 §1): 위 줄 = 코인 칩·칩 칩·활성 구역 전환·구역별 코인 칩,
## 아래 줄 = 크고 네모난 색 행동 버튼 넷 (슬롯 주황·조합 빨강·강화 초록·이모트 파랑).
## 203 §4 (10h): 코인·칩·구역 칩은 남색 금속판 알약(MetalPill), 큰 아이콘 + 흰 굵은 숫자.

## 59 §2: 이 줄에서 처음 쓰는 아이콘
## 1920 화면에서 y (긴 화면이면 MatchScreen이 내린다, 203 §12)
const Y := 1565.0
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
## 203 §4: 코인·칩 알약 — 아이콘(왼쪽으로 MONEY_OUT, 위아래 8 튀어나옴), 글자 칸 x·오른쪽 여백·크기
const MONEY_ICON := 88
const MONEY_OUT := 30.0
const MONEY_LABEL_X := 60.0
const MONEY_PAD := 14.0
const MONEY_FONT := 44
const COIN_PILL := Rect2(48, 0, 212, 72)
const CHIP_PILL := Rect2(300, 0, 168, 72)
## 구역 바꾸기: 아이콘만 (지금 구역은 강조된 구역 칩이 보인다, 203 §4)
const ZONE_BTN := Rect2(480, 0, 92, 72)
const ZONE_BTN_ICON := 48
## 구역 칩: 첫 칩 x·간격·폭, 아이콘(알약 안)·글자
const ZONE_X0 := 582.0
const ZONE_STEP := 246.0
const ZONE_W := 240.0
const ZONE_ICON := 40
const ZONE_LABEL_X := 52.0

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
	position = Vector2(0, Y)
	size = Vector2(1080, 280)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_chip = MetalPill.make(self, COIN_PILL.position, COIN_PILL.size, MetalPill.BG, MONEY_LABEL_X)
	MetalPill.icon(coin_chip, "coin", MONEY_ICON, MONEY_OUT)
	coin_label = _money_label(coin_chip)
	chip_chip = MetalPill.make(self, CHIP_PILL.position, CHIP_PILL.size, MetalPill.BG, MONEY_LABEL_X)
	MetalPill.icon(chip_chip, "chip", MONEY_ICON, MONEY_OUT)
	chip_label = _money_label(chip_chip)
	zone_button = UiKit.icon_button(self, ZONE_BTN.position, ZONE_BTN.size, "zone")
	zone_button.icon_px = ZONE_BTN_ICON
	for k in ZONE_CHIPS:
		var chip := MetalPill.make(self, Vector2(ZONE_X0 + k * ZONE_STEP, 0), Vector2(ZONE_W, ROW_H), MetalPill.BG, ZONE_LABEL_X)
		MetalPill.icon(chip, "coin", ZONE_ICON, -8.0)  # 알약 안 (8, 16)
		zone_labels.append(MetalPill.label(chip, Vector2(ZONE_LABEL_X, 0), Vector2(ZONE_W - ZONE_LABEL_X - 14, ROW_H), 24))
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
	UiKit.fit(coin_label, MONEY_FONT)  # 네 자리 코인도 칩 안 (107 §1)
	chip_label.text = str(state.players[zone].chips)
	UiKit.fit(chip_label, MONEY_FONT)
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
		zone_button.tooltip_text = tr("ZONE").format({"n": zone + 1})
	for k in zone_chips.size():
		var show := many and k < zones.size()
		zone_chips[k].visible = show
		if show:
			var z := zones[k]
			zone_labels[k].text = "%s  %d" % [tr("ZONE").format({"n": z + 1}), state.players[z].coins]
			UiKit.fit(zone_labels[k], 24)  # 105 §2
			MetalPill.set_bg(zone_chips[k], ZONE_ACTIVE if z == zone else MetalPill.BG)


## 코인·칩 알약 글자 (203 §4): 아이콘 오른쪽, 왼쪽 정렬
static func _money_label(pill: Panel) -> Label:
	return MetalPill.label(pill, Vector2(MONEY_LABEL_X, 0), Vector2(pill.size.x - MONEY_LABEL_X - MONEY_PAD, pill.size.y), MONEY_FONT)
