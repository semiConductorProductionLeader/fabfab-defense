class_name DailyChip
extends Control
## 오늘의 도전 판의 HUD 트로피 칩 (구현사항 340 §6): 판 위 벽 줄 가운데 보라 금속 알약 (협동 동료 이름표 자리 —
## 오늘의 도전은 늘 혼자라 겹치지 않는다). 트로피 + "오늘의 도전" + 오늘 규칙 두 아이콘. 누르면 아래에 규칙 말풍선
## (아이콘·이름·한 줄 효과, 좋은 초록·나쁜 빨강) TIP_SECONDS 동안, 다시 누르면 닫힌다.

const Y := 146.0
const H := 60.0
const W := 420.0
const COLOR := Color("4a2470", 0.92)
const ICON := 64
const TEXT_X := 58.0
const MOD_ICON := 40.0
const MOD_GAP := 6.0
const PAD_R := 20.0
## 말풍선: 칩 아래, 두 줄
const TIP_W := 820.0
const TIP_Y := 216.0
const TIP_ROW := 84.0
const TIP_PAD := 14.0
const TIP_SECONDS := 4.0

var pill: Panel
var title_label: Label
var mod_icons: Array[TextureRect] = []
var button: Button
var tip: Panel
var tip_names: Array[Label] = []
var tip_descs: Array[Label] = []
var tip_icons: Array[TextureRect] = []
var _tip_left := 0.0


func _init() -> void:
	name = "DailyChip"
	size = Vector2(1080, TIP_Y + 2 * TIP_ROW + 2 * TIP_PAD)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill = MetalPill.make(self, Vector2(floorf((1080 - W) / 2.0), Y), Vector2(W, H), COLOR, TEXT_X)
	var trophy := MetalPill.icon(pill, DailyModel.TROPHY, ICON, 6)
	trophy.name = "Trophy"
	var right := W - PAD_R - 2 * MOD_ICON - MOD_GAP
	title_label = MetalPill.label(pill, Vector2(TEXT_X, 0), Vector2(right - TEXT_X - 8, H), 28)
	title_label.text = tr("DAILY_TITLE")
	UiKit.fit(title_label, 28)
	for i in 2:
		var ic := UiKit.icon_rect(pill, Vector2(right + i * (MOD_ICON + MOD_GAP), (H - MOD_ICON) / 2.0), Vector2(MOD_ICON, MOD_ICON), "warning")
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mod_icons.append(ic)
	# 누를 자리: 알약 위 투명 버튼 (조금 넉넉히)
	button = Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.position = pill.position - Vector2(10, 10)
	button.size = pill.size + Vector2(20, 20)
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	button.tooltip_text = tr("DAILY_TITLE")
	button.pressed.connect(toggle_tip)
	add_child(button)
	_build_tip()


func _build_tip() -> void:
	tip = UiKit.panel(self, Vector2(floorf((1080 - TIP_W) / 2.0), TIP_Y), Vector2(TIP_W, 2 * TIP_ROW + 2 * TIP_PAD), UiTheme.WINDOW)
	tip.name = "DailyTip"
	tip.visible = false
	for i in 2:
		var y := TIP_PAD + i * TIP_ROW
		var ic := UiKit.icon_rect(tip, Vector2(20, y + (TIP_ROW - 56) / 2.0), Vector2(56, 56), "warning")
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var nm := UiKit.label(tip, Vector2(92, y), Vector2(TIP_W - 112, 44), 30)
		nm.add_theme_color_override("font_color", UiTheme.GOOD_INK if i == 0 else UiTheme.DANGER_INK)
		var desc := UiKit.label(tip, Vector2(92, y + 42), Vector2(TIP_W - 112, 36), 24)
		tip_icons.append(ic)
		tip_names.append(nm)
		tip_descs.append(desc)


## 오늘 규칙을 넣는다 (판마다). mods = [좋은 id, 나쁜 id]
func set_mods(mods: Array) -> void:
	var o := DailyModel.ordered(mods)
	for i in 2:
		var id: String = o[i] if i < o.size() else ""
		mod_icons[i].visible = id != ""
		mod_icons[i].texture = UiKit.icon(DailyModel.mod_icon(id))
		tip_icons[i].texture = mod_icons[i].texture
		var bad := id != "" and not DailyModel.is_good(id)
		tip_names[i].text = DailyModel.mod_name(id) if id != "" else ""
		tip_names[i].add_theme_color_override("font_color", UiTheme.DANGER_INK if bad else UiTheme.GOOD_INK)
		tip_descs[i].text = DailyModel.mod_desc(id) if id != "" else ""
		UiKit.fit(tip_names[i], 30)
		UiKit.fit(tip_descs[i], 24)
	hide_tip()


func toggle_tip() -> void:
	if tip.visible:
		hide_tip()
	else:
		tip.visible = true
		_tip_left = TIP_SECONDS


func hide_tip() -> void:
	tip.visible = false
	_tip_left = 0.0


func advance(delta: float) -> void:
	if tip.visible:
		_tip_left -= delta
		if _tip_left <= 0.0:
			hide_tip()
