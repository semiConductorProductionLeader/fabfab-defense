class_name UpgradeOverlay
extends Overlay
## 등급 강화 (구현사항 09 §8): 등급 5줄 — 현재 단계/최대, 다음 비용(칩), 보유 칩. 최대거나 칩 부족이면 비활성.

signal upgrade_pressed(grade: int)

var chips_label: Label
## 등급 이름 글자 (69 §4 외곽선)
var grade_names: Array[Label] = []
var _levels: Array[Label] = []
var _buttons: Array[Button] = []


func _init() -> void:
	super()
	build_panel(Vector2(60, 400), Vector2(960, 960), tr("UPGRADE"))
	chips_label = UiKit.label(panel, Vector2(30, 110), Vector2(600, 70), 36)
	for g in 5:
		var y := 200 + g * 145
		# 단계 글자와 띄우도록 250칸에 맞춘다 (107 §1)
		var name := UiKit.label(panel, Vector2(30, y), Vector2(250, 120), 36)
		name.text = tr("GRADE_%d" % g)
		UiKit.fit(name, 36)
		UiKit.grade_text(name, g)
		grade_names.append(name)
		_levels.append(UiKit.label(panel, Vector2(300, y), Vector2(280, 120), 36))
		var b := UiKit.button(panel, Vector2(600, y + 10), Vector2(330, 100), "", 32, "chip")
		b.pressed.connect(func() -> void: upgrade_pressed.emit(g))
		_buttons.append(b)


func refresh(state: MatchState, defs: Defs, zone: int) -> void:
	var p := state.players[zone]
	var mx := defs.rules.grade_upgrade_max
	chips_label.text = tr("CHIPS").format({"n": p.chips})
	for g in 5:
		var lv: int = p.grade_levels[g]
		_levels[g].text = tr("UPGRADE_LEVEL").format({"lv": lv, "max": mx})
		if lv >= mx:
			_buttons[g].text = tr("UPGRADE_MAX")
			_buttons[g].disabled = true
		else:
			var cost: int = defs.rules.grade_upgrade_chip_costs[g][lv]
			_buttons[g].text = tr("UPGRADE_COST").format({"n": cost})
			_buttons[g].disabled = p.chips < cost


func upgrade_button(g: int) -> Button:
	return _buttons[g]
